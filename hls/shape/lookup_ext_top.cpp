/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Lookup top as FINN's Lookup_hls generates it for mem_mode
 *		external: a free-running LookupExt over a table in memory.
 ****************************************************************************/
#include "lookup_ext_top.hpp"
#include "shape/lookup.hpp"

static_assert(width_v<T_DST> == MemBits, "Unexpected width of the memory word.");
static_assert(EmbeddingSize*MemBits == EmbeddingDim*8, "Embeddings must fill whole memory words.");

static finn::LookupExt<EmbeddingSize, clog2(EmbeddingSize), T_SRC, T_DST>  lookup_ext;

void lookup_ext_top(
	hls::stream<T_SRC> &in0_V,
	hls::stream<T_DST> &out0_V,
	T_DST const *const  mem,
	unsigned const  size,
	unsigned &oob_count,
	bool &oob_irq
) {
#pragma HLS interface axis port=in0_V
#pragma HLS interface axis port=out0_V
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
#pragma HLS interface m_axi offset=slave port=mem
#pragma HLS interface s_axilite port=mem bundle=control
#pragma HLS interface s_axilite port=size bundle=control
#pragma HLS interface s_axilite port=oob_count bundle=control
#pragma HLS interface ap_none port=oob_irq
FINN_RESET(lookup_ext)
	lookup_ext.execute(in0_V, out0_V, mem, size, oob_count, oob_irq);
}

#ifndef __SYNTHESIS__
void lookup_ext_top_reset() { finn::reset_csim(lookup_ext); }
#endif
