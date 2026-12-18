/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Crop top as FINN's Crop_hls generates it: Move, Crop, Move in a
 *		free-running dataflow region.
 ****************************************************************************/
#include "crop_top.hpp"
#include "shape/crop.hpp"

static_assert(width_v<elem_t> == EW, "Unexpected width of the element bit image.");
static_assert(TV::width == SIMD*EW, "Unexpected width of the packed beat.");

static finn::Move  move_in;
static finn::Crop<TV, H, W, CF, CROP_N, CROP_E, CROP_S, CROP_W>  cropping;
static finn::Move  move_out;

void crop_top(
	hls::stream<TV> &in0_V,
	hls::stream<TV> &out0_V
) {
#pragma HLS interface AXIS port=in0_V
#pragma HLS interface AXIS port=out0_V
#pragma HLS aggregate variable=in0_V compact=bit
#pragma HLS aggregate variable=out0_V compact=bit

#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation

	hls::stream<TV>  src0;
	hls::stream<TV>  dst0;
#pragma HLS stream variable=src0 depth=2
#pragma HLS stream variable=dst0 depth=2
	move_in.execute(in0_V, src0);
FINN_RESET(cropping)
	cropping.execute(src0, dst0);
	move_out.execute(dst0, out0_V);
}

#ifndef __SYNTHESIS__
void crop_top_reset() { finn::reset_csim(cropping); }
#endif
