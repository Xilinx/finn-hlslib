/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Two runtime-writable kernel objects of identical initial contents
 *		(thresh_a, thresh_b) side by side in one top.
 ****************************************************************************/
#include "thresholding_two_top.hpp"
#include "thresholding_two_init.h"	// the kernel objects thresh_a, thresh_b

void thresholding_two_top(
	hls::stream<tensor<TI, PE>> &src0, hls::stream<tensor<TO, PE>> &dst0,
	hls::stream<cfg_t> &cfg0, hls::stream<TT> &rsp0,
	hls::stream<tensor<TI, PE>> &src1, hls::stream<tensor<TO, PE>> &dst1,
	hls::stream<cfg_t> &cfg1, hls::stream<TT> &rsp1
) {
#pragma HLS interface axis port=src0 register_mode=off
#pragma HLS interface axis port=dst0
#pragma HLS interface axis port=cfg0 register_mode=off
#pragma HLS aggregate variable=cfg0 compact=bit
#pragma HLS interface axis port=rsp0
#pragma HLS interface axis port=src1 register_mode=off
#pragma HLS interface axis port=dst1
#pragma HLS interface axis port=cfg1 register_mode=off
#pragma HLS aggregate variable=cfg1 compact=bit
#pragma HLS interface axis port=rsp1
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
FINN_RESET(thresh_a)
FINN_RESET(thresh_b)
	thresh_a.execute(src0, dst0, cfg0, rsp0);
	thresh_b.execute(src1, dst1, cfg1, rsp1);
}
