/****************************************************************************
 * Copyright (C) 2025, Advanced Micro Devices, Inc.
 * All rights reserved.
 *
 * SPDX-License-Identifier: BSD-3-Clause
 *
 * @author	Shane T. Fleming <shane.fleming@amd.com>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "layernorm_top.hpp"
#include "layernorm.hpp"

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
