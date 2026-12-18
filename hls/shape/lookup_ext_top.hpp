/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef LOOKUP_EXT_TOP_HPP
#define LOOKUP_EXT_TOP_HPP

#include <hls_stream.h>
#include <ap_int.h>

#include "utils.hpp"

// Testbench Configuration Selection, set by lookup.hbc
//	LOOKUP_EXT_CFG	Table geometry in external memory, see below.
#ifndef LOOKUP_EXT_CFG
# error "LOOKUP_EXT_CFG must be defined, see lookup.hbc."
#endif

#if LOOKUP_EXT_CFG == 0
// FINN's test: 300 INT8 per embedding in 32-bit words, 32-bit indices
constexpr unsigned  MemBits = 32;
constexpr unsigned  EmbeddingDim = 300;	// 8-bit elements
using  T_SRC = ap_uint<32>;
constexpr unsigned  NumEmbeddings = 12;	// table entries in memory
#elif LOOKUP_EXT_CFG == 1
// Embeddings of 3 64-bit words, aligned to 4 words, 8-bit indices
constexpr unsigned  MemBits = 64;
constexpr unsigned  EmbeddingDim = 24;
using  T_SRC = ap_uint<8>;
constexpr unsigned  NumEmbeddings = 50;
#else
# error "Unknown LOOKUP_EXT_CFG."
#endif

// As FINN derives them
constexpr unsigned  EmbeddingSize = EmbeddingDim*8 / MemBits;
constexpr unsigned  EmbeddingAlign = clog2(EmbeddingSize);
using  T_DST = ap_uint<MemBits>;

// Memory: the table with every embedding at an aligned offset
constexpr unsigned  MEM_DEPTH = NumEmbeddings << EmbeddingAlign;

void lookup_ext_top(
	hls::stream<T_SRC> &in0_V,
	hls::stream<T_DST> &out0_V,
	T_DST const *const  mem,
	unsigned const  size,
	unsigned &oob_count,
	bool &oob_irq
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void lookup_ext_top_reset();
#endif

#endif
