/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Synthesis tops of the dotp() unit test.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include "dotp_top.hpp"

using  top_rom = weight_rom<top_cfg>;

void dotp_top(
	hls::stream<top_cfg::wgt_t> &wgt,
	hls::stream<flit_t<top_cfg::act_t>> &src,
	hls::stream<top_cfg::out_t> &dst
) {
#pragma HLS interface axis port=wgt register_mode=off
#pragma HLS interface axis port=src register_mode=off
#pragma HLS interface axis port=dst register_mode=off
#pragma HLS aggregate variable=src compact=bit
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
	// The memory layout of FINN's embedded weights: one ROM per PE
#pragma HLS array_reshape variable=top_rom::data complete dim=3
#pragma HLS array_partition variable=top_rom::data complete dim=2
	dotp_run<top_cfg>::dotp(wgt, src, dst);
}

void composite_top(
	hls::stream<top_cfg::wgt_t> &wgt,
	hls::stream<top_cfg::act_t> &src,
	hls::stream<top_cfg::out_t> &dst
) {
#pragma HLS interface axis port=wgt register_mode=off
#pragma HLS interface axis port=src register_mode=off
#pragma HLS interface axis port=dst register_mode=off
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
#pragma HLS array_reshape variable=top_rom::data complete dim=3
#pragma HLS array_partition variable=top_rom::data complete dim=2
	dotp_composite<top_cfg>::run(wgt, src, dst);
}

#ifndef __SYNTHESIS__
void dotp_top_reset() { dotp_run<top_cfg>::reset(); }
void composite_top_reset() { dotp_composite<top_cfg>::reset(); }
#endif
