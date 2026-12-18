/******************************************************************************
 * Copyright (c) 2019, Xilinx, Inc.
 * Copyright (c) 2025, AMD, Inc.
 *  SPDX-License-Identifier: MIT
 ****************************************************************************
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ******************************************************************************/
#ifndef POOL_TOP_HPP
#define POOL_TOP_HPP

#include <hls_stream.h>
#include <ap_int.h>

#include "tensor.hpp"

constexpr unsigned  H = 13; // Input height
constexpr unsigned  W = 13; // Input width
constexpr unsigned  C = 16; // Channels
constexpr unsigned  K = 3;  // Dimension of square kernel
constexpr unsigned  S = 2;  // Stride

constexpr unsigned  PE = 4; // Parallelism

static_assert((H-K)%S == 0, "Input height requires padding.");
static_assert((W-K)%S == 0, "Input width requires padding.");
static_assert(C%PE == 0, "PE must divide channel count.");

using  val_t = ap_uint<8>;
using  pix_t = tensor<val_t, C>;
using  vec_t = tensor<val_t, PE>;

constexpr unsigned  HO = 1 + (H-K)/S;
constexpr unsigned  WO = 1 + (W-K)/S;
constexpr unsigned  CF = C/PE;

void pool_top(
	hls::stream<vec_t> &src,
	hls::stream<vec_t> &dst
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void pool_top_reset();
#endif

#endif
