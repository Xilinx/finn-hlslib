/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Testbench of upsample_top: multiple frames of distinct elements,
 *		every output element checked by its bit image against the
 *		nearest neighbor at the pixel midpoint; then, in C simulation,
 *		a full frame after resets in the middle of a frame.
 ****************************************************************************/
#include <iostream>
#include <string>
#include <vector>

#include "upsample_top.hpp"

constexpr unsigned  NF = 2;	// frames

// Bit image of the n-th input element: a scrambled, mostly unique pattern
static ap_uint<EW> elem_bits(unsigned const  n) {
	return  ap_uint<EW>((n+1) * 2654435761u >> (32-EW));
}

// Input index of output index o of a dimension upsampled from X to Y:
// the input pixel under the midpoint of the output pixel, floor((o+1/2)*X/Y)
static unsigned source(unsigned const  o, unsigned const  x, unsigned const  y) {
	return (2*o + 1) * x / (2*y);
}

// Input beats of frame f, the first n of them
constexpr unsigned  IN = HI*WI*C/SIMD;	// input beats per frame
constexpr unsigned  OUT = HO*WO*C/SIMD;	// output beats per frame
static void feed(hls::stream<TV> &src, unsigned const  f, unsigned const  n = IN) {
	for(unsigned  b = 0; b < n; b++) {
		TV  x;
		for(unsigned  i = 0; i < SIMD; i++)  x[i] = from_bitimage<elem_t>(elem_bits(f*HI*WI*C + b*SIMD + i));
		src.write(x);
	}
}

// Reference of frames f0, ...: bit images of the selected input elements
static std::vector<ap_uint<EW>> reference(unsigned const  f0, unsigned const  nf) {
	std::vector<ap_uint<EW>>  ref;
	for(unsigned  f = f0; f < f0+nf; f++) {
		for(unsigned  ho = 0; ho < HO; ho++) {
			unsigned const  hi = source(ho, HI, HO);
			for(unsigned  wo = 0; wo < WO; wo++) {
				unsigned const  wi = source(wo, WI, WO);
				for(unsigned  c = 0; c < C; c++)  ref.push_back(elem_bits(((f*HI + hi)*WI + wi)*C + c));
			}
		}
	}
	return  ref;
}

// Runs the top until the output stays quiet, validating on the fly
static unsigned run(hls::stream<TV> &src, std::vector<ap_uint<EW>> const &ref, std::string const &phase) {
	hls::stream<TV>  dst;
	unsigned  beats = 0;
	unsigned  errors = 0;
	unsigned  timeout = 0;
	unsigned  calls = 0;	// calls of the top, one per cycle of the free-running RTL
	unsigned  last = 0;	// call of the previous beat
	unsigned  spacings = 0;	// beats checked to follow their predecessor
	unsigned  stalls = 0;
	while(timeout < 100) {
		upsample_top(src, dst);
		calls++;
		if(dst.empty())  timeout++;
		else {
#if FINN_CSIM_RESET
			// The top is the C model (in co-simulation, the calls only carry
			// the RTL's transactions): with all input available, each beat from
			// the first of the second frame on follows its predecessor in the
			// next call, as the RTL emits one beat per cycle
			if(beats >= OUT) {
				spacings++;
				if(calls - last != 1) {
					std::cerr
						<< phase << ": beat " << beats << " " << calls - last
						<< " calls after its predecessor instead of 1." << std::endl;
					stalls++;
				}
			}
			last = calls;
#endif
			TV const  y = dst.read();
			for(unsigned  i = 0; i < SIMD; i++) {
				unsigned const  k = beats*SIMD + i;
				ap_uint<EW> const  got = to_bitimage(y[i]);
				if((k < ref.size()) && (got != ref[k])) {
					std::cerr
						<< phase << ": output mismatch at beat " << beats << ", lane " << i << ": "
						<< "got " << got.to_string(16) << ", exp " << ref[k].to_string(16) << std::endl;
					errors++;
				}
			}
			beats++;
			timeout = 0;
		}
	}
	if(beats*SIMD != ref.size()) {
		std::cerr
			<< phase << ": " << (beats*SIMD < ref.size()? "missing" : "extra") << " output: "
			<< beats << " beats instead of " << ref.size()/SIMD << '.' << std::endl;
		errors++;
	}
	if(!src.empty()) {
		std::cerr << phase << ": input not consumed." << std::endl;
		errors++;
	}
	std::cout
		<< phase << ": " << beats << " beats of " << ref.size()/SIMD << " compared, "
		<< spacings << " spacings checked, " << stalls << " stalls." << std::endl;
	return  errors + stalls;
}

int main() {
	std::cout
		<< "Configuration " << UPSAMPLE_CFG << ", type " << UPSAMPLE_TYPE << ": " << HI << 'x' << WI << " to "
		<< HO << 'x' << WO << ", CF=" << CF << ", SIMD=" << SIMD << ", beat " << TV::width << " bits." << std::endl;

	// All frames back to back
	hls::stream<TV>  src;
	for(unsigned  f = 0; f < NF; f++)  feed(src, f);
	std::vector<ap_uint<EW>> const  ref = reference(0, NF);
	unsigned  errors = run(src, ref, "Frames");

#if FINN_CSIM_RESET
	// Mid-stream resets: part of a frame (after 1, about half and all but one
	// input beat), reset, then a full frame
	unsigned  f = NF;
	for(unsigned const  cut : { 1u, IN/2 + 1, IN - 1 }) {
		hls::stream<TV>  dst;
		feed(src, f++, cut);
		for(unsigned  timeout = 0; timeout < 100; ) {	// until the output stays quiet
			upsample_top(src, dst);
			timeout = dst.empty()? timeout+1 : 0;
			while(!dst.empty())  dst.read();
		}
		upsample_top_reset();
		while(!src.empty())  src.read();	// the upstream is reset as well

		feed(src, f);
		errors += run(src, reference(f++, 1), "Frame after a reset " + std::to_string(cut) + " beats into a frame");
	}
#endif

	if(errors == 0) {
		std::cout << "Test passed: " << ref.size()/SIMD << " beats, then mid-stream resets (cfg " << UPSAMPLE_CFG << ", type " << UPSAMPLE_TYPE << ")." << std::endl;
	}
	return  errors;
}
