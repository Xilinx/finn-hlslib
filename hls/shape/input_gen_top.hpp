/****************************************************************************
 * Copyright (C) 2026, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Unit test top for finn::InputGen driven by a pooling loop nest.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * The geometry deliberately skips input: every other row (stride 2 over a
 * single-row kernel) and every third column (stride 3 over a two-column
 * kernel). It further has OH*SH > H, i.e. the last stride period extends
 * past the input although no read does.
 ****************************************************************************/
#ifndef INPUT_GEN_TOP_HPP
#define INPUT_GEN_TOP_HPP

#include <hls_stream.h>
#include <ap_int.h>
#include "utils.hpp"

namespace top {
	constexpr unsigned  H  = 9;
	constexpr unsigned  W  = 9;
	constexpr unsigned  CF = 2;
	constexpr unsigned  KH = 1;
	constexpr unsigned  KW = 2;
	constexpr unsigned  SH = 2;
	constexpr unsigned  SW = 3;
}

using  val_t = ap_uint<16>;

void input_gen_top(
	hls::stream<val_t> &src,
	hls::stream<flit_t<val_t>> &dst
);

/**
 * Output scatter of a transposed convolution as composed by FINN: the
 * 2x8x8 outputs of the phases in dot-product order reordered to rows of the
 * 16x8 output, without a marker (M = -1). Its buffer maps to block RAM and
 * the top is a dataflow region with AXI-Stream ports, as FINN's DotProd_hls,
 * in which a buffer read straight into the output register used to limit the
 * kernel to II = 2.
 */
namespace scatter {
	constexpr unsigned  IN  = 128;
	constexpr unsigned  N0 = 2, C0 = 8;
	constexpr unsigned  N1 = 8, C1 = 16;
	constexpr unsigned  N2 = 8, C2 = 1;
}
void input_gen_scatter_top(
	hls::stream<val_t> &src,
	hls::stream<val_t> &dst
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel objects of the tops (finn::reset_csim)
void input_gen_top_reset();
void input_gen_scatter_top_reset();
#endif

#endif
