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

constexpr unsigned  N    = 384;
constexpr unsigned  SIMD =   4;
using  TI = ap_int<5>;
using  TO = float;

void layernorm_top(
	hls::stream<tensor<TI, SIMD>> &src,
	hls::stream<tensor<TO, SIMD>> &dst
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void layernorm_top_reset();
#endif

#endif
