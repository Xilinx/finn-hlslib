/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef LOOKUP_TOP_HPP
#define LOOKUP_TOP_HPP

#include <cstdint>

#include <hls_stream.h>
#include <ap_int.h>

#include "tensor.hpp"

// Testbench Configuration Selection, set by lookup.hbc
//	LOOKUP_CFG	Table geometry and types, see below. lookup.hbc generates
//			the matching table embeddings.hpp (FINN mem_mode
//			internal_embedded) by the formula of embedding_bits().
#ifndef LOOKUP_CFG
# error "LOOKUP_CFG must be defined, see lookup.hbc."
#endif

#if LOOKUP_CFG == 0
// FINN's test: 130 embeddings of 25 ap_fixed<8,2>
constexpr unsigned  NumEmbeddings = 130;
constexpr unsigned  EmbeddingDim = 25;
using  InputType = ap_uint<8>;
using  EmbeddingType = ap_fixed<8, 2>;
constexpr unsigned  EW = 8;	// expected width of the embedding element
#elif LOOKUP_CFG == 1
// Deeper table of narrow embeddings of a wide type
constexpr unsigned  NumEmbeddings = 1000;
constexpr unsigned  EmbeddingDim = 4;
using  InputType = ap_uint<10>;
using  EmbeddingType = ap_int<16>;
constexpr unsigned  EW = 16;
#elif LOOKUP_CFG == 2
// Tiny table of single-element embeddings
constexpr unsigned  NumEmbeddings = 5;
constexpr unsigned  EmbeddingDim = 1;
using  InputType = ap_uint<3>;
using  EmbeddingType = ap_uint<3>;
constexpr unsigned  EW = 3;
#else
# error "Unknown LOOKUP_CFG."
#endif

using  TI = tensor<InputType, 1>;
using  TO = tensor<EmbeddingType, EmbeddingDim>;

void lookup_top(
	hls::stream<TI> &in0_V,
	hls::stream<TO> &out0_V
);

#endif
