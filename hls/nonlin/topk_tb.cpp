/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include <iostream>
#include <numeric>
#include <algorithm>
#include <hls_stream.h>
#include <ap_int.h>

#include "topk_top.hpp"


constexpr unsigned  BATCH = 2;

int main() {
#if TOPK_CFG == 0
	tensor<TI, N> const  idat = tensor<TI, N>{
		-12043, 30370, -23559, -30747, -11173,
		 30686, 19723,  -8171, -16169,    809
	};
#elif TOPK_CFG == 1 || TOPK_CFG == 2
	// One value above the minimum of TI, the others at it: the top K
	// include inputs at the minimum
	tensor<TI, N> const  idat = tensor<TI, N>{ 5, 0, 0, 0 };
#elif TOPK_CFG == 3
	tensor<TI, N> const  idat = tensor<TI, N>{ 5, 0 };
#endif
	// Reference: indices sorted by descending input value, equal values by
	// ascending index
	tensor<TO, N>  oref;
	std::iota(oref.begin(), oref.end(), TO(0));
	std::sort(oref.begin(), oref.end(), [&idat](TO a, TO b) {
		return  (idat[a] > idat[b]) || ((idat[a] == idat[b]) && (a < b));
	});
	std::cout
		<< "Configuration " << TOPK_CFG << ": N=" << N << ", K=" << K << ", PE=" << PE
		<< ", input " << TI::width << " bits " << (std::numeric_limits<TI>::is_signed? "signed" : "unsigned")
		<< ", label " << TO::width << " bits." << std::endl;

	hls::stream<src_t>  src("src");
	hls::stream<dst_t>  dst("dst");

	// Slice input tensor into PE-wide words
	for(unsigned  batch = 0; batch < BATCH; batch++) {
		for(unsigned  f = 0; f < N; f += PE) {
			src.write(idat.slice<PE>(f));
		}
	}

	// Run DUT and verify inline
	constexpr unsigned  EXPECTED_OUTPUTS = BATCH * K;
	unsigned  outputs_received = 0;
	unsigned  timeout = 0;
	unsigned  err_cnt = 0;
	while(timeout < 200) {
		Testbench_topk(src, dst);

		if(dst.empty()) {
			timeout++;
			continue;
		}

		timeout = 0;
		TO const  actual = dst.read()[0];
		TO const  expected = oref[outputs_received % K];
		if(actual != expected) {
			std::cout << "ERROR: batch " << outputs_received / K << " top " << outputs_received % K + 1
				<< " expected " << expected << " got " << actual << std::endl;
			err_cnt++;
		}

		outputs_received++;
		if(outputs_received == EXPECTED_OUTPUTS)  break;
	}

	std::cout
		<< "Received " << outputs_received << " of " << EXPECTED_OUTPUTS << " outputs, "
		<< err_cnt << " errors."
		<< std::endl;

	if(outputs_received != EXPECTED_OUTPUTS) {
		std::cerr << "ERROR: Timed out waiting for outputs." << std::endl;
		return  1;
	}

#if FINN_CSIM_RESET
	// Mid-stream resets: in the capture (after the first input word) and in
	// the emission (after the first output), then a full vector
	for(unsigned const  cut : { 1u, N/PE }) {
		for(unsigned  f = 0; f < cut*PE; f += PE)  src.write(idat.slice<PE>(f));
		for(unsigned  timeout = 0; timeout < 200; timeout++) {
			Testbench_topk(src, dst);
			if(!dst.empty())  break;
		}
		while(!dst.empty())  dst.read();
		Testbench_topk_reset();

		for(unsigned  f = 0; f < N; f += PE)  src.write(idat.slice<PE>(f));
		unsigned  k = 0;
		for(unsigned  timeout = 0; timeout < 200; ) {
			Testbench_topk(src, dst);
			if(dst.empty()) {
				timeout++;
				continue;
			}
			timeout = 0;
			TO const  actual = dst.read()[0];
			if((k >= K) || (actual != TO(oref[k]))) {
				std::cout << "ERROR: after a reset " << (cut*PE < N? "in the capture" : "in the emission")
					<< ", output " << k << " is " << actual << std::endl;
				err_cnt++;
			}
			k++;
		}
		if(k != K) {
			std::cout << "ERROR: " << k << " outputs after a reset instead of " << K << '.' << std::endl;
			err_cnt++;
		}
	}
	std::cout << "Mid-stream resets: " << err_cnt << " errors." << std::endl;
#endif
	return  err_cnt? 1 : 0;
}
