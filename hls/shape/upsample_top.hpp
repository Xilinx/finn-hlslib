/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef UPSAMPLE_TOP_HPP
#define UPSAMPLE_TOP_HPP

#include <hls_stream.h>
#include <ap_int.h>
#include <ap_float.h>

#include "tensor.hpp"

// Testbench Configuration Selection, set by upsample.hbc
//	UPSAMPLE_CFG	Upsampling geometry, see below.
//	UPSAMPLE_TYPE	Element type: 0 ap_int<8> (default), 1 half, 2 ap_fixed<8,4>,
//			3 ap_float<16,5>
#ifndef UPSAMPLE_CFG
# error "UPSAMPLE_CFG must be defined, see upsample.hbc."
#endif
#ifndef UPSAMPLE_TYPE
# define UPSAMPLE_TYPE 0
#endif

#if UPSAMPLE_CFG == 0
// 2D, even factor 2, SIMD > 1 and channel fold
constexpr unsigned  HI = 3;	// Input height
constexpr unsigned  WI = 3;	// Input width
constexpr unsigned  HO = 6;	// Output height
constexpr unsigned  WO = 6;	// Output width
constexpr unsigned  CF = 2;	// Channel fold
constexpr unsigned  SIMD = 2;	// Parallelism
#elif UPSAMPLE_CFG == 1
// 2D, odd factor 3 on a non-square map
constexpr unsigned  HI = 3;
constexpr unsigned  WI = 5;
constexpr unsigned  HO = 9;
constexpr unsigned  WO = 15;
constexpr unsigned  CF = 1;
constexpr unsigned  SIMD = 4;
#elif UPSAMPLE_CFG == 2
// 1D sequence (H = 1 unchanged), odd factor 3, SIMD = 1
constexpr unsigned  HI = 1;
constexpr unsigned  WI = 5;
constexpr unsigned  HO = 1;
constexpr unsigned  WO = 15;
constexpr unsigned  CF = 4;
constexpr unsigned  SIMD = 1;
#elif UPSAMPLE_CFG == 3
// 2D with a single column: broadcast of the width 1:2, factor 2 in height
constexpr unsigned  HI = 3;
constexpr unsigned  WI = 1;
constexpr unsigned  HO = 6;
constexpr unsigned  WO = 2;
constexpr unsigned  CF = 2;
constexpr unsigned  SIMD = 2;
#elif UPSAMPLE_CFG == 4
// 2D, non-integer factors 2:7 and 3:7 (Bresenham stepping)
constexpr unsigned  HI = 2;
constexpr unsigned  WI = 3;
constexpr unsigned  HO = 7;
constexpr unsigned  WO = 7;
constexpr unsigned  CF = 1;
constexpr unsigned  SIMD = 2;
#elif UPSAMPLE_CFG == 5
// 2D identity: all dimensions copied, one word to buffer (four allocated)
constexpr unsigned  HI = 2;
constexpr unsigned  WI = 3;
constexpr unsigned  HO = 2;
constexpr unsigned  WO = 3;
constexpr unsigned  CF = 1;
constexpr unsigned  SIMD = 1;
#elif UPSAMPLE_CFG == 6
// 1D sequence of two pixels, factor 2: two words to buffer (four allocated)
constexpr unsigned  HI = 1;
constexpr unsigned  WI = 2;
constexpr unsigned  HO = 1;
constexpr unsigned  WO = 4;
constexpr unsigned  CF = 1;
constexpr unsigned  SIMD = 1;
#elif UPSAMPLE_CFG == 7
// 2D, a single pixel of all channels broadcast 1:2 in both dimensions: one
// word to buffer (four allocated)
constexpr unsigned  HI = 1;
constexpr unsigned  WI = 1;
constexpr unsigned  HO = 2;
constexpr unsigned  WO = 2;
constexpr unsigned  CF = 1;
constexpr unsigned  SIMD = 4;
#else
# error "Unknown UPSAMPLE_CFG."
#endif

#if UPSAMPLE_TYPE == 0
using  elem_t = ap_int<8>;
constexpr unsigned  EW = 8;	// expected width of the element bit image
#elif UPSAMPLE_TYPE == 1
using  elem_t = half;
constexpr unsigned  EW = 16;
#elif UPSAMPLE_TYPE == 2
using  elem_t = ap_fixed<8, 4>;
constexpr unsigned  EW = 8;
#elif UPSAMPLE_TYPE == 3
using  elem_t = ap_float<16, 5>;
constexpr unsigned  EW = 16;
#else
# error "Unknown UPSAMPLE_TYPE."
#endif

using  TV = tensor<elem_t, SIMD>;

constexpr unsigned  C = CF * SIMD;	// Channels

void upsample_top(
	hls::stream<TV> &in0_V,
	hls::stream<TV> &out0_V
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void upsample_top_reset();
#endif

#endif
