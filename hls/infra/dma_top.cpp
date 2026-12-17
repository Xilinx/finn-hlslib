/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Unit test tops of the DMA kernels, see dma_top.hpp. With DMA_FREE,
 *		the former free functions (QoR baseline).
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include "dma_top.hpp"

#ifndef DMA_FREE
static finn::Mem2StreamBatch<word_t, BYTES>  m2s;
static finn::Mem2StreamBatchExternalWmem<word_t, BYTES>  m2s_wrap;
static finn::Stream2MemBatch<word_t, BYTES>  s2m;
#endif

void mem2stream_top(word_t *in, hls::stream<word_t> &out, unsigned  numReps) {
#pragma HLS interface m_axi offset=slave port=in depth=REPS*WORDS
#pragma HLS interface s_axilite port=in bundle=control
#pragma HLS interface s_axilite port=numReps bundle=control
#pragma HLS interface s_axilite port=return bundle=control
#pragma HLS interface axis port=out
#ifdef DMA_FREE
	Mem2Stream_Batch<word_t, BYTES>(in, out, numReps);
#else
	m2s.execute(in, out, numReps);
#endif
}

void mem2stream_wrap_top(word_t *in, hls::stream<word_t> &out, unsigned  numReps) {
#pragma HLS interface m_axi offset=slave port=in depth=REPS*WORDS
#pragma HLS interface s_axilite port=in bundle=control
#pragma HLS interface s_axilite port=numReps bundle=control
#pragma HLS interface s_axilite port=return bundle=control
#pragma HLS interface axis port=out
#ifdef DMA_FREE
	Mem2Stream_Batch_external_wmem<word_t, BYTES>(in, out, numReps);
#else
	m2s_wrap.execute(in, out, numReps);
#endif
}

void stream2mem_top(hls::stream<word_t> &in, word_t *out, unsigned  numReps) {
#pragma HLS interface m_axi offset=slave port=out depth=REPS*WORDS
#pragma HLS interface s_axilite port=out bundle=control
#pragma HLS interface s_axilite port=numReps bundle=control
#pragma HLS interface s_axilite port=return bundle=control
#pragma HLS interface axis port=in
#ifdef DMA_FREE
	Stream2Mem_Batch<word_t, BYTES>(in, out, numReps);
#else
	s2m.execute(in, out, numReps);
#endif
}
