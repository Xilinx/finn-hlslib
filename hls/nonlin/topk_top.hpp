/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef TOPK_TOP_H
#define TOPK_TOP_H

#include <hls_stream.h>
#include "ap_int.h"
#include "tensor.hpp"
#include "nonlin/topk.hpp"

constexpr unsigned  N  = 10;
constexpr unsigned  K  = 3;
constexpr unsigned  PE = 5;

using TI = ap_int<16>;
using TO = ap_uint<4>;

using src_t = tensor<TI, PE>;
using dst_t = tensor<TO,  1>;

void Testbench_topk(
	hls::stream<src_t> &src,
	hls::stream<dst_t> &dst
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void Testbench_topk_reset();
#endif

#endif
