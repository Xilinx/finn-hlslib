/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Testbench of lookup_ext_top: every embedding and out-of-bounds
 *		indices looked up, every output word checked, the out-of-bounds
 *		count and interrupt checked, then acknowledged in parts, in full
 *		and repeatedly; in C simulation, the count after a reset.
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

	// Run until the output stays quiet, validating on the fly. The AXI-Lite
	// register oob_count is two: the value the software wrote last (ack),
	// which the kernel reads on every call, and the count it reports.
	hls::stream<T_DST>  dst;
	unsigned  cnt = 0;
	unsigned  errors = 0;
	unsigned  ack = 0;
	unsigned  oob_count = 0;
	bool  oob_irq = false;
	auto const  run = [&]() {
		unsigned  timeout = 0;
		while(timeout < 300) {
			unsigned  oob_reg = ack;
			lookup_ext_top(src, dst, mem, NumEmbeddings, oob_reg, oob_irq);
			oob_count = oob_reg;
			if(dst.empty())  timeout++;
			else {
				while(!dst.empty()) {
					T_DST const  y = dst.read();
					unsigned const  n = cnt / EmbeddingSize;
					unsigned const  k = cnt % EmbeddingSize;
					unsigned const  idx = n < NIN? index_of(n) : NumEmbeddings;	// later: out of bounds
					T_DST const  exp = word_of(idx < NumEmbeddings? idx : 0, k);
					if(y != exp) {
						std::cerr
							<< "Output mismatch at " << n << " (index " << idx << "), word " << k << ": "
							<< "got " << y.to_string(16) << ", exp " << exp.to_string(16) << std::endl;
						errors++;
					}
					cnt++;
				}
				timeout = 0;
			}
		}
	};
	auto const  check_count = [&](char const *const  what, unsigned const  exp) {
		if((oob_count != exp) || (oob_irq != (exp != 0))) {
			std::cerr
				<< what << ": out-of-bounds count " << oob_count << ", irq " << oob_irq
				<< " instead of " << exp << ", " << (exp != 0) << '.' << std::endl;
			errors++;
		}
	};

	// The lookups, no acknowledge yet
	run();
	if(cnt != NIN*EmbeddingSize) {
		std::cerr << (cnt < NIN*EmbeddingSize? "Missing" : "Extra") << " output: " << cnt << " words instead of " << NIN*EmbeddingSize << '.' << std::endl;
		errors++;
	}
	check_count("Lookups", oob_exp);

	// Acknowledges: a write of v takes v off the count. A write is seen as a
	// change of the written value, so that a repeated value acknowledges once.
	static_assert(NIN >= 18, "Two acknowledges need at least 3 out-of-bounds lookups.");
	ack = 1;	// part of the count
	run();
	check_count("Acknowledge of 1", oob_exp - 1);
	run();	// the same value again: no new write
	check_count("Repeated acknowledge of 1", oob_exp - 1);
	ack = oob_exp - 1;	// the rest
	run();
	check_count("Acknowledge of the rest", 0);

	// Counting resumes from zero; the acknowledge register still holds the
	// last write, which must not be taken again
	unsigned  oob_more = 0;
	for(unsigned  n = 0; n < 3; n++) {
		src.write(T_SRC(NumEmbeddings + n));
		oob_more++;
	}
	unsigned const  cnt0 = cnt;
	run();
	if(cnt - cnt0 != oob_more*EmbeddingSize) {
		std::cerr << "Out-of-bounds lookups after the acknowledge: " << (cnt - cnt0) << " words." << std::endl;
		errors++;
	}
	check_count("Lookups after the acknowledge", oob_more);
	ack = 0;	// acknowledges nothing, ...
	run();
	check_count("Acknowledge of 0", oob_more);
	ack = oob_more;	// ... but makes the same value as before a new write
	run();
	check_count("Acknowledge of all", 0);

#if FINN_CSIM_RESET
	// Reset with lookups counted: the count restarts from zero, as does the
	// register oob_count, which a reset clears as well
	for(unsigned  n = 0; n < 2; n++)  src.write(T_SRC(NumEmbeddings + n));
	run();
	check_count("Lookups before the reset", 2);
	lookup_ext_top_reset();
	ack = 0;
	src.write(T_SRC(NumEmbeddings));
	run();
	check_count("Lookups after the reset", 1);
	ack = 1;
	run();
	check_count("Acknowledge after the reset", 0);
#endif

	if(errors == 0) {
		std::cout << "Test passed: " << cnt << " words, " << oob_exp << " out-of-bounds lookups verified (cfg " << LOOKUP_EXT_CFG << ")." << std::endl;
	}
	return  errors;
}
