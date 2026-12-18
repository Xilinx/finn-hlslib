/****************************************************************************
 * Copyright (C) 2025, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef LAYERNORM_TOP_HPP
#define LAYERNORM_TOP_HPP

#include <hls_stream.h>
#include <ap_int.h>

#include "tensor.hpp"

// Testbench Configuration Selection, set by layernorm.hbc
//	LAYERNORM_CFG	0: integer inputs of a large variance (default)
//			1: float inputs, rows of a variance near the default epsilon
//			2: integer inputs, rows of a small variance
#ifndef LAYERNORM_CFG
# define LAYERNORM_CFG 0
#endif

#if LAYERNORM_CFG == 0
constexpr unsigned  N    = 384;
constexpr unsigned  SIMD =   4;
using  TI = ap_int<5>;
using  TO = float;
#elif LAYERNORM_CFG == 1
constexpr unsigned  N    = 32;
constexpr unsigned  SIMD =  4;
using  TI = float;
using  TO = float;
#elif LAYERNORM_CFG == 2
constexpr unsigned  N    = 32;
constexpr unsigned  SIMD =  4;
using  TI = ap_int<5>;
using  TO = float;
#else
# error "Unknown LAYERNORM_CFG."
#endif

void layernorm_top(
	hls::stream<tensor<TI, SIMD>> &src,
	hls::stream<tensor<TO, SIMD>> &dst
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void layernorm_top_reset();
#endif

#endif
