/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef REQUANT_TOP_HPP
#define REQUANT_TOP_HPP

#include <hls_stream.h>
#include <ap_int.h>

#include "tensor.hpp"

constexpr unsigned  NumChannels = 8;
constexpr unsigned  PE          = 2;
constexpr unsigned  NF          = NumChannels / PE;
constexpr int       MIN_VAL     = -128;
constexpr int       MAX_VAL     =  127;

using TI = ap_int<16>;
using TO = ap_int<8>;

constexpr unsigned  NUM_WORDS  = NF * 3;  // 3 full channel sweeps

void Testbench_requant(
	hls::stream<tensor<TI, PE>> &in,
	hls::stream<tensor<TO, PE>> &out
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void Testbench_requant_reset();
#endif

#endif
