/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @brief	Lookup top as FINN's Lookup_hls generates it for mem_mode
 *		internal_embedded: a free-running Lookup over the embedded table.
 ****************************************************************************/
#include "lookup_top.hpp"
#include "shape/lookup.hpp"

// The table, as FINN generates it, from lookup.hbc
#include "embeddings.hpp"

static_assert(width_v<EmbeddingType> == EW, "Unexpected width of the embedding element.");
static_assert(TO::width == EmbeddingDim*EW, "Unexpected width of the packed embedding.");

static finn::Lookup<NumEmbeddings, EmbeddingDim, InputType, EmbeddingType>  lookup;

void lookup_top(
	hls::stream<TI> &in0_V,
	hls::stream<TO> &out0_V
) {
#pragma HLS interface axis port=in0_V
#pragma HLS interface axis port=out0_V
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
#pragma HLS bind_storage variable=embeddings type=ROM_2P impl=AUTO
	lookup.execute(in0_V, out0_V, embeddings);
}
