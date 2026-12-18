/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Self-checking testbench of TLAST insertion and removal.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include <iostream>
#include <vector>
#include "last_marker_top.hpp"

int main() {
	hls::stream<data_t>  src("src");
	hls::stream<axi_t>  mid("mid");
	hls::stream<axi_t>  mid2("mid2");
	hls::stream<data_t>  dst("dst");
	constexpr unsigned  N = ITERS*FRAMES;
	for(unsigned  i = 0; i < N; i++)  src.write(data_t(3*i + 1));
	for(unsigned  i = 0; i < 2*N; i++)  last_marker_out_top(src, mid);
	// keep a copy of the marked beats for the check of TLAST
	std::vector<axi_t>  marked;
	while(!mid.empty()) {
		axi_t const  x = mid.read();
		marked.push_back(x);
		mid2.write(x);
	}
	for(unsigned  i = 0; i < 2*N; i++)  last_marker_in_top(mid2, dst);

	unsigned  errors = 0;
	if(marked.size() != N) {
		std::cerr << marked.size() << " marked beats instead of " << N << std::endl;
		return  1;
	}
	for(unsigned  i = 0; i < N; i++) {
		if(dst.empty()) {
			std::cerr << "missing output " << i << std::endl;
			return  1;
		}
		axi_t const  m = marked[i];
		data_t const  d = dst.read();
		bool const  last = i%ITERS == ITERS-1;
		if((m.data != data_t(3*i + 1)) || (bool(m.last) != last) || (d != data_t(3*i + 1))) {
			std::cerr << "beat " << i << ": data " << m.data << ", last " << m.last << ", stripped " << d << std::endl;
			errors++;
		}
	}
	if(!dst.empty()) {
		std::cerr << "extra output" << std::endl;
		errors++;
	}

#if FINN_CSIM_RESET
	// Mid-stream resets of TLastMarkerOut: part of a frame (after 1, about
	// half and all but one beat), reset, then a full frame marked last at
	// its end only
	for(unsigned const  cut : { 1u, ITERS/2 + 1, ITERS - 1 }) {
		for(unsigned  i = 0; i < cut; i++)  src.write(data_t(i));
		for(unsigned  i = 0; i < 2*cut; i++)  last_marker_out_top(src, mid);
		while(!mid.empty())  mid.read();
		last_marker_out_top_reset();

		for(unsigned  i = 0; i < ITERS; i++)  src.write(data_t(5*i + 2));
		for(unsigned  i = 0; i < 2*ITERS; i++)  last_marker_out_top(src, mid);
		for(unsigned  i = 0; i < ITERS; i++) {
			if(mid.empty()) {
				std::cerr << "after a reset " << cut << " beats into a frame: missing beat " << i << std::endl;
				errors++;
				break;
			}
			axi_t const  m = mid.read();
			if((m.data != data_t(5*i + 2)) || (bool(m.last) != (i == ITERS-1))) {
				std::cerr << "after a reset " << cut << " beats into a frame: beat " << i
					<< ": data " << m.data << ", last " << m.last << std::endl;
				errors++;
			}
		}
		if(!mid.empty()) {
			std::cerr << "after a reset " << cut << " beats into a frame: extra output" << std::endl;
			errors++;
			while(!mid.empty())  mid.read();
		}
	}
#endif
	std::cout << "LAST_MARKER_TB " << (errors? "FAIL" : "PASS") << std::endl;
	return  errors? 1 : 0;
}
