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


constexpr unsigned  GROUP = NUM_FOLDS0 + NUM_FOLDS1 + NUM_FOLDS2;	// input words per repetition

// Splits reps repetitions of words numbered from c, the first n words only
// if n is given, checking the outputs unless cut short
static int process(unsigned  c, unsigned const  reps, unsigned  n = ~0u) {
	bool const  check = n == ~0u;
	hls::stream<T> src;
	hls::stream<T> dst[NUM_OUTPUTS];
	hls::stream<T> exp[NUM_OUTPUTS];

	// prepare stimulus and expected output
	for(unsigned  r = 0; r < reps; r++) {
		for(unsigned  d = 0; d < NUM_OUTPUTS; d++) {
			for(unsigned  i = 0; i < FOLDS_PER_OUTPUT[d]; i++) {
				if(n == 0)  break;
				n--;
				T const  x(ap_uint<T::width>(c++));
				src.write(x);
				exp[d].write(x);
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
				have = true;
				if(!check)  continue;
				if(exp[d].empty()) {
					std::cerr << "Spurious output: " << y << std::endl;
					return  1;
				}
				auto const  ref = exp[d].read();
				if(y != ref) {
					std::cerr << "Output mismatch: " << y << " instead of " << ref << std::endl;
					return  1;
				}
			}
		}
		if(have)  timeout = 0;
		else  timeout++;
	}

	if(check) {
		for(auto &s : exp) {
			if(!s.empty()) {
				std::cerr << "Missing output." << std::endl;
				return  1;
			}
		}
	}
	return  0;
}

int main() {
	int  errors = process(0, REPS);

#if FINN_CSIM_RESET
	// Mid-stream resets: part of a repetition (after 1, about half and all
	// but one word), reset, then two full repetitions
	for(unsigned const  cut : { 1u, GROUP/2 + 1, GROUP - 1 }) {
		process(7, 1, cut);
		split_top_reset();
		if(process(11, 2)) {
			std::cerr << "Failed after a reset " << cut << " words into a repetition." << std::endl;
			errors++;
		}
	}
#endif
	if(errors == 0)  std::cout << "Test passed." << std::endl;
	return  errors;
}
