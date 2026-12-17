/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Testbench of lookup_top: every embedding looked up, every output
 *		element checked by its bit image.
 ****************************************************************************/
#include <iostream>

#include "lookup_top.hpp"

// Indices fed: a permutation of all embeddings (37 is prime to every table
// size), then some more
constexpr unsigned  NIN = NumEmbeddings + 13;
static unsigned index_of(unsigned const  n) {
	return  n*37 % NumEmbeddings;
}

// Bit image of element j of embedding i, the formula lookup.hbc generates
// the table from: a scrambled pattern of EW bits
static ap_uint<EW> embedding_bits(unsigned const  i, unsigned const  j) {
	return  ap_uint<EW>(uint32_t((i*EmbeddingDim + j + 1) * 2654435761u) >> (32-EW));
}

int main() {
	hls::stream<TI>  src;
	for(unsigned  n = 0; n < NIN; n++)  src.write(TI(ap_uint<TI::width>(index_of(n))));

	// Run until the output stays quiet, validating on the fly
	hls::stream<TO>  dst;
	unsigned  cnt = 0;
	unsigned  errors = 0;
	unsigned  timeout = 0;
	while(timeout < 100) {
		lookup_top(src, dst);
		if(dst.empty())  timeout++;
		else {
			TO const  y = dst.read();
			if(cnt < NIN) {
				unsigned const  i = index_of(cnt);
				for(unsigned  j = 0; j < EmbeddingDim; j++) {
					ap_uint<EW> const  got = to_bitimage(y[j]);
					ap_uint<EW> const  exp = embedding_bits(i, j);
					if(got != exp) {
						std::cerr
							<< "Output mismatch at " << cnt << " (index " << i << "), element " << j << ": "
							<< "got " << got.to_string(16) << ", exp " << exp.to_string(16) << std::endl;
						errors++;
					}
				}
			}
			cnt++;
			timeout = 0;
		}
	}
	if(cnt != NIN) {
		std::cerr << (cnt < NIN? "Missing" : "Extra") << " output: " << cnt << " instead of " << NIN << '.' << std::endl;
		errors++;
	}

	if(errors == 0) {
		std::cout << "Test passed: " << cnt << " lookups verified (cfg " << LOOKUP_CFG << ")." << std::endl;
	}
	return  errors;
}
