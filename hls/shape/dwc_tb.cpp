/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "dwc_top.hpp"

#include <iostream>

// Passes n words, numbered from k, through the converters and checks the
// first m of them come out (all unless cut short)
static int process(unsigned const  k, unsigned const  n, unsigned const  m) {
	hls::stream<tensor<T, N1>>  in("in"), out("out");

	// Feed input
	for(unsigned  i = 0; i < n; i++) {
		tensor<T, N1>  v;
		for(unsigned  e = 0; e < N1; e++)  v[e] = T((k + i) * N1 + e);
		in.write(v);
	}

	// Call kernel enough times to drain pipeline
	for(unsigned  i = 0; i < 4 * n + 8; i++)
		Testbench_dwc(in, out);

	// Verify identity
	for(unsigned  i = 0; i < m; i++) {
		tensor<T, N1>  expected;
		for(unsigned  e = 0; e < N1; e++)  expected[e] = T((k + i) * N1 + e);
		if(out.empty()) {
			std::cout << "ERROR: missing output " << i << std::endl;
			return  1;
		}
		tensor<T, N1>  got = out.read();
		if(got != expected) {
			std::cout << "ERROR at " << i
				<< " expected " << expected << " got " << got << std::endl;
			return  1;
		}
	}
	if((m == n) && !out.empty()) {
		std::cout << "ERROR: surplus output" << std::endl;
		return  1;
	}
	while(!out.empty())  out.read();
	return  0;
}

int main() {
	int  errors = process(0, NumInWords, NumInWords);

#if FINN_CSIM_RESET
	// Mid-stream resets: an odd number of words leaves a wide word half
	// filled, then a reset and all words
	for(unsigned const  cut : { 1u, NumInWords/2 + 1, NumInWords - 1 }) {
		errors += process(1, cut, 0);
		Testbench_dwc_reset();
		errors += process(3, NumInWords, NumInWords);
	}
#endif
	if(errors)  return  1;
	std::cout << "Test passed: identity, then mid-stream resets." << std::endl;
	return  0;
}
