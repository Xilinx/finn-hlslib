/****************************************************************************
 * Copyright (C) 2025, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "layernorm_top.hpp"
#include "nonlin/layernorm.hpp"

static finn::LayerNorm<N, TI, TO, SIMD>  ln;


void layernorm_top(
	hls::stream<tensor<TI, SIMD>> &src,
	hls::stream<tensor<TO, SIMD>> &dst
) {
#pragma HLS interface AXIS port=src
#pragma HLS interface AXIS port=dst
#pragma HLS interface ap_ctrl_none port=return

#pragma HLS dataflow disable_start_propagation
FINN_RESET(ln)
	ln.execute(src, dst);
}

#ifndef __SYNTHESIS__
void layernorm_top_reset() { finn::reset_csim(ln); }
#endif
