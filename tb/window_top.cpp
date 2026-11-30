/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: BSD-3-Clause
 ****************************************************************************
 * @brief	Synthesis top of the window() unit test.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include "window_top.hpp"

void window_top(
	hls::stream<top_cfg::in_t> &src,
	hls::stream<top_cfg::out_t> &dst
) {
#pragma HLS interface axis port=src
#pragma HLS interface axis port=dst
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
	top_cfg::run(src, dst);
}
