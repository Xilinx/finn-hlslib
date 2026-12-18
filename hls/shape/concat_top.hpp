/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Michal Danilowicz <danilowi@agh.edu.pl>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef CONCAT_TOP_HPP
#define CONCAT_TOP_HPP

#include <hls_stream.h>
#include <ap_int.h>

#include "tensor.hpp"

constexpr unsigned NUM_INPUTS = 4;
constexpr unsigned NUM_FOLDS0 = 1;
constexpr unsigned NUM_FOLDS1 = 1;
constexpr unsigned NUM_FOLDS2 = 3;
constexpr unsigned NUM_FOLDS3 = 2;
constexpr unsigned TOTAL_FOLDS = 7;
constexpr unsigned REP_COUNT = 3;
constexpr unsigned SIMD = 2;

using EL_TYPE0 = ap_uint<3>;
using EL_TYPE1 = ap_uint<3>;
using EL_TYPE2 = ap_uint<3>;
using EL_TYPE3 = ap_uint<3>;
using EL_TYPE_OUT = ap_uint<3>;

using IN_TYPE0 = tensor<EL_TYPE0, SIMD>;
using IN_TYPE1 = tensor<EL_TYPE1, SIMD>;
using IN_TYPE2 = tensor<EL_TYPE2, SIMD>;
using IN_TYPE3 = tensor<EL_TYPE3, SIMD>;
using OUT_TYPE = tensor<EL_TYPE_OUT, SIMD>;

void Testbench_concat(
	hls::stream<IN_TYPE0> &in0_V,
	hls::stream<IN_TYPE1> &in1_V,
	hls::stream<IN_TYPE2> &in2_V,
	hls::stream<IN_TYPE3> &in3_V,
	hls::stream<OUT_TYPE> &out_V
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void Testbench_concat_reset();
#endif

#endif
