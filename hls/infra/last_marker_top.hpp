/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Unit test top of TLAST insertion and removal (last_marker.hpp).
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#ifndef LAST_MARKER_TOP_HPP
#define LAST_MARKER_TOP_HPP

#include <ap_axi_sdata.h>
#include <hls_stream.h>
#include "infra/last_marker.hpp"

constexpr unsigned  ITERS = 7;	// beats per frame
constexpr unsigned  FRAMES = 3;
using  data_t = ap_uint<32>;
using  axi_t = ap_axiu<32, 0, 0, 0>;

/** Marks every ITERS-th beat last (finn::TLastMarkerOut). */
void last_marker_out_top(hls::stream<data_t> &src, hls::stream<axi_t> &dst);

/** Strips the sideband (finn::TLastMarkerIn). */
void last_marker_in_top(hls::stream<axi_t> &src, hls::stream<data_t> &dst);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void last_marker_out_top_reset();
#endif

#endif
