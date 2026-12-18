/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "topk_top.hpp"

static finn::TopK<N, K, TI, PE, TO>  top_k;

void Testbench_topk(
	hls::stream<src_t> &src,
	hls::stream<dst_t> &dst
) {
#pragma HLS interface ap_ctrl_none port=return
FINN_RESET(top_k)
	top_k.execute(src, dst);
}

#ifndef __SYNTHESIS__
void Testbench_topk_reset() { finn::reset_csim(top_k); }
#endif
