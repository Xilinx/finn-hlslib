/******************************************************************************
 *  Copyright (c) 2024-2025, Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 * @author	Michal Danilowicz <danilowi@agh.edu.pl>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *******************************************************************************/

#include <ap_int.h>
#include <hls_stream.h>

#include "tensor.hpp"

constexpr unsigned  REPS = 73;
constexpr unsigned  SIMD = 3;

constexpr unsigned  NUM_OUTPUTS = 3;
constexpr unsigned  NUM_FOLDS0 =  2;
constexpr unsigned  NUM_FOLDS1 =  5;
constexpr unsigned  NUM_FOLDS2 = 11;
constexpr unsigned  FOLDS_PER_OUTPUT[NUM_OUTPUTS] = {
	NUM_FOLDS0, NUM_FOLDS1, NUM_FOLDS2
};

using  T = tensor<ap_uint<5>, SIMD>;

void split_top(
	hls::stream<T>  &src,
	hls::stream<T> (&dst)[NUM_OUTPUTS]
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void split_top_reset();
#endif
