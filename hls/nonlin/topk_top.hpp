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

// Testbench Configuration Selection, set by topk.hbc
//	TOPK_CFG	0: signed values, no ties (default)
//			1, 2: unsigned values at the type's minimum, N > K, PE = TOPK_CFG
//			3: unsigned values at the type's minimum, N = K
#ifndef TOPK_CFG
# define TOPK_CFG 0
#endif

#if TOPK_CFG == 0
constexpr unsigned  N  = 10;
constexpr unsigned  K  = 3;
constexpr unsigned  PE = 5;

using TI = ap_int<16>;
using TO = ap_uint<4>;
#elif TOPK_CFG == 1 || TOPK_CFG == 2
constexpr unsigned  N  = 4;
constexpr unsigned  K  = 2;
constexpr unsigned  PE = TOPK_CFG;

using TI = ap_uint<8>;
using TO = ap_uint<2>;
#elif TOPK_CFG == 3
constexpr unsigned  N  = 2;
constexpr unsigned  K  = 2;
constexpr unsigned  PE = 1;

using TI = ap_uint<8>;
using TO = ap_uint<1>;
#else
# error "Unknown TOPK_CFG."
#endif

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
