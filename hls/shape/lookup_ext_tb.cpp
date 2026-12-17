/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Testbench of lookup_ext_top: every embedding and out-of-bounds
 *		indices looked up, every output word checked, the out-of-bounds
 *		count and interrupt checked at the end.
 ****************************************************************************/
#include <cstdint>
#include <iostream>

#include "lookup_ext_top.hpp"

// Indices fed: a permutation of all embeddings (37 is prime to every table
// size), every 7th replaced by an out-of-bounds index
constexpr unsigned  NIN = NumEmbeddings + 13;
static unsigned index_of(unsigned const  n) {
	return  n%7 == 3? NumEmbeddings + n : n*37 % NumEmbeddings;
}

// Word k of embedding i: a scrambled pattern
static T_DST word_of(unsigned const  i, unsigned const  k) {
	T_DST  w = 0;
	for(unsigned  b = 0; b < MemBits; b += 32) {
		w(b+31, b) = uint32_t((((i*EmbeddingSize + k) << 2) + b/32 + 1) * 2654435761u);
	}
	return  w;
}

static T_DST  mem[MEM_DEPTH];

int main() {
	// Table in memory: the embeddings at aligned offsets, zero words between
	for(unsigned  i = 0; i < NumEmbeddings; i++) {
		for(unsigned  k = 0; k < (1u << EmbeddingAlign); k++) {
			mem[(i << EmbeddingAlign) + k] = k < EmbeddingSize? word_of(i, k) : T_DST(0);
		}
	}

	hls::stream<T_SRC>  src;
	unsigned  oob_exp = 0;
	for(unsigned  n = 0; n < NIN; n++) {
		unsigned const  idx = index_of(n);
		src.write(T_SRC(idx));
		oob_exp += idx >= NumEmbeddings;
	}

	// Run until the output stays quiet, validating on the fly. The software
	// writes no acknowledge (oob_count input 0); the output is kept apart.
	hls::stream<T_DST>  dst;
	unsigned  cnt = 0;
	unsigned  errors = 0;
	unsigned  timeout = 0;
	unsigned  oob_count = 0;
	bool  oob_irq = false;
	while(timeout < 300) {
		unsigned  oob_reg = 0;
		lookup_ext_top(src, dst, mem, NumEmbeddings, oob_reg, oob_irq);
		oob_count = oob_reg;
		if(dst.empty())  timeout++;
		else {
			while(!dst.empty()) {
				T_DST const  y = dst.read();
				unsigned const  n = cnt / EmbeddingSize;
				unsigned const  k = cnt % EmbeddingSize;
				if(n < NIN) {
					unsigned const  idx = index_of(n);
					T_DST const  exp = word_of(idx < NumEmbeddings? idx : 0, k);
					if(y != exp) {
						std::cerr
							<< "Output mismatch at " << n << " (index " << idx << "), word " << k << ": "
							<< "got " << y.to_string(16) << ", exp " << exp.to_string(16) << std::endl;
						errors++;
					}
				}
				cnt++;
			}
			timeout = 0;
		}
	}
	if(cnt != NIN*EmbeddingSize) {
		std::cerr << (cnt < NIN*EmbeddingSize? "Missing" : "Extra") << " output: " << cnt << " words instead of " << NIN*EmbeddingSize << '.' << std::endl;
		errors++;
	}
	if((oob_count != oob_exp) || (oob_irq != (oob_exp != 0))) {
		std::cerr << "Out-of-bounds count " << oob_count << ", irq " << oob_irq << " instead of " << oob_exp << ", " << (oob_exp != 0) << '.' << std::endl;
		errors++;
	}

	if(errors == 0) {
		std::cout << "Test passed: " << cnt << " words, " << oob_count << " out-of-bounds lookups verified (cfg " << LOOKUP_EXT_CFG << ")." << std::endl;
	}
	return  errors;
}
