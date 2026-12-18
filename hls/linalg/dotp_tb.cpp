/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Self-checking testbench of dotp() and dotp_dw().
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  Feeds FRAMES random input vectors of a configuration (dotp_top.hpp) and
 *  compares every output against a reference computed on plain integers:
 *  the sum of the products, the XNOR popcount for two Bipolar operands.
 *  Each configuration runs on dotp() or dotp_dw(), dense configurations
 *  also on dotp() behind the replaying input_gen<>.
 *
 *  dotp() takes the activations as its upstream delivers them: dense input
 *  vectors replayed NF times, each depthwise channel group once, with
 *  flit_t::last on every SF-th beat. In C simulation, the testbench also
 *  checks the timing of dotp(): it must take a beat in every invocation
 *  and write each output in the invocation after the one taking its last
 *  beat.
 *
 *  Then each kernel is reset in the middle of a frame (after 1, about half
 *  and all but one beat) and must compute the next full frame right.
 *
 *  The synthesis tops (DOTP_CFG) are checked in csim and cosim, their
 *  mid-stream resets in csim only; in csim only, every configuration of
 *  dotp_top.hpp runs as well.
 ***************************************************************************/
#include <iostream>
#include <random>
#include <string>
#include <utility>
#include <vector>

#include "dotp_top.hpp"

namespace {

constexpr unsigned  FRAMES = 3;
constexpr unsigned  IDLE_MAX = 100;	// invocations without progress

template<typename  TO, unsigned  PE>
long long out_elem(tensor<TO, PE> const &y, unsigned const  pe) {
	return  TO(y[pe]).to_int64();
}
template<typename  TO, unsigned  PE>
long long out_elem(tensor<TO, 1, PE> const &y, unsigned const  pe) {
	return  TO(y[0][pe]).to_int64();
}

/**
 * Runs a device under test, void(wgt, src, dst), on prepared input streams
 * and compares its outputs against ref. Unless timed is false, the DUT
 * must take an input beat in every invocation and write an output in every
 * SF-th.
 */
template<typename  CFG, typename  TS, typename  TD, typename  F>
unsigned run_dut(
	std::string const &name, F &&dut,
	hls::stream<typename CFG::wgt_t> &wgt, hls::stream<TS> &src,
	std::vector<std::vector<long long>> const &ref, bool const  timed
) {
	using  c = CFG;
	hls::stream<TD>  dst;
	unsigned  errors = 0;
	size_t  n = 0;
	long long  calls = 0;
	unsigned  idle = 0;
	while((n < ref.size()) && (idle < IDLE_MAX)) {
		bool  progress = !src.empty();
		dut(wgt, src, dst);
		calls++;
		while(!dst.empty()) {
			TD const  y = dst.read();
			progress = true;
			if(n >= ref.size()) {
				if(errors++ < 10)  std::cerr << name << ": surplus output." << std::endl;
				continue;
			}
			for(unsigned  pe = 0; pe < c::PE; pe++) {
				long long const  got = out_elem(y, pe);
				if(got != ref[n][pe]) {
					if(errors++ < 10) {
						std::cerr << name << ": output " << n << " PE " << pe << " is " << got
							<< ", expected " << ref[n][pe] << '.' << std::endl;
					}
				}
			}
			n++;
		}
#ifndef __RTL_SIMULATION__
		if(timed && (size_t(calls / c::SF) != n)) {
			if(errors++ < 10) {
				std::cerr << name << ": " << n << " outputs after " << calls << " invocations." << std::endl;
			}
		}
#endif
		idle = progress? 0 : idle+1;
	}
	if(n < ref.size()) {
		std::cerr << name << ": " << n << " outputs instead of " << ref.size() << '.' << std::endl;
		errors++;
	}
	if(!src.empty() || !wgt.empty()) {
		std::cerr << name << ": input left over." << std::endl;
		errors++;
		while(!src.empty())  src.read();
		while(!wgt.empty())  wgt.read();
	}
	std::cout << name << ": " << ref.size() << " outputs, " << calls << " invocations: "
		<< (errors? "FAIL" : "PASS") << std::endl;
	return  errors;
}

template<
	typename  CFG,
	typename  FD,	// dotp() under test
	typename  FC	// dense composite with input_gen<>
>
int check(
	std::string const &name, FD &&dut, FC &&composite,
	void (*const  reset)(), void (*const  reset_composite)()	// nullptr: no mid-stream resets
) {
	using  c = CFG;
	using  TI = typename c::TI;
	using  TW = typename c::TW;
	using  TO = typename c::TO;
	using  act_t = typename c::act_t;
	using  wgt_t = typename c::wgt_t;
	constexpr bool  XNOR = is_bipolar<TI> && is_bipolar<TW>;
	// Activation lanes per beat: SIMD, times PE for depthwise
	constexpr unsigned  LANES = c::DW? c::SIMD*c::PE : c::SIMD;
	// Distinct activation beats per input vector: replayed for dense
	constexpr unsigned  BEATS = c::DW? c::NF*c::SF : c::SF;

	std::minstd_rand  rng(4711);
	unsigned  errors = 0;

	// Weights w[tile][pe][simd] and activations a[f][beat][lane], lane
	// simd*PE + pe for depthwise
	auto const  w = [](unsigned  tile, unsigned  pe, unsigned  simd) {
		return  weight_value<TW>((tile*c::PE + pe)*c::SIMD + simd);
	};
	// (two more frames: a partial one and the one after a mid-stream reset)
	std::vector<long long>  a((FRAMES+2) * BEATS * LANES);
	for(auto &v : a)  v = elem_draw<TI>(rng());
	auto const  act = [&a](unsigned  f, unsigned  beat, unsigned  lane) { return  a[(f*BEATS + beat)*LANES + lane]; };

	// Reference outputs of frame f in order nf
	auto const  expect = [&](std::vector<std::vector<long long>> &ref, unsigned const  f) {
		for(unsigned  nf = 0; nf < c::NF; nf++) {
			std::vector<long long>  y(c::PE, 0);
			for(unsigned  pe = 0; pe < c::PE; pe++) {
				for(unsigned  sf = 0; sf < c::SF; sf++) {
					for(unsigned  simd = 0; simd < c::SIMD; simd++) {
						long long const  wv = w(nf*c::SF + sf, pe, simd);
						long long const  av = c::DW? act(f, nf*c::SF + sf, simd*c::PE + pe) : act(f, sf, simd);
						y[pe] += XNOR? (wv == av) : wv*av;
					}
				}
				if((y[pe] < elem_range<TO>::lo) || (elem_range<TO>::hi < y[pe])) {
					std::cerr << name << ": reference " << y[pe] << " exceeds the output type." << std::endl;
					errors++;
				}
			}
			ref.push_back(y);
		}
	};
	std::vector<std::vector<long long>>  ref;
	for(unsigned  f = 0; f < FRAMES; f++)  expect(ref, f);

	auto const  beat = [&](unsigned  f, unsigned  b) {
		act_t  x;
		for(unsigned  simd = 0; simd < c::SIMD; simd++) {
			for(unsigned  pe = 0; pe < (c::DW? c::PE : 1); pe++) {
				unsigned const  lane = c::DW? simd*c::PE + pe : simd;
				x.data()((lane + 1)*width_v<TI> - 1, lane*width_v<TI>) = to_bitimage(elem_of<TI>(act(f, b, lane)));
			}
		}
		return  x;
	};
	auto const  tile = [&](unsigned  t) {
		wgt_t  x;
		for(unsigned  pe = 0; pe < c::PE; pe++) {
			for(unsigned  simd = 0; simd < c::SIMD; simd++)  x[pe][simd] = elem_of<TW>(w(t, pe, simd));
		}
		return  x;
	};

	// dotp() input: the first n of the NF*SF beats of frame f, replayed dense
	// vectors framed by last every SF beats, with their weight tiles
	auto const  feed = [&](hls::stream<wgt_t> &wgt, hls::stream<flit_t<act_t>> &src, unsigned const  f, unsigned  n) {
		for(unsigned  nf = 0; nf < c::NF; nf++) {
			for(unsigned  sf = 0; sf < c::SF; sf++) {
				if(n == 0)  return;
				n--;
				auto const  x = beat(f, c::DW? nf*c::SF + sf : sf);
				src.write(flit_t<act_t>(sf == c::SF-1, act_t(ap_uint<act_t::width>(x))));
				if(!c::EMB)  wgt.write(tile(nf*c::SF + sf));
			}
		}
	};
	// Composite input: the first n of the SF beats of frame f and, streamed,
	// all weight tiles
	auto const  feed_composite = [&](hls::stream<wgt_t> &wgt, hls::stream<act_t> &src, unsigned const  f, unsigned const  n) {
		for(unsigned  sf = 0; sf < n; sf++)  src.write(act_t(ap_uint<act_t::width>(beat(f, sf))));
		if(!c::EMB) {
			for(unsigned  t = 0; t < c::WMEM; t++)  wgt.write(tile(t));
		}
	};

	{ // dotp()
		hls::stream<wgt_t>  wgt;
		hls::stream<flit_t<act_t>>  src;
		for(unsigned  f = 0; f < FRAMES; f++)  feed(wgt, src, f, c::NF*c::SF);
		errors += run_dut<c, flit_t<act_t>, typename c::out_t>(name, dut, wgt, src, ref, true);
	}
	if(!c::DW) { // composite: input_gen<> replay in front of dotp()
		hls::stream<wgt_t>  wgt;
		hls::stream<act_t>  src;
		for(unsigned  f = 0; f < FRAMES; f++)  feed_composite(wgt, src, f, c::SF);
		errors += run_dut<c, act_t, typename c::out_t>(name + "_composite", composite, wgt, src, ref, false);
	}

	// Mid-stream resets: part of a frame (after 1, about half and all but one
	// beat), stopped and reset, then a full frame. The composite takes all
	// weight tiles with its partial input, so that dotp() drains the stream
	// from input_gen<> before the reset.
	std::vector<std::vector<long long>>  ref1;
	expect(ref1, FRAMES+1);
	if(reset) {
		constexpr unsigned  N = c::NF*c::SF;
		for(unsigned const  cut : { 1u, N/2 + 1, N - 1 }) {
			hls::stream<wgt_t>  wgt;
			hls::stream<flit_t<act_t>>  src;
			hls::stream<typename c::out_t>  dst;
			feed(wgt, src, FRAMES, cut);
			for(unsigned  i = 0; i < N + IDLE_MAX; i++)  dut(wgt, src, dst);
			while(!dst.empty())  dst.read();
			while(!wgt.empty())  wgt.read();
			reset();

			feed(wgt, src, FRAMES+1, N);
			errors += run_dut<c, flit_t<act_t>, typename c::out_t>(
				name + " after a reset " + std::to_string(cut) + " beats into a frame", dut, wgt, src, ref1, false
			);
		}
	}
	if(!c::DW && reset_composite) {
		constexpr unsigned  N = c::SF;
		for(unsigned const  cut : { 1u, N/2 + 1, N - 1 }) {
			hls::stream<wgt_t>  wgt;
			hls::stream<act_t>  src;
			hls::stream<typename c::out_t>  dst;
			feed_composite(wgt, src, FRAMES, cut);
			for(unsigned  i = 0; i < c::NF*N + IDLE_MAX; i++)  composite(wgt, src, dst);
			while(!dst.empty())  dst.read();
			while(!wgt.empty())  wgt.read();
			reset_composite();

			feed_composite(wgt, src, FRAMES+1, N);
			errors += run_dut<c, act_t, typename c::out_t>(
				name + "_composite after a reset " + std::to_string(cut) + " beats into a frame",
				composite, wgt, src, ref1, false
			);
		}
	}
	return  errors? 1 : 0;
}

template<unsigned  ID>
int check_cfg() {
	using  c = dotp_cfg<ID>;
	return  check<c>(
		"cfg" + std::to_string(ID),
		[](auto &wgt, auto &src, auto &dst) { dotp_run<c>::dotp(wgt, src, dst); },
		[](auto &wgt, auto &src, auto &dst) { dotp_composite<c>::run(wgt, src, dst); },
		dotp_run<c>::reset, dotp_composite<c>::reset
	);
}

template<unsigned... IDS>
int check_all(std::integer_sequence<unsigned, IDS...>) {
	int  errors = 0;
	for(int const  e : { check_cfg<IDS>()... })  errors += e;
	return  errors;
}

} // anonymous namespace

int main() {
	int  errors = check<top_cfg>(
		"top",
		[](auto &wgt, auto &src, auto &dst) { dotp_top(wgt, src, dst); },
		[](auto &wgt, auto &src, auto &dst) { composite_top(wgt, src, dst); },
#if FINN_CSIM_RESET
		dotp_top_reset, composite_top_reset
#else
		nullptr, nullptr	// the RTL cannot be reset from here
#endif
	);
#ifndef __RTL_SIMULATION__
	errors += check_all(std::make_integer_sequence<unsigned, DOTP_CFG_COUNT>());
#endif
	std::cout << "DOTP_TB " << (errors? "FAIL" : "PASS") << std::endl;
	return  errors;
}
