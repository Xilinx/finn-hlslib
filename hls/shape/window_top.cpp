/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Synthesis top of the window() unit test.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include "window_top.hpp"

void window_top(
	hls::stream<top_cfg::in_t> &src,
	hls::stream<top_cfg::out_t> &dst
) {
// The output register of the kernel is the output stage.
#pragma HLS interface axis port=src register_mode=off
#pragma HLS interface axis port=dst register_mode=off
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
	top_cfg::run<TOP_SELECT, TOP_RAM_STYLE>(src, dst);
}

#ifndef __SYNTHESIS__
void window_top_reset() { top_cfg::reset<TOP_SELECT, TOP_RAM_STYLE>(); }
#endif
