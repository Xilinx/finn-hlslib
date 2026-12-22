/******************************************************************************
 * Copyright (c) 2019, Xilinx, Inc.
 * Copyright (c) 2025, AMD, Inc.
 * SPDX-License-Identifier: MIT
 ******************************************************************************
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ******************************************************************************/
#ifndef TOPK_HPP
#define TOPK_HPP

#include "tensor.hpp"
#include "utils.hpp"

/**
 * \brief   topk (function-pipelined) — returns the indices (labels) of the
 *          top-K values in stream, emitted in decreasing order.
 *
 * Two-phase operation: CAPTURE reads all N/PE input words
 * and maintains an ordered top-K buffer. EMIT drains the buffer.
 *
 * \tparam N   Number of classes of the dataset
 * \tparam K   Number of top classes to be selected in output
 * \tparam TI  [inferred] Datatype of the input
 * \tparam PE  [inferred] Number of inputs to be processed in parallel
 * \tparam TO  [inferred] Datatype of the output (must represent class indices [0, N))
 *
 * \param src  Input stream
 * \param dst  Output stream
 */
namespace finn {

/**
 * topk as a kernel object (see above). The ordered top-K buffer is a member
 * without a reset (initialized on the first input of a frame); the phase,
 * the class index and the emission counter are the state the reset clears
 * (rst). The top resets it by FINN_RESET (utils.hpp) before Vitis HLS 2025.2.
 */
template<
	unsigned  N,
	unsigned  K,
	typename  TI,
	unsigned  PE,
	typename  TO
>
class TopK {
	static_assert(clog2(N) <= std::numeric_limits<TO>::digits, "TO must represent class indices [0, N)");

	static constexpr unsigned  STATE_CAPTURE = 0;
	static constexpr unsigned  STATE_EMIT    = 1;

	TI  topval[K];
	TO  toplabels[K];

public:
	// The state the reset clears, the initializers are the reset values
	struct {
		ap_uint<1>  state = STATE_CAPTURE;
		ap_uzint<clog2(N)>  idx = 0;
		ModCounter<K>  emit_cnt;
	}  rst;

	void execute(
		hls::stream<tensor<TI, PE>> &src,
		hls::stream<tensor<TO,  1>> &dst
	) {
#pragma HLS pipeline II=1 style=frp
#pragma HLS reset variable=rst
#pragma HLS array_partition variable=topval complete
#pragma HLS array_partition variable=toplabels complete

		if(rst.state == STATE_CAPTURE) {
			if(!src.empty()) {

				// Initialize on first block
				if(rst.idx == 0) {
					for(unsigned  i = 0; i < K; i++) {
#pragma HLS unroll
						topval[i]    = std::numeric_limits<TI>::lowest();
						toplabels[i] = 0;
					}
				}

				// Process PE elements in parallel
				auto const  inElem = src.read();
				for(unsigned  i = 0; i < PE; i++) {
#pragma HLS unroll
					TI const  val = inElem[i];

					// Parallel comparison — buffer is ordered, smallest at index 0;
					// before the K-th input of a vector, slots j < K-(idx+i) are
					// still empty and take any value, also the lowest of TI
					bool  cmp[K+1];
					for(unsigned  j = 0; j < K; j++) {
#pragma HLS unroll
						cmp[j] = (rst.idx + i + j < K) || (val > topval[j]);
					}
					cmp[K] = false;

					// Ordered insertion
					for(unsigned  j = 0; j < K; j++) {
#pragma HLS unroll
						if(cmp[j]) {
							if(cmp[j+1]) {
								topval   [j] = topval   [j+1];
								toplabels[j] = toplabels[j+1];
							}
							else {
								topval   [j] = val;
								toplabels[j] = rst.idx + i;
							}
						}
					}
				}

				if(rst.idx != N-PE)  rst.idx += PE;
				else {
					rst.idx = 0;
					rst.state = STATE_EMIT;
				}
			}
		}
		else {
			// Emit top labels in decreasing order (largest first)
			dst.write(tensor<TO, 1>{toplabels[K-1]});
			for(unsigned  i = K-1; i > 0; i--) {
#pragma HLS unroll
				toplabels[i] = toplabels[i-1];
			}
			if(rst.emit_cnt.tick())  rst.state = STATE_CAPTURE;
		}
	}

}; // TopK

} // namespace finn

#endif
