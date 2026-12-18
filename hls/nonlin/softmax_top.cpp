/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "softmax_top.hpp"

static finn::SoftMax<ap_int<8>, float, N_CLASSES, SIMD_SM>  sm;

void Testbench_softmax(
	hls::stream<sm_in_t>  &in,
	hls::stream<sm_out_t> &out
) {
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
FINN_RESET(sm)
	sm.execute(in, out);
}

#ifndef __SYNTHESIS__
void Testbench_softmax_reset() { finn::reset_csim(sm); }
#endif
