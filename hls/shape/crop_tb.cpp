/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Testbench of crop_top: multiple frames of distinct elements,
 *		every output element checked by its bit image.
 ****************************************************************************/
#include <iostream>
#include <vector>

#include "crop_top.hpp"

constexpr unsigned  NF = 3;	// frames

// Bit image of the n-th input element: a scrambled, mostly unique pattern
static ap_uint<EW> elem_bits(unsigned const  n) {
	return  ap_uint<EW>((n+1) * 2654435761u >> (32-EW));
}

int main() {

	// Reference: bit images of the elements inside the cropping borders
	std::vector<ap_uint<EW>>  ref;
	for(unsigned  f = 0; f < NF; f++) {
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
	if(ref.size() != NF*HO*WO*C) {
		std::cerr << "Reference of " << ref.size() << " elements instead of " << NF*HO*WO*C << '.' << std::endl;
		return  1;
	}

	// Feed all frames
	hls::stream<TV>  src;
	for(unsigned  n = 0; n < NF*H*W*C; n += SIMD) {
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
		crop_top(src, dst);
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
		std::cout << "Test passed: " << beats << " beats verified (cfg " << CROP_CFG << ", type " << CROP_TYPE << ")." << std::endl;
	}
	return  errors;
}
