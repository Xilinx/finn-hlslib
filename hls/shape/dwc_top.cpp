/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "dwc_top.hpp"
#include "shape/dwc.hpp"

static finn::DWC<T, N1, N2>  widen;
static finn::DWC<T, N2, N2>  pass;
static finn::DWC<T, N2, N1>  narrow;

void Testbench_dwc(
	hls::stream<tensor<T, N1>> &in,
	hls::stream<tensor<T, N1>> &out
) {
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
	static hls::stream<tensor<T, N2>>  s1("s1");
	static hls::stream<tensor<T, N2>>  s2("s2");
FINN_RESET(widen)
FINN_RESET(pass)
FINN_RESET(narrow)
	widen.execute(in, s1);
	pass.execute(s1, s2);
	narrow.execute(s2, out);
}

#ifndef __SYNTHESIS__
// The streams s1 and s2 must be empty, as they are after idle invocations
void Testbench_dwc_reset() { finn::reset_csim(widen); finn::reset_csim(pass); finn::reset_csim(narrow); }
#endif
