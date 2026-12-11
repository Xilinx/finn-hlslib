/******************************************************************************
 *  Copyright (c) 2024, Advanced Micro Devices, Inc.
 *  All rights reserved.
 *
 *  Redistribution and use in source and binary forms, with or without
 *  modification, are permitted provided that the following conditions are met:
 *
 *  1.  Redistributions of source code must retain the above copyright notice,
 *     this list of conditions and the following disclaimer.
 *
 *  2.  Redistributions in binary form must reproduce the above copyright
 *      notice, this list of conditions and the following disclaimer in the
 *      documentation and/or other materials provided with the distribution.
 *
 *  3.  Neither the name of the copyright holder nor the names of its
 *      contributors may be used to endorse or promote products derived from
 *      this software without specific prior written permission.
 *
 *  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
 *  AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO,
 *  THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR
 *  PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR
 *  CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
 *  EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
 *  PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS;
 *  OR BUSINESS INTERRUPTION). HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
 *  WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR
 *  OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF
 *  ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 *
 ******************************************************************************/
#ifndef DWC_HPP
#define DWC_HPP

#include <type_traits>
#include "tensor_view.hpp"

namespace finn {

/**
 * Stream data width converter as a kernel object: converts between tensor
 * streams of different element counts but the same element type, one
 * dimension dividing the other. The word buffer is a member without a
 * reset; the subword counter is the state the reset clears (rst). The top
 * resets it by FINN_RESET (utils.hpp) before Vitis HLS 2025.2.
 *
 * @tparam	 T   Element type (e.g. ap_int<4>)
 * @tparam	 NI  Number of elements per input word
 * @tparam	 NO  Number of elements per output word
 */
template<typename T, unsigned NI, unsigned NO>
class DWC {
	static_assert((NI % NO == 0) || (NO % NI == 0), "One dimension must divide the other.");
	// subwords per wide word and their width
	static constexpr unsigned  K = NI > NO? NI/NO : NO/NI;
	static constexpr unsigned  E = NI > NO? NO : NI;
	tensor<T, K, E>  buf;	// no reset: (re)loaded before use

public:
	// The state the reset clears, the initializers are the reset values
	struct {
		unsigned  cnt = 0;	// subword of the wide word
	}  rst;

	void execute(
		hls::stream<tensor<T, NI>> &in,
		hls::stream<tensor<T, NO>> &out
	) {
#pragma HLS pipeline II=1 style=flp
#pragma HLS reset variable=rst
		// dispatch by tag rather than C++17 if constexpr: the testbench
		// stays C++14 for the front end of Vitis HLS 2024.2
		step(in, out, std::integral_constant<int, (NI > NO) - (NI < NO)>());
	}

private:
	// narrow: a wide input word leaves as K subwords
	void step(hls::stream<tensor<T, NI>> &in, hls::stream<tensor<T, NO>> &out, std::integral_constant<int, 1>) {
#pragma HLS inline
		if(rst.cnt == 0) {
			if(in.empty())  return;
			buf = in.read().template reshape<T, K, E>();
		}
		out.write(buf.slice(0));
		buf.slice(K-2, 0) = buf.slice(K-1, 1);
		if(rst.cnt++ == K-1)  rst.cnt = 0;
	}

	// pass-through
	void step(hls::stream<tensor<T, NI>> &in, hls::stream<tensor<T, NO>> &out, std::integral_constant<int, 0>) {
#pragma HLS inline
		if(!in.empty())  out.write(in.read());
	}

	// widen: K input subwords leave as a wide word
	void step(hls::stream<tensor<T, NI>> &in, hls::stream<tensor<T, NO>> &out, std::integral_constant<int, -1>) {
#pragma HLS inline
		if(!in.empty()) {
			buf.slice(K-2, 0) = buf.slice(K-1, 1);
			buf.slice(K-1) = in.read();
			if(rst.cnt++ == K-1) {
				rst.cnt = 0;
				out.write(buf.template reshape<T, NO>());
			}
		}
	}

}; // DWC

} // namespace finn

#endif
