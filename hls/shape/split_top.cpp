/******************************************************************************
 *  Copyright (c) 2024-2025, Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 * @author	Michal Danilowicz <danilowi@agh.edu.pl>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @brief	HLS Top function with channel split operation for unit testing
 *******************************************************************************/

#include "split_top.hpp"
#include "shape/split.hpp"

static finn::Split<NUM_FOLDS0, NUM_FOLDS1, NUM_FOLDS2>  split;


void split_top(
	hls::stream<T>  &src,
	hls::stream<T> (&dst)[NUM_OUTPUTS]
) {
#pragma HLS INTERFACE axis port=src
#pragma HLS INTERFACE axis port=dst
#pragma HLS INTERFACE ap_ctrl_none port=return

#pragma HLS dataflow disable_start_propagation
FINN_RESET(split)
	split.execute(src, dst);
}

#ifndef __SYNTHESIS__
void split_top_reset() { finn::reset_csim(split); }
#endif
