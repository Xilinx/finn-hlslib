/****************************************************************************
 * Copyright (C) 2025, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "layernorm_top.hpp"
#include <cstdlib>
#include <cmath>


// how much to test
constexpr unsigned  ROUNDS = 7;


// Function to calculate mean
static float mean(float const *const  array, unsigned const  size) {
	float  sum = 0.f;
	for(unsigned  i = 0; i < size; i++) {
		sum += array[i];
	}
	return  sum / size;
}

// Function to calculate variance
static float variance(float const *const  array, unsigned const  size, float const  mean) {
	float  sum = 0.f;
	for(unsigned  i = 0; i < size; i++) {
		float const  d = array[i] - mean;
		sum += d*d;
	}
	return  sum / size;
}

static void ref_layernorm(float const *const  input, float *const  output, unsigned const  length) {
	float const  mean_val = mean(input, length);
	float const  variance_val = variance(input, length, mean_val);
	for(unsigned  i = 0; i < length; i++) {
		output[i] = (input[i] - mean_val) / sqrt(variance_val + 1e-5);
	}
}

static bool closeEnough(float const  num1, float const  num2, float const  tolerance) {
	return  std::abs(num1 - num2) <= tolerance;
}


// Feeds the first n of the N/SIMD beats of round r into src and its reference into ref_out
static void feed(
	hls::stream<tensor<TI, SIMD>> &src, float *const  ref_out,
	unsigned const  r, unsigned const  n = N/SIMD
) {
	float  ref_in[N];
	for (unsigned i=0; i<N; i+=SIMD) {
		tensor<TI, SIMD>  x;
		for(unsigned j=0; j<SIMD; j++) {
			TI const  ref_val = (r+1) * (i + j);
			x[j] = ref_val;
			ref_in[i+j] = float(ref_val);
		}
		if(i/SIMD < n)  src.write(x);
	}
	ref_layernorm(ref_in, ref_out, N);
}

// Runs the top until the output stays quiet, checking the outputs against
// the rounds of ref_out
static unsigned run(hls::stream<tensor<TI, SIMD>> &src, float const (*const  ref_out)[N], unsigned const  rounds) {
	hls::stream<tensor<TO, SIMD>>  dst;
	unsigned  r = 0;
	unsigned  i = 0;
	unsigned  errors = 0;

	unsigned  timeout = 0;
	while(timeout < 200) {
		layernorm_top(src, dst);
		if(dst.empty())  timeout++;
		else if(r < rounds) {
			auto const  y = dst.read();
			for(unsigned j=0; j<SIMD; j++) {
				TO  val = y[j];
				if(!closeEnough(val, ref_out[r][i+j], 1e-5)) {
					std::cerr << "Error: "  << val << " !=  " << ref_out[r][i+j] << std::endl;
					errors++;
				}
			}
			i += SIMD;
			if(i == N) {
				i = 0;
				r++;
			}
			timeout = 0;
		}
	}
	if(r < rounds) {
		std::cerr << "Missing output: " << r << " rounds instead of " << rounds << '.' << std::endl;
		errors++;
	}
	if(!dst.empty()) {
		std::cerr << "Extraneous output." << std::endl;
		errors++;
	}
	return  errors;
}

int main() {
	hls::stream<tensor<TI, SIMD>>  src;

	// Reference output
	static float  ref_out[ROUNDS][N];

	// Create the input stream (and test stream)
	for(unsigned r=0; r<ROUNDS; r++)  feed(src, ref_out[r], r);
	unsigned  errors = run(src, ref_out, ROUNDS);

#if FINN_CSIM_RESET
	// Mid-stream resets: part of a vector (after 1, about half and all but
	// one beat), reset, then a full vector
	constexpr unsigned  NB = N/SIMD;
	for(unsigned const  cut : { 1u, NB/2 + 1, NB - 1 }) {
		hls::stream<tensor<TO, SIMD>>  dst;
		feed(src, ref_out[0], 2, cut);
		for(unsigned  timeout = 0; timeout < 200; ) {	// until the output stays quiet
			layernorm_top(src, dst);
			timeout = dst.empty()? timeout+1 : 0;
			while(!dst.empty())  dst.read();
		}
		layernorm_top_reset();
		while(!src.empty())  src.read();	// the upstream is reset as well

		feed(src, ref_out[0], 4);
		unsigned const  e = run(src, ref_out, 1);
		if(e)  std::cerr << "Failed after a reset " << cut << " beats into a vector." << std::endl;
		errors += e;
	}
#endif
	if(errors == 0)  std::cout << "Test passed: " << ROUNDS << " vectors, then mid-stream resets." << std::endl;
	return  errors;
}
