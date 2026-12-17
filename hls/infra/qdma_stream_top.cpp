/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Lucian Petrica <lucianp@xilinx.com>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#include "ap_int.h"
#include <hls_stream.h>
#include "infra/dma.hpp"

static finn::Qdma2StreamBatch<ap_uint<128>, 1000>  from_qdma;
static finn::Stream2QdmaBatch<ap_uint<128>, 1000>  to_qdma;

void qdma_conv_top(hls::stream<qdma_axis<128,0,0,0>> & in, hls::stream<qdma_axis<128,0,0,0>> & out){
#pragma HLS INTERFACE axis port=in
#pragma HLS INTERFACE axis port=out
	hls::stream<ap_uint<128>> internal_stream;
#pragma HLS RESOURCE variable=internal_stream core=FIFO_LUTRAM
#pragma HLS STREAM variable=internal_stream depth=32
#pragma HLS DATAFLOW
	from_qdma.execute(in, internal_stream, 1);
	to_qdma.execute(internal_stream, out, 1);
}
