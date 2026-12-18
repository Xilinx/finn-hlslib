/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Unit test tops of TLAST insertion and removal, see last_marker_top.hpp.
 *		The AXI-Stream sideband types may only be used on top-level ports, so
 *		insertion and removal are tops of their own.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include "last_marker_top.hpp"

static finn::TLastMarkerOut<ITERS, axi_t>  marker;
static finn::TLastMarkerIn<axi_t>  strip;

void last_marker_out_top(hls::stream<data_t> &src, hls::stream<axi_t> &dst) {
#pragma HLS interface axis port=src
#pragma HLS interface axis port=dst
#pragma HLS interface ap_ctrl_none port=return
FINN_RESET(marker)
	marker.execute(src, dst);
}

void last_marker_in_top(hls::stream<axi_t> &src, hls::stream<data_t> &dst) {
#pragma HLS interface axis port=src
#pragma HLS interface axis port=dst
#pragma HLS interface ap_ctrl_none port=return
	strip.execute(src, dst);
}

#ifndef __SYNTHESIS__
void last_marker_out_top_reset() { finn::reset_csim(marker); }
#endif
