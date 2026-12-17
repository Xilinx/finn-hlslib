/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Self-checking testbench of the DMA kernels, see dma_top.hpp.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include <iostream>
#include "dma_top.hpp"

static word_t word(unsigned  i) {
	word_t  w;
	for(unsigned  b = 0; b < 8; b++)  w[b] = ap_int<8>(int(i*8 + b));
	return  w;
}

int main() {
	unsigned  errors = 0;
	static word_t  mem[REPS*WORDS];
	static word_t  back[REPS*WORDS];
	for(unsigned  i = 0; i < REPS*WORDS; i++)  mem[i] = word(i);

	{ // memory to stream, consecutive repetitions
		hls::stream<word_t>  s;
		mem2stream_top(mem, s, REPS);
		for(unsigned  i = 0; i < REPS*WORDS; i++) {
			if(s.empty() || (s.read() != mem[i])) {
				std::cerr << "mem2stream: word " << i << std::endl;
				errors++;
				break;
			}
		}
		if(!s.empty())  errors++;
	}
	{ // memory to stream, the same block repeated
		hls::stream<word_t>  s;
		mem2stream_wrap_top(mem, s, REPS);
		for(unsigned  i = 0; i < REPS*WORDS; i++) {
			if(s.empty() || (s.read() != mem[i % WORDS])) {
				std::cerr << "mem2stream_wrap: word " << i << std::endl;
				errors++;
				break;
			}
		}
		if(!s.empty())  errors++;
	}
	{ // stream to memory
		hls::stream<word_t>  s;
		for(unsigned  i = 0; i < REPS*WORDS; i++)  s.write(mem[i]);
		stream2mem_top(s, back, REPS);
		for(unsigned  i = 0; i < REPS*WORDS; i++) {
			if(back[i] != mem[i]) {
				std::cerr << "stream2mem: word " << i << std::endl;
				errors++;
				break;
			}
		}
	}
	std::cout << "DMA_TB " << (errors? "FAIL" : "PASS") << std::endl;
	return  errors? 1 : 0;
}
