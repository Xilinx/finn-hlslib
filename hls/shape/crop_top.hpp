/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef CROP_TOP_HPP
#define CROP_TOP_HPP

#include <hls_stream.h>
#include <ap_int.h>
#include <ap_float.h>

#include "tensor.hpp"

// Testbench Configuration Selection, set by crop.hbc
//	CROP_CFG	Cropping geometry, see below.
//	CROP_TYPE	Element type: 0 ap_int<8> (default), 1 half, 2 ap_fixed<8,4>,
//			3 ap_float<16,5>, 4 ap_uint<3>
#ifndef CROP_CFG
# error "CROP_CFG must be defined, see crop.hbc."
#endif
#ifndef CROP_TYPE
# define CROP_TYPE 0
#endif

#if CROP_CFG == 0
// 2D, cropping on every edge, SIMD > 1 and channel fold
constexpr unsigned  H = 5;	// Input height
constexpr unsigned  W = 7;	// Input width
constexpr unsigned  CF = 2;	// Channel fold
constexpr unsigned  SIMD = 4;	// Parallelism
constexpr unsigned  CROP_N = 1;
constexpr unsigned  CROP_E = 2;
constexpr unsigned  CROP_S = 1;
constexpr unsigned  CROP_W = 3;
#elif CROP_CFG == 1
// 1D sequence (FINN generates H = 1), cropping at both ends, SIMD = 1
constexpr unsigned  H = 1;
constexpr unsigned  W = 12;
constexpr unsigned  CF = 3;
constexpr unsigned  SIMD = 1;
constexpr unsigned  CROP_N = 0;
constexpr unsigned  CROP_E = 4;
constexpr unsigned  CROP_S = 0;
constexpr unsigned  CROP_W = 2;
#elif CROP_CFG == 2
// 2D, cropping only south and east
constexpr unsigned  H = 4;
constexpr unsigned  W = 6;
constexpr unsigned  CF = 1;
constexpr unsigned  SIMD = 2;
constexpr unsigned  CROP_N = 0;
constexpr unsigned  CROP_E = 1;
constexpr unsigned  CROP_S = 2;
constexpr unsigned  CROP_W = 0;
#elif CROP_CFG == 3
// 2D, cropping only north and west, all channels in one beat
constexpr unsigned  H = 6;
constexpr unsigned  W = 3;
constexpr unsigned  CF = 1;
constexpr unsigned  SIMD = 8;
constexpr unsigned  CROP_N = 3;
constexpr unsigned  CROP_E = 0;
constexpr unsigned  CROP_S = 0;
constexpr unsigned  CROP_W = 1;
#else
# error "Unknown CROP_CFG."
#endif

#if CROP_TYPE == 0
using  elem_t = ap_int<8>;
constexpr unsigned  EW = 8;	// expected width of the element bit image
#elif CROP_TYPE == 1
using  elem_t = half;
constexpr unsigned  EW = 16;
#elif CROP_TYPE == 2
using  elem_t = ap_fixed<8, 4>;
constexpr unsigned  EW = 8;
#elif CROP_TYPE == 3
using  elem_t = ap_float<16, 5>;
constexpr unsigned  EW = 16;
#elif CROP_TYPE == 4
using  elem_t = ap_uint<3>;
constexpr unsigned  EW = 3;
#else
# error "Unknown CROP_TYPE."
#endif

using  TV = tensor<elem_t, SIMD>;

constexpr unsigned  C = CF * SIMD;	// Channels
constexpr unsigned  HO = H - CROP_N - CROP_S;
constexpr unsigned  WO = W - CROP_W - CROP_E;

void crop_top(
	hls::stream<TV> &in0_V,
	hls::stream<TV> &out0_V
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void crop_top_reset();
#endif

#endif
