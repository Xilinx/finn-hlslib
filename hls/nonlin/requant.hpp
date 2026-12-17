/******************************************************************************
 *  Copyright (C) Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 *******************************************************************************
 * @brief	Requantization: scale + bias with rounding and saturation.
 * @author	Jakoba Petri-Koenig <jakoba.petri-koenig@amd.com>
 * @author	Thomas B. Preusser <thomas.preusser@amd.com>
 ******************************************************************************/

#ifndef REQUANT_HPP
#define REQUANT_HPP

#include "tensor.hpp"
#include <hls_stream.h>
#include <hls_math.h>

namespace finn {

/**
 * Per-channel requantization parameters.
 *
 * Layout [PE][NF] matches the thresholding convention: PE is
 * the first index so that ARRAY_PARTITION on dim=1 yields full
 * parallelism across the PE lanes.
 *
 * @tparam NF   Number of channel folds (NumChannels / PE)
 * @tparam PE   Number of channels processed in parallel
 */
template<unsigned NF, unsigned PE>
struct RequantParams {
	float  scales[PE][NF];
	float  biases[PE][NF];
};


/**
 * Requantization as a kernel object (function-pipelined):
 *
 * Computes  out = clip(round(in * scale + bias), MIN, MAX)
 * for each PE lane independently. The channel fold is the state the reset
 * clears (rst); the top resets it by FINN_RESET (utils.hpp) before Vitis
 * HLS 2025.2.
 *
 * @tparam NumChannels  Total number of channels
 * @tparam PE           Number of channels processed in parallel
 * @tparam MIN          Saturation minimum (inclusive)
 * @tparam MAX          Saturation maximum (inclusive)
 * @tparam TI           Input element type
 * @tparam TO           Output element type
 */
template<
	unsigned NumChannels, unsigned PE,
	int MIN, int MAX,
	typename TI, typename TO>
class Requant {
	static constexpr unsigned  NF = NumChannels / PE;

public:
	// The state the reset clears, the initializers are the reset values
	struct {
		unsigned  nf = 0;
	}  rst;

	/**
	 * @param in            Input stream
	 * @param out           Output stream
	 * @param params        Per-channel scale and bias parameters
	 */
	void execute(
		hls::stream<tensor<TI, PE>> &in,
		hls::stream<tensor<TO, PE>> &out,
		RequantParams<NF, PE> const &params
	) {
#pragma HLS pipeline II=1 style=flp
#pragma HLS reset variable=rst
		if(!in.empty()) {
			auto const  x = in.read();
			tensor<TO, PE>  y;
			for(unsigned  pe = 0; pe < PE; pe++) {
#pragma HLS unroll
				float  scaled = float(x[pe]) * params.scales[pe][rst.nf]
				              + params.biases[pe][rst.nf];
				int  rounded = int(hls::lrintf(scaled));
				if(rounded < MIN)  rounded = MIN;
				if(rounded > MAX)  rounded = MAX;
				y[pe] = TO(rounded);
			}
			out.write(y);
			if(++rst.nf == NF)  rst.nf = 0;
		}
	}

}; // Requant

} // namespace finn

#endif // REQUANT_HPP
