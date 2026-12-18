/******************************************************************************
* Copyright (c) 2021, Xilinx
* SPDX-License-Identifier: MIT
*
* @author	Yaman Umuroglu <yamanu@amd.com>
* @author	Thomas B. Preußer <thomas.preusser@amd.com>
*******************************************************************************/
#ifndef LOOKUP_HPP
#define LOOKUP_HPP

#include <ap_int.h>
#include <hls_stream.h>

#include "tensor.hpp"
#include "utils.hpp"


namespace finn {

/** Lookup of the embedding of each input index. No state. */
template <
    unsigned NumEmbeddings,
    unsigned EmbeddingDim,
    typename InputType,
    typename EmbeddingType>
class Lookup {
public:
    void execute(
        hls::stream<tensor<InputType, 1>> &in,
        hls::stream<tensor<EmbeddingType, EmbeddingDim>> &out,
        tensor<EmbeddingType, EmbeddingDim> const embeddings[NumEmbeddings]
    ) {
#pragma HLS pipeline II=1 style=flp
        if(!in.empty()) {
            auto const  inElem = in.read();
            out.write(embeddings[InputType(inElem[0])]);
        }
    }
};

} // namespace finn

/**
 * Lookup implementation over a table stored in AXI-accessible memory.
 */
namespace finn {

/**
 * Lookup from external memory as a kernel object: streams the EmbeddingSize
 * memory words of each input index from mem, counting the out-of-bounds
 * inputs (mapped to index 0). The counters are the state the reset clears
 * (rst); the top resets it by FINN_RESET (utils.hpp) before
 * Vitis HLS 2025.2.
 *
 * oob_count is an AXI-Lite register: a read returns the count of
 * out-of-bounds inputs not yet acknowledged, oob_irq is high while it is
 * not zero. Writing v acknowledges v of them: the count drops by v (by all
 * of it if v exceeds it), so writing back the count read clears what was
 * read without losing inputs counted since. A write is seen as a change of
 * the written value (the kernel sees the value, not the write): writing the
 * value of the previous write again acknowledges nothing; write 0 in
 * between to acknowledge the same number twice in a row.
 */
template <
	unsigned  EmbeddingSize,                            // Number of memory words per embedding
	unsigned  EmbeddingAlign = clog2(EmbeddingSize),    // Alignment of entries = number of word index bits
	typename  T_SRC = void,
	typename  T_DST = void
>
class LookupExt {
public:
	// The state the reset clears, the initializers are the reset values
	struct {
		unsigned  oob_count_li = 0;	// last acknowledge written
		unsigned  oob_count_int = 0;	// unacknowledged out-of-bounds inputs
	}  rst;

	void execute(
		hls::stream<T_SRC> &in0,
		hls::stream<T_DST> &out,
		T_DST const *const  mem,
		unsigned  const     size,
		unsigned           &oob_count,
		bool               &oob_irq
	) {
#pragma HLS pipeline II=EmbeddingSize+9 style=flp
#pragma HLS reset variable=rst

		// Acknowledge on a newly written value
		if(oob_count != rst.oob_count_li) {
			unsigned const  ack = oob_count;
			rst.oob_count_int = ack < rst.oob_count_int? rst.oob_count_int - ack : 0;
			rst.oob_count_li  = ack;
		}
		if(!in0.empty()) {
			T_SRC const  x = in0.read();

			// Map out-of-bounds inputs to an offset of zero and increment counter
			bool  const  oob = x >= T_SRC(size);
			ap_uint<T_SRC::width+EmbeddingAlign> const  ofs =
				((oob? T_SRC(0) : x), ap_uint<EmbeddingAlign>(0));
			rst.oob_count_int += oob;

			// Stream lookup data (burst inferred)
			for(unsigned  i = 0; i < EmbeddingSize; i++) {
#pragma HLS pipeline II=1 style=flp
				out.write(mem[ofs+i]);
			}
		}
		oob_count =  rst.oob_count_int;
		oob_irq   = (rst.oob_count_int != 0);
	}

}; // LookupExt

} // namespace finn

#endif
