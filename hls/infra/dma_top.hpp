/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Unit test tops of the DMA kernels of dma.hpp as FINN's IODMA uses
 *		them: memory to stream (also wrapping) and stream to memory.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#ifndef DMA_TOP_HPP
#define DMA_TOP_HPP

#include <ap_int.h>
#include <hls_stream.h>
#include "infra/dma.hpp"
#include "tensor.hpp"

using  word_t = tensor<ap_int<8>, 8>;	// a 64-bit DMA word
constexpr unsigned  BYTES = 24*8;	// bytes per repetition (24 words)
constexpr unsigned  WORDS = BYTES / 8;
constexpr unsigned  REPS = 19;	// not a multiple of 16: single and 16-fold bursts

void mem2stream_top(word_t *in, hls::stream<word_t> &out, unsigned  numReps);
void mem2stream_wrap_top(word_t *in, hls::stream<word_t> &out, unsigned  numReps);
void stream2mem_top(hls::stream<word_t> &in, word_t *out, unsigned  numReps);

#endif
