/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Self-checking testbench of window().
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  Feeds back-to-back frames of random pixels and compares every output
 *  beat against a reference im2col in the documented beat order. The C
 *  simulation also checks the throughput: the kernel must deliver the last
 *  beat one invocation after as many as the RTL with the same tap selection
 *  takes cycles (finn.util.window.Window.stream_cycles()), the extra one
 *  writing out the output register.
 *
 *  Every kernel is then reset in the middle of a frame (after 1, about half
 *  and all but one input beat) and must deliver the next full frame right.
 *
 *  The synthesis top (WINDOW_CFG, WINDOW_SELECT, WINDOW_RAM_STYLE) is
 *  checked in csim and cosim, its mid-stream resets in csim only. In csim
 *  only, every configuration of window_top.hpp runs with both tap
 *  selections and every row buffer storage.
 ***************************************************************************/
#include <algorithm>
#include <iostream>
#include <random>
#include <string>
#include <utility>
#include <vector>

#include "window_top.hpp"

namespace {

constexpr unsigned  FRAMES = 3;

/**
 * Cycles of the RTL from accepting the first input beat to accepting the
 * last output beat of FRAMES frames without stalls, a port of
 * Window.stream_cycles() in finn/util/window.py.
 */
template<typename  CFG>
long long model_cycles(bool const  shift) {
	using  c = CFG;
	long long const  s  = c::KW / c::G;
	long long const  p  = (c::KW-1)*c::DW + (c::L-1)*c::SW;
	long long const  oh = (c::H - (c::KH-1)*c::DH - 1)/c::SH + 1;
	long long const  ow = (c::W - (c::KW-1)*c::DW - 1)/c::SW + 1;
	long long const  lane_groups = ow / c::L;
	long long const  col_last  = p + (lane_groups-1)*c::L*c::SW;
	long long const  row_first = (c::KH-1)*c::DH;
	long long const  row_last  = row_first + (oh-1)*c::SH;
	// "mux" reads the taps in every sub-beat, "shift" releases them after
	// loading the last replay, so that the gap overlaps its S-1 sub-beats
	auto const  period = [&](long long  gap) {
		long long const  busy = s*c::NF;
		return  !shift? busy + gap : std::max(busy, (c::NF-1)*s + gap + 1);
	};

	long long const  inner =
		oh * lane_groups * (c::CF-1) * period(0) +
		oh * (lane_groups-1) * period((c::L*c::SW - 1)*c::CF) +
		(oh-1) * period(c::SH*c::W*c::CF + (p - col_last - 1)*c::CF);
	long long const  wrap = (c::H - row_last + row_first)*c::W*c::CF + (p - col_last - 1)*c::CF;
	long long const  lead = ((c::KH-1)*c::DH*c::W + p)*c::CF;
	return  lead + 1 + FRAMES*inner + (FRAMES-1)*period(wrap) + s*c::NF;
}

/** Reference im2col of the frames in img in the beat order of window() */
template<typename  CFG>
std::vector<typename CFG::out_t> reference(std::vector<typename CFG::in_t> const &img, unsigned const  frames) {
	using  c = CFG;
	using  out_t = typename c::out_t;
	constexpr unsigned  S  = c::KW / c::G;
	constexpr unsigned  OH = (c::H - (c::KH-1)*c::DH - 1)/c::SH + 1;
	constexpr unsigned  OW = (c::W - (c::KW-1)*c::DW - 1)/c::SW + 1;

	std::vector<out_t>  ref;
	for(unsigned  f = 0; f < frames; f++) {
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
	return  ref;
}

/**
 * Mid-stream resets: after 1, about half and all but one input beat of a
 * frame, the kernel is stopped and reset (reset()); a full frame of fresh
 * pixels must then come out right.
 */
template<
	typename  CFG,
	typename  F,	// device under test: void(src, dst)
	typename  R	// reset of the device under test: void()
>
int check_reset(std::string const &name, F &&dut, R &&reset) {
	using  c = CFG;
	using  elem_t = typename c::elem_t;
	using  in_t   = typename c::in_t;
	using  out_t  = typename c::out_t;
	constexpr unsigned  IN = c::H * c::W * c::CF;
	constexpr unsigned  IDLE_MAX = 1000;	// invocations without progress

	std::minstd_rand  rng(815);
	unsigned  errors = 0;
	for(unsigned const  cut : { 1u, IN/2 + 1, IN - 1 }) {
		hls::stream<in_t>  src;
		hls::stream<out_t>  dst;
		for(unsigned  i = 0; i < cut; i++) {
			in_t  x;
			for(unsigned  s = 0; s < c::SIMD; s++)  x[s] = elem_t(rng());
			src.write(x);
		}
		for(unsigned  idle = 0; idle < IDLE_MAX; ) {
			dut(src, dst);
			bool const  progress = !src.empty() || !dst.empty();
			while(!dst.empty())  dst.read();
			idle = progress? 0 : idle+1;
		}
		reset();

		std::vector<in_t>  img(IN);
		for(auto &x : img) {
			for(unsigned  s = 0; s < c::SIMD; s++)  x[s] = elem_t(rng());
			src.write(x);
		}
		std::vector<out_t> const  ref = reference<CFG>(img, 1);
		size_t  n = 0;
		unsigned  e = 0;
		for(unsigned  idle = 0; idle < IDLE_MAX; ) {
			dut(src, dst);
			bool  progress = !src.empty();
			while(!dst.empty()) {
				out_t const  y = dst.read();
				progress = true;
				if((n >= ref.size()) || (y != ref[n]))  e++;
				n++;
			}
			idle = progress? 0 : idle+1;
		}
		if((n != ref.size()) || !src.empty())  e++;
		if(e) {
			std::cerr << name << ": " << e << " errors in the frame after a reset " << cut << " beats into a frame ("
				<< n << " beats of " << ref.size() << ")." << std::endl;
			errors += e;
		}
	}
	std::cout << name << ": mid-stream resets: " << (errors? "FAIL" : "PASS") << std::endl;
	return  errors? 1 : 0;
}

template<
	typename  CFG,
	typename  F	// device under test: void(src, dst)
>
int check(std::string const &name, bool const  shift, F &&dut) {
	using  c = CFG;
	using  elem_t = typename c::elem_t;
	using  in_t   = typename c::in_t;
	using  out_t  = typename c::out_t;
	constexpr unsigned  IDLE_MAX = 1000;	// invocations without progress

	// Random frames, img[((f*H + h)*W + w)*CF + cf]
	std::minstd_rand  rng(4711);
	std::vector<in_t>  img(FRAMES * c::H * c::W * c::CF);
	hls::stream<in_t>  src;
	for(auto &x : img) {
		for(unsigned  s = 0; s < c::SIMD; s++)  x[s] = elem_t(rng());
		src.write(x);
	}

	std::vector<out_t> const  ref = reference<CFG>(img, FRAMES);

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

	// Throughput: one invocation per cycle of the RTL plus the last output
	long long const  model = model_cycles<CFG>(shift);
#ifndef __RTL_SIMULATION__
	if(calls != model+1) {
		std::cerr << name << ": " << calls << " invocations, RTL model " << model << " + 1." << std::endl;
		errors++;
	}
#endif
	std::cout << name << ": " << ref.size() << " beats, " << calls << " invocations, model " << model
		<< ": " << (errors? "FAIL" : "PASS") << std::endl;
	return  errors? 1 : 0;
}

template<unsigned  ID, window_select_e  SELECT, window_ram_e  RAM_STYLE>
int check_variant(char const *variant) {
	using  c = window_cfg<ID>;
	bool const  shift = (SELECT == window_select_e::SHIFT) || ((SELECT == window_select_e::AUTO) && (c::L > 1));
	auto const  dut = [](auto &src, auto &dst) { c::template run<SELECT, RAM_STYLE>(src, dst); };
	std::string const  name = "cfg" + std::to_string(ID) + variant;
	return
		check<c>(name, shift, dut) +
		check_reset<c>(name, dut, []() { c::template reset<SELECT, RAM_STYLE>(); });
}

template<unsigned  ID>
int check_cfg() {
	using  sel = window_select_e;
	using  ram = window_ram_e;
	return
		check_variant<ID, sel::MUX,   ram::AUTO>("_mux") +
		check_variant<ID, sel::SHIFT, ram::AUTO>("_shift") +
		check_variant<ID, sel::AUTO,  ram::SHIFT>("_srl") +
		check_variant<ID, sel::AUTO,  ram::DISTRIBUTED>("_lutram") +
		check_variant<ID, sel::AUTO,  ram::BLOCK>("_bram");
}

template<unsigned... IDS>
int check_all(std::integer_sequence<unsigned, IDS...>) {
	int  errors = 0;
	for(int const  e : { check_cfg<IDS>()... })  errors += e;
	return  errors;
}

} // anonymous namespace

int main() {
	bool const  top_shift = (TOP_SELECT == window_select_e::SHIFT) || ((TOP_SELECT == window_select_e::AUTO) && (top_cfg::L > 1));
	auto const  top = [](auto &src, auto &dst) { window_top(src, dst); };
	int  errors = check<top_cfg>("top", top_shift, top);
#if FINN_CSIM_RESET
	errors += check_reset<top_cfg>("top", top, window_top_reset);
#endif
#ifndef __RTL_SIMULATION__
	errors += check_all(std::make_integer_sequence<unsigned, WINDOW_CFG_COUNT>());
#endif
	std::cout << "WINDOW_TB " << (errors? "FAIL" : "PASS") << std::endl;
	return  errors;
}
