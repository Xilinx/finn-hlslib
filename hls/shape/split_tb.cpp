/******************************************************************************
 *  Copyright (c) 2024-2025, Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 * @author	Michal Danilowicz <danilowi@agh.edu.pl>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @brief Testbench for the channel split operation.
 *******************************************************************************/

#include "split_top.hpp"
#include <iostream>


int main() {
	hls::stream<T> src;
	hls::stream<T> dst[NUM_OUTPUTS];
	hls::stream<T> exp[NUM_OUTPUTS];

	{ // prepare stimulus and expected output
		unsigned  c = 0;
		for(unsigned  r = 0; r < REPS; r++) {
			for(unsigned  d = 0; d < NUM_OUTPUTS; d++) {
				for(unsigned  i = 0; i < FOLDS_PER_OUTPUT[d]; i++) {
					T const  x(ap_uint<T::width>(c++));
					src.write(x);
					exp[d].write(x);
				}
			}
		}
	}

	unsigned  timeout = 0;
	while(timeout < 100) {
		split_top(src, dst);

		bool  have = false;
		for(unsigned  d = 0; d < NUM_OUTPUTS; d++) {
			if(!dst[d].empty()) {
				auto const  y = dst[d].read();
				if(exp[d].empty()) {
					std::cerr << "Spurious output: " << y << std::endl;
					return  1;
				}
				auto const  ref = exp[d].read();
				if(y != ref) {
					std::cerr << "Output mismatch: " << y << " instead of " << ref << std::endl;
					return  1;
				}
				have = true;
			}
		}
		if(have)  timeout = 0;
		else  timeout++;
	}

	for(auto &s : exp) {
		if(!s.empty()) {
			std::cerr << "Missing output." << std::endl;
			return  1;
		}
	}

	return  0;
}
