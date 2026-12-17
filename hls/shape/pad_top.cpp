/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "pad_top.hpp"
#include "shape/pad.hpp"

static finn::Pad<vec_t, H, W, CF, PAD_N, PAD_E, PAD_S, PAD_W, SY, SX, EAGER>  padding;

void pad_top(
	hls::stream<vec_t> &src,
	hls::stream<vec_t> &dst
) {
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
FINN_RESET(padding)
	padding.execute(src, dst);
}
