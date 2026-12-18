/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Upsampling top as FINN's UpsampleNearestNeighbour_hls generates
 *		it: a free-running UpsampleNN over (H, W, CF).
 ****************************************************************************/
#include "upsample_top.hpp"
#include "shape/upsample.hpp"

static_assert(width_v<elem_t> == EW, "Unexpected width of the element bit image.");
static_assert(TV::width == SIMD*EW, "Unexpected width of the packed beat.");

static finn::UpsampleNN<TV, HI, HO, WI, WO, CF, CF>  upsampling;

void upsample_top(
	hls::stream<TV> &in0_V,
	hls::stream<TV> &out0_V
) {
#pragma HLS interface axis port=in0_V
#pragma HLS interface axis port=out0_V
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
FINN_RESET(upsampling)
	upsampling.execute(in0_V, out0_V);
}

#ifndef __SYNTHESIS__
void upsample_top_reset() { finn::reset_csim(upsampling); }
#endif
