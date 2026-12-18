/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "thresholding_top.hpp"
#include "thresholding_init.h"	// the kernel object thresh

void thresholding_top(
	hls::stream<tensor<TI, PE>> &src,
#if THRESHOLDING_SEL
	hls::stream<finn::thresholding_set_t<SETS>> &sel,
#endif
	hls::stream<tensor<TO, PE>> &dst
#if THRESHOLDING_CFG
	, hls::stream<cfg_t> &cfg,
	hls::stream<TT> &rsp
#endif
) {
#pragma HLS interface axis port=src register_mode=off
#pragma HLS interface axis port=dst
#if THRESHOLDING_SEL
# pragma HLS interface axis port=sel register_mode=off
#endif
#if THRESHOLDING_CFG
# pragma HLS interface axis port=cfg register_mode=off
# pragma HLS aggregate variable=cfg compact=bit
# pragma HLS interface axis port=rsp
#endif
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
FINN_RESET(thresh)
	thresh.execute(
		src,
#if THRESHOLDING_SEL
		sel,
#endif
		dst
#if THRESHOLDING_CFG
		, cfg, rsp
#endif
	);
}

#ifndef __SYNTHESIS__
void thresholding_top_reset() { finn::reset_csim(thresh); }
#endif
