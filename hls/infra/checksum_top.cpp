/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include "checksum_top.hpp"
#include "infra/checksum.hpp"

static finn::Checksum<WORDS_PER_FRAME, ITEMS_PER_WORD, T>  chk_narrow;
static finn::Checksum<WIDE_WORDS_PER_FRAME, WIDE_ITEMS_PER_WORD, TW>  chk_wide;

void Testbench_Checksum(
	hls::stream<T> &src,
	hls::stream<T> &dst,
	ap_uint<32>    &chk,
	ap_uint<1>     drain
) {
#pragma HLS interface ap_ctrl_none port=return
FINN_RESET(chk_narrow)
	chk_narrow.execute(src, dst, chk, drain);
}

void Testbench_Checksum_Wide(
	hls::stream<TW> &src,
	hls::stream<TW> &dst,
	ap_uint<32>     &chk,
	ap_uint<1>      drain
) {
#pragma HLS interface ap_ctrl_none port=return
FINN_RESET(chk_wide)
	chk_wide.execute(src, dst, chk, drain);
}

#ifndef __SYNTHESIS__
void Testbench_Checksum_reset() { finn::reset_csim(chk_narrow); }
void Testbench_Checksum_Wide_reset() { finn::reset_csim(chk_wide); }
#endif
