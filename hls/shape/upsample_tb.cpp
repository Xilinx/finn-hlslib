/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Testbench of upsample_top: multiple frames of distinct elements,
 *		every output element checked by its bit image against the
 *		nearest neighbor at the pixel midpoint.
 ****************************************************************************/
#include <iostream>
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

int main() {

	// Reference: bit images of the selected input elements
	std::vector<ap_uint<EW>>  ref;
	for(unsigned  f = 0; f < NF; f++) {
		for(unsigned  ho = 0; ho < HO; ho++) {
			unsigned const  hi = source(ho, HI, HO);
			for(unsigned  wo = 0; wo < WO; wo++) {
				unsigned const  wi = source(wo, WI, WO);
				for(unsigned  c = 0; c < C; c++)  ref.push_back(elem_bits(((f*HI + hi)*WI + wi)*C + c));
			}
		}
	}

	// Feed all frames
	hls::stream<TV>  src;
	for(unsigned  n = 0; n < NF*HI*WI*C; n += SIMD) {
		TV  x;
		for(unsigned  i = 0; i < SIMD; i++)  x[i] = from_bitimage<elem_t>(elem_bits(n+i));
		src.write(x);
	}

	// Run until the output stays quiet, validating on the fly
	hls::stream<TV>  dst;
	unsigned  beats = 0;
	unsigned  errors = 0;
	unsigned  timeout = 0;
	while(timeout < 100) {
		upsample_top(src, dst);
		if(dst.empty())  timeout++;
		else {
			TV const  y = dst.read();
			for(unsigned  i = 0; i < SIMD; i++) {
				unsigned const  k = beats*SIMD + i;
				ap_uint<EW> const  got = to_bitimage(y[i]);
				if((k < ref.size()) && (got != ref[k])) {
					std::cerr
						<< "Output mismatch at beat " << beats << ", lane " << i << ": "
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
			<< (beats*SIMD < ref.size()? "Missing" : "Extra") << " output: "
			<< beats << " beats instead of " << ref.size()/SIMD << '.' << std::endl;
		errors++;
	}
	if(!src.empty()) {
		std::cerr << "Input not consumed." << std::endl;
		errors++;
	}

	if(errors == 0) {
		std::cout << "Test passed: " << beats << " beats verified (cfg " << UPSAMPLE_CFG << ", type " << UPSAMPLE_TYPE << ")." << std::endl;
	}
	return  errors;
}
