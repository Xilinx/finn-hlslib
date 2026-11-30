/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: BSD-3-Clause
 ****************************************************************************
 * @brief	Self-checking testbench of window().
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  Feeds back-to-back frames of random pixels and compares every output
 *  beat against a reference im2col in the documented beat order. The C
 *  simulation also checks the throughput: the kernel must deliver the last
 *  beat after as many invocations as the RTL "mux" selection takes cycles
 *  (finn.util.window.Window.stream_cycles()), i.e. one per input beat that
 *  completes no window and S*NF per window.
 *
 *  The synthesis top (WINDOW_CFG) is checked in csim and cosim, all other
 *  configurations of window_top.hpp in csim only.
 ***************************************************************************/
#include <iostream>
#include <random>
#include <string>
#include <utility>
#include <vector>

#include "window_top.hpp"

namespace {

constexpr unsigned  FRAMES = 3;

/**
 * Cycles of the RTL "mux" selection from accepting the first input beat to
 * accepting the last output beat of FRAMES frames without stalls, a port of
 * Window.stream_cycles() in finn/util/window.py.
 */
template<typename  CFG>
long long model_cycles() {
	using  c = CFG;
	long long const  s  = c::KW / c::G;
	long long const  p  = (c::KW-1)*c::DW + (c::L-1)*c::SW;
	long long const  oh = (c::H - (c::KH-1)*c::DH - 1)/c::SH + 1;
	long long const  ow = (c::W - (c::KW-1)*c::DW - 1)/c::SW + 1;
	long long const  lane_groups = ow / c::L;
	long long const  col_last  = p + (lane_groups-1)*c::L*c::SW;
	long long const  row_first = (c::KH-1)*c::DH;
	long long const  row_last  = row_first + (oh-1)*c::SH;
	auto const  period = [&](long long  gap) { return  s*c::NF + gap; };

	long long const  inner =
		oh * lane_groups * (c::CF-1) * period(0) +
		oh * (lane_groups-1) * period((c::L*c::SW - 1)*c::CF) +
		(oh-1) * period(c::SH*c::W*c::CF + (p - col_last - 1)*c::CF);
	long long const  wrap = (c::H - row_last + row_first)*c::W*c::CF + (p - col_last - 1)*c::CF;
	long long const  lead = ((c::KH-1)*c::DH*c::W + p)*c::CF;
	return  lead + 1 + FRAMES*inner + (FRAMES-1)*period(wrap) + s*c::NF;
}

template<
	typename  CFG,
	typename  F	// device under test: void(src, dst)
>
int check(char const *name, F &&dut) {
	using  c = CFG;
	using  elem_t = typename c::elem_t;
	using  in_t   = typename c::in_t;
	using  out_t  = typename c::out_t;
	constexpr unsigned  S  = c::KW / c::G;
	constexpr unsigned  OH = (c::H - (c::KH-1)*c::DH - 1)/c::SH + 1;
	constexpr unsigned  OW = (c::W - (c::KW-1)*c::DW - 1)/c::SW + 1;
	constexpr unsigned  IDLE_MAX = 1000;	// invocations without progress

	// Random frames, img[((f*H + h)*W + w)*CF + cf]
	std::minstd_rand  rng(4711);
	std::vector<in_t>  img(FRAMES * c::H * c::W * c::CF);
	hls::stream<in_t>  src;
	for(auto &x : img) {
		for(unsigned  s = 0; s < c::SIMD; s++)  x[s] = elem_t(rng());
		src.write(x);
	}

	// Reference im2col in the beat order of window()
	std::vector<out_t>  ref;
	for(unsigned  f = 0; f < FRAMES; f++) {
		for(unsigned  oh = 0; oh < OH; oh++) {
			for(unsigned  m = 0; m < OW/c::L; m++) {
				for(unsigned  cf = 0; cf < c::CF; cf++) {
					for(unsigned  n = 0; n < c::NF; n++) {
						for(unsigned  j = 0; j < S; j++) {
							out_t  b;
							for(unsigned  l = 0; l < c::L; l++) {
								for(unsigned  g = 0; g < c::G; g++) {
									for(unsigned  kh = 0; kh < c::KH; kh++) {
										unsigned const  h = oh*c::SH + kh*c::DH;
										unsigned const  w = (m*c::L + l)*c::SW + (j*c::G + g)*c::DW;
										b[l][g][kh] = img[((f*c::H + h)*c::W + w)*c::CF + cf];
									}
								}
							}
							ref.push_back(b);
						}
					}
				}
			}
		}
	}

	// Invoke until the last expected beat, collecting the output after each
	// invocation
	hls::stream<out_t>  dst;
	unsigned  errors = 0;
	size_t  n = 0;
	long long  calls = 0;
	unsigned  idle = 0;
	while((n < ref.size()) && (idle < IDLE_MAX)) {
		dut(src, dst);
		calls++;
		bool  progress = !src.empty();
		while(!dst.empty()) {
			out_t const  y = dst.read();
			progress = true;
			if(n >= ref.size()) {
				if(errors++ < 10)  std::cerr << name << ": surplus beat." << std::endl;
				continue;
			}
			if(y != ref[n]) {
				if(errors++ < 10) {
					std::cerr << name << ": beat " << n << " is " << std::hex << ap_uint<out_t::width>(y)
						<< ", expected " << ap_uint<out_t::width>(ref[n]) << std::dec << '.' << std::endl;
				}
			}
			n++;
		}
		idle = progress? 0 : idle+1;
	}
	if(n < ref.size()) {
		std::cerr << name << ": " << n << " beats instead of " << ref.size() << '.' << std::endl;
		errors++;
	}
	if(!src.empty()) {
		std::cerr << name << ": input left over." << std::endl;
		errors++;
		while(!src.empty())  src.read();
	}

	// Throughput: one invocation per cycle of the RTL
	long long const  model = model_cycles<CFG>();
#ifndef __RTL_SIMULATION__
	if(calls != model) {
		std::cerr << name << ": " << calls << " invocations, RTL mux model " << model << '.' << std::endl;
		errors++;
	}
#endif
	std::cout << name << ": " << ref.size() << " beats, " << calls << " invocations, model " << model
		<< ": " << (errors? "FAIL" : "PASS") << std::endl;
	return  errors? 1 : 0;
}

template<unsigned  ID>
int check_cfg() {
	std::string const  name = "cfg" + std::to_string(ID);
	return  check<window_cfg<ID>>(name.c_str(), [](auto &src, auto &dst) { window_cfg<ID>::run(src, dst); });
}

template<unsigned... IDS>
int check_all(std::integer_sequence<unsigned, IDS...>) {
	int  errors = 0;
	for(int const  e : { check_cfg<IDS>()... })  errors += e;
	return  errors;
}

} // anonymous namespace

int main() {
	int  errors = check<top_cfg>("top", [](auto &src, auto &dst) { window_top(src, dst); });
#ifndef __RTL_SIMULATION__
	errors += check_all(std::make_integer_sequence<unsigned, WINDOW_CFG_COUNT>());
#endif
	std::cout << "WINDOW_TB " << (errors? "FAIL" : "PASS") << std::endl;
	return  errors;
}
