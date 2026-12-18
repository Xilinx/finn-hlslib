/******************************************************************************
 * Copyright (c) 2019, Xilinx, Inc.
 * Copyright (c) 2025, AMD, Inc.
 *  SPDX-License-Identifier: MIT
 ****************************************************************************
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *****************************************************************************/

#include "pool_top.hpp"
#include "utils.hpp"
#include "shape/input_gen.hpp"
#include "nonlin/pool.hpp"

// loop nest: ho, wo, cf, kh, kw
static finn::InputGen<vec_t, 2, H*W*CF, HO, S*W*CF, WO, S*CF, CF, 1, K, W*CF, K, CF>  windows;
static finn::Pool<finn::MaxPool<vec_t>>  pooling;

// Sliding-window max pooling as composed by FINN's Pool_hls:
// finn::InputGen streams each window (flit_t marks its last element) into
// finn::Pool.
void pool_top(
	hls::stream<vec_t> &src,
	hls::stream<vec_t> &dst
) {
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
	static hls::stream<flit_t<vec_t>>  feed("feed");
#pragma HLS stream depth=2 variable=feed
FINN_RESET(windows)
FINN_RESET(pooling)
	windows.execute(src, feed);
	pooling.execute(feed, dst);
}

#ifndef __SYNTHESIS__
// The stream feed must be empty, as it is after idle invocations
void pool_top_reset() { finn::reset_csim(windows); finn::reset_csim(pooling); }
#endif
