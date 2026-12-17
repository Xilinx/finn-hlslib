/******************************************************************************
 *  Copyright (c) 2019, Xilinx, Inc.
 *  SPDX-License-Identifier: MIT
 *
 ******************************************************************************/

/******************************************************************************
 *
 *  Authors: Giulio Gambardella <giuliog@xilinx.com>
 *           Thomas B. Preusser <thomas.preusser@utexas.edu>
 *             Marie-Curie Fellow, Xilinx Ireland, Grant Agreement No. 751339
 *           Christoph Doehring <cdoehrin@xilinx.com>
 *
 *  \file dma.hpp
 *
 *  Library of templated HLS functions for DMA access.
 *  This file lists a set of functions to access memory mapped values into
 *  streams.
 *
 *****************************************************************************/
#ifndef DMA_HPP
#define DMA_HPP

#include <hls_stream.h>
#include "ap_axi_sdata.h"
#include "utils.hpp"


namespace finn {

// DMA kernels between memory-mapped AXI and streams. They hold no state, so
// no rst; FINN_RESET is not needed. The _Batch kernels call the single-pass
// kernels as functions of their own: inlined, they would lose the burst
// inference.

/** Reads numBytes from memory into a stream. */
template<typename T, unsigned numBytes>
class Mem2Stream {
public:
	void execute(T *in, hls::stream<T> &out) {
		constexpr unsigned  numWords = numBytes / (width_v<T> / 8);
		static_assert(width_v<T> % 8 == 0, "");
		static_assert(numWords != 0, "");
		for (unsigned i = 0; i < numWords; i++) {
#pragma HLS pipeline style=flp II=1
			out.write(in[i]);
		}
	}
};

/** Writes numBytes from a stream into memory. */
template<typename T, unsigned numBytes>
class Stream2Mem {
public:
	void execute(hls::stream<T> &in, T *out) {
		constexpr unsigned  numWords = numBytes / (width_v<T> / 8);
		static_assert(width_v<T> % 8 == 0, "");
		static_assert(numWords != 0, "");
		for (unsigned i = 0; i < numWords; i++) {
#pragma HLS pipeline style=flp II=1
			out[i] = in.read();
		}
	}
};

/** Reads numReps consecutive blocks of numBytes, 16 per burst where possible. */
template<typename T, unsigned numBytes>
class Mem2StreamBatch {
	Mem2Stream<T, numBytes * 16>  burst16;
	Mem2Stream<T, numBytes>       burst1;
public:
	void execute(T *in, hls::stream<T> &out, unsigned const numReps) {
		constexpr unsigned  indsPerRep = numBytes / (width_v<T> / 8);
		unsigned rep = 0;
		// make sure Mem2Stream does not get inlined here
		// we lose burst inference otherwise
		while (rep != numReps) {
			unsigned  repsLeft = numReps - rep;
			if ((repsLeft & 0xF) == 0) {
				burst16.execute(&in[rep * indsPerRep], out);
				rep += 16;
			} else {
				burst1.execute(&in[rep * indsPerRep], out);
				rep += 1;
			}
		}
	}
};

/** Writes numReps consecutive blocks of numBytes, 16 per burst where possible. */
template<typename T, unsigned numBytes>
class Stream2MemBatch {
	Stream2Mem<T, numBytes * 16>  burst16;
	Stream2Mem<T, numBytes>       burst1;
public:
	void execute(hls::stream<T> &in, T *out, unsigned const numReps) {
		constexpr unsigned  indsPerRep = numBytes / (width_v<T> / 8);
		unsigned rep = 0;
		// make sure Stream2Mem does not get inlined here
		// we lose burst inference otherwise
		while (rep != numReps) {
			unsigned  repsLeft = numReps - rep;
			if ((repsLeft & 0xF) == 0) {
				burst16.execute(in, &out[rep * indsPerRep]);
				rep += 16;
			} else {
				burst1.execute(in, &out[rep * indsPerRep]);
				rep += 1;
			}
		}
	}
};

/** Reads the same block of numBytes numReps times (wrapping weight memory). */
template<typename T, unsigned numBytes>
class Mem2StreamBatchExternalWmem {
	Mem2Stream<T, numBytes>  pass;
public:
	void execute(T *in, hls::stream<T> &out, unsigned const numReps) {
		unsigned rep = 0;
		while (rep != numReps) {
			pass.execute(&in[0], out);
			rep += 1;
		}
	}
};

/** Strips the QDMA sideband of numReps frames of NumTotal words. */
template<typename T, unsigned NumTotal>
class Qdma2StreamBatch {
public:
	void execute(hls::stream<qdma_axis<width_v<T>,0,0,0>> &in, hls::stream<T> &out, unsigned const numReps) {
		for (unsigned image = 0; image < numReps; image++) {
			for (unsigned word = 0; word < NumTotal; word++) {
#pragma HLS pipeline style=flp II=1
				out.write(in.read().get_data());
			}
		}
	}
};

/** Adds the QDMA sideband (TLAST per frame of NumTotal words) to numReps frames. */
template<typename T, unsigned NumTotal>
class Stream2QdmaBatch {
public:
	void execute(hls::stream<T> &in, hls::stream<qdma_axis<width_v<T>,0,0,0>> &out, unsigned const numReps) {
		for (unsigned image = 0; image < numReps; image++) {
			for (unsigned word = 0; word < NumTotal; word++) {
#pragma HLS pipeline style=flp II=1
				qdma_axis<width_v<T>,0,0,0>  temp;
				temp.set_data(in.read());
				temp.set_keep(-1);
				temp.set_last(word == NumTotal-1);
				out.write(temp);
			}
		}
	}
};

} // namespace finn

#endif
