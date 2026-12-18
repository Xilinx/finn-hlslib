/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "requant_top.hpp"

#include <array>
#include <iostream>
#include <vector>
#include <cmath>
#include <algorithm>

// Reference parameters (must match requant_top.cpp)
static float const ref_scales[PE][NF] = {
	{ 1.0f, 0.5f, 2.0f, -1.0f },
	{ 0.25f, 1.0f, -0.5f, 3.0f }
};
static float const ref_biases[PE][NF] = {
	{ 0.0f, 10.0f, -5.0f, 0.0f },
	{ 1.0f, 0.0f, 0.0f, -100.0f }
};

// Reference requant
static int ref_requant(int x, unsigned pe, unsigned nf) {
	float  scaled = float(x) * ref_scales[pe][nf] + ref_biases[pe][nf];
	int  rounded = int(std::lrintf(scaled));
	return  std::max(MIN_VAL, std::min(MAX_VAL, rounded));
}

// Requantizes n words from channel fold 0 on, counting the mismatches
static int process(unsigned const  n) {
	hls::stream<tensor<TI, PE>>  input_stream("input_stream");
	hls::stream<tensor<TO, PE>>  output_stream("output_stream");

	// Expected outputs
	std::vector<std::array<TO, PE>>  expected(n);

	// Generate test inputs: sweep values to exercise saturation
	int const  test_vals[] = { 0, 1, -1, 50, -50, 100, -100, 127, -128, 200, -200, 500 };
	constexpr unsigned  num_test = sizeof(test_vals) / sizeof(test_vals[0]);

	for(unsigned  w = 0; w < n; w++) {
		unsigned  nf = w % NF;
		tensor<TI, PE>  x;
		for(unsigned  pe = 0; pe < PE; pe++) {
			int  val = test_vals[(w * PE + pe) % num_test];
			x[pe] = TI(val);
			expected[w][pe] = TO(ref_requant(val, pe, nf));
		}
		input_stream.write(x);
	}

	// Call function-pipelined kernel (2× for latency margin)
	for(unsigned  i = 0; i < 2 * n; i++) {
		Testbench_requant(input_stream, output_stream);
	}

	// Verify
	int  errors = 0;
	for(unsigned  w = 0; w < n; w++) {
		auto const  y = output_stream.read();
		for(unsigned  pe = 0; pe < PE; pe++) {
			TO  got = y[pe];
			TO  exp = expected[w][pe];
			if(got != exp) {
				std::cout << "ERROR word " << w << " pe " << pe
					<< " expected " << int(exp) << " got " << int(got) << std::endl;
				errors++;
			}
		}
	}
	if(!output_stream.empty()) {
		std::cout << "ERROR: surplus output" << std::endl;
		errors++;
	}
	return  errors;
}

int main() {
	int  errors = process(NUM_WORDS);

#if FINN_CSIM_RESET
	// Mid-stream resets: part of the words, in the middle of the channel
	// folds, then a reset and all words from channel fold 0
	static_assert(NF > 2, "A reset in the middle of the channel folds needs NF > 2.");
	for(unsigned const  cut : { 1u, NF/2 + 1, NUM_WORDS - 1 }) {
		errors += process(cut);
		Testbench_requant_reset();
		errors += process(NUM_WORDS);
	}
#endif

	if(errors) {
		std::cout << errors << " errors detected." << std::endl;
		return  1;
	}
	std::cout << "Test passed. " << NUM_WORDS << " words and mid-stream resets verified." << std::endl;
	return  0;
}
