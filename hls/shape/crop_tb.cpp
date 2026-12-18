/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Testbench of crop_top: multiple frames of distinct elements,
 *		every output element checked by its bit image; then, in C
 *		simulation, a full frame after resets in the middle of a frame.
 ****************************************************************************/
#include <iostream>
#include <string>
#include <vector>

#include "crop_top.hpp"

constexpr unsigned  NF = 3;	// frames

// Bit image of the n-th input element: a scrambled, mostly unique pattern
static ap_uint<EW> elem_bits(unsigned const  n) {
	return  ap_uint<EW>((n+1) * 2654435761u >> (32-EW));
}

// Input beats of frame f, the first n of them
constexpr unsigned  IN = H*W*C/SIMD;	// input beats per frame
static void feed(hls::stream<TV> &src, unsigned const  f, unsigned const  n = IN) {
	for(unsigned  b = 0; b < n; b++) {
		TV  x;
		for(unsigned  i = 0; i < SIMD; i++)  x[i] = from_bitimage<elem_t>(elem_bits(f*H*W*C + b*SIMD + i));
		src.write(x);
	}
}

// Reference of frames f0, ...: bit images of the elements inside the cropping borders
static std::vector<ap_uint<EW>> reference(unsigned const  f0, unsigned const  nf) {
	std::vector<ap_uint<EW>>  ref;
	for(unsigned  f = f0; f < f0+nf; f++) {
		for(unsigned  h = 0; h < H; h++) {
			for(unsigned  w = 0; w < W; w++) {
				bool const  keep =
					(CROP_N <= h) && (h < H-CROP_S) &&
					(CROP_W <= w) && (w < W-CROP_E);
				if(keep) {
					for(unsigned  c = 0; c < C; c++)  ref.push_back(elem_bits(((f*H + h)*W + w)*C + c));
				}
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
	while(timeout < 100) {
		crop_top(src, dst);
		if(dst.empty())  timeout++;
		else {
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
	return  errors;
}

int main() {
	std::vector<ap_uint<EW>> const  ref = reference(0, NF);
	if(ref.size() != NF*HO*WO*C) {
		std::cerr << "Reference of " << ref.size() << " elements instead of " << NF*HO*WO*C << '.' << std::endl;
		return  1;
	}

	// All frames back to back
	hls::stream<TV>  src;
	for(unsigned  f = 0; f < NF; f++)  feed(src, f);
	unsigned  errors = run(src, ref, "Frames");

#if FINN_CSIM_RESET
	// Mid-stream resets: part of a frame (after 1, about half and all but one
	// input beat), reset, then a full frame
	unsigned  f = NF;
	for(unsigned const  cut : { 1u, IN/2 + 1, IN - 1 }) {
		hls::stream<TV>  dst;
		feed(src, f++, cut);
		for(unsigned  timeout = 0; timeout < 100; ) {	// until the output stays quiet
			crop_top(src, dst);
			timeout = dst.empty()? timeout+1 : 0;
			while(!dst.empty())  dst.read();
		}
		crop_top_reset();
		while(!src.empty())  src.read();	// the upstream is reset as well

		feed(src, f);
		errors += run(src, reference(f++, 1), "Frame after a reset " + std::to_string(cut) + " beats into a frame");
	}
#endif

	if(errors == 0) {
		std::cout << "Test passed: " << ref.size()/SIMD << " beats, then mid-stream resets (cfg " << CROP_CFG << ", type " << CROP_TYPE << ")." << std::endl;
	}
	return  errors;
}
