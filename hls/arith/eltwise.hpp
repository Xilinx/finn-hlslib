/******************************************************************************
 *  Copyright (c) 2022, Xilinx, Inc.
 *  SPDX-License-Identifier: MIT
 *
 ******************************************************************************/

/******************************************************************************
 *	@brief
 *		Templatized streaming elementwise operator, consuming two streams and
 *		producing a third. The operator and datatypes can be customized.
 *	@author Yaman Umuroglu <yamanu@amd.com>
 *	@author Thomas B. Preußer <thomas.preusser@amd.com>
 ******************************************************************************/

#ifndef ELTWISE_HPP
#define ELTWISE_HPP

#include <hls_stream.h>
#include "tensor.hpp"


namespace finn {

/**
 * Elementwise operation of two tensor streams: per invocation, reads one
 * tensor from each input when both are available and writes f(a, b) per
 * element. No state, so no rst; FINN_RESET is not needed.
 *
 * \tparam PE         Number of channels computed in parallel
 */
template<unsigned  PE>
class Eltwise {
public:
	/**
	 * \tparam TE0        Element type of input 0
	 * \tparam TE1        Element type of input 1
	 * \tparam TEO        Element type of output
	 * \tparam Fxn        Function class (e.g. Max, Avg, Sum) - safely deducible
	 */
	template<typename TE0, typename TE1, typename TEO, typename Fxn>
	void execute(
		hls::stream<tensor<TE0, PE>> &in0,
		hls::stream<tensor<TE1, PE>> &in1,
		hls::stream<tensor<TEO, PE>> &out,
		Fxn &&f
	) {
#pragma HLS pipeline II=1 style=flp
		if(!in0.empty() && !in1.empty()) {
			auto const  a = in0.read();
			auto const  b = in1.read();
			tensor<TEO, PE>  y;
			for(unsigned  pe = 0; pe < PE; pe++) {
#pragma HLS unroll
				y[pe] = f(a[pe], b[pe]);
			}
			out.write(y);
		}
	}

}; // Eltwise

} // namespace finn

#endif
