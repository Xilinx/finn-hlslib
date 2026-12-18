/******************************************************************************
 *  Copyright (c) 2024, Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 ******************************************************************************/

/*******************************************************************************
 *
 *  Authors: Michal Danilowicz <danilowi@agh.edu.pl>
 *
 *  \file concat_top.cpp
 *
 *  HLS Top function with channel concatenation operation for unit testing
 *
 *******************************************************************************/

#include "concat_top.hpp"
#include "shape/concat.hpp"

static finn::Concat<NUM_FOLDS0, NUM_FOLDS1, NUM_FOLDS2, NUM_FOLDS3>  concat;


void Testbench_concat(hls::stream<IN_TYPE0> &in0_V,
                      hls::stream<IN_TYPE1> &in1_V,
                      hls::stream<IN_TYPE2> &in2_V,
                      hls::stream<IN_TYPE3> &in3_V,
                      hls::stream<OUT_TYPE> &out_V)
{
#pragma HLS INTERFACE axis port=in0_V
#pragma HLS INTERFACE axis port=in1_V
#pragma HLS INTERFACE axis port=in2_V
#pragma HLS INTERFACE axis port=in3_V
#pragma HLS INTERFACE axis port=out_V
#pragma HLS INTERFACE ap_ctrl_none port=return

#pragma HLS aggregate variable=in0_V compact=bit
#pragma HLS aggregate variable=in1_V compact=bit
#pragma HLS aggregate variable=in2_V compact=bit
#pragma HLS aggregate variable=in3_V compact=bit
#pragma HLS aggregate variable=out_V compact=bit

FINN_RESET(concat)
	concat.execute(out_V, in0_V, in1_V, in2_V, in3_V);
}

#ifndef __SYNTHESIS__
void Testbench_concat_reset() { finn::reset_csim(concat); }
#endif
