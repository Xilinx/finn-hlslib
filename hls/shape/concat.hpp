/******************************************************************************
 *  Copyright (c) 2024, Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 ******************************************************************************/

/*******************************************************************************
 *
 *  Authors: Thomas B. Preusser <thomas.preusser@amd.com>
 *           Michal Danilowicz <danilowi@agh.edu.pl>
 *
 *  \file concat.hpp
 *
 *  This file defines the channel concatenation kernel finn::Concat.
 *
 *******************************************************************************/

#ifndef CONCAT_HPP
#define CONCAT_HPP

#include <hls_stream.h>
#include <ap_int.h>
#include <algorithm>
#include <initializer_list>

#include "tensor.hpp"


namespace finn {
namespace detail {
namespace concat {
	/** Type conversion between tensors */
	template<typename TI, typename TO, unsigned N>
	void convert_tensor(tensor<TI, N> const &src, tensor<TO, N> &dst){
#pragma HLS inline
		for(unsigned i = 0; i < N; i++){
#pragma HLS UNROLL
			dst[i] = TO(src[i]);
		}
	}

	/** Recursive selector for reading from stream with represented index. */
	template<unsigned  IDX, typename... TI>
	class PackReader {};

	/** Terminating with last stream in stream pack. */
	template<unsigned  IDX, typename  T0>
	class PackReader<IDX, T0> {
	public:
		template<typename TO>
		bool read_nb(unsigned const  idx, TO &y, hls::stream<T0>& src0) {
#pragma HLS inline
			if(idx != IDX)  return  false;
			else {
				T0  y0;
				if(!src0.read_nb(y0))  return  false;
				convert_tensor(y0, y);
				return  true;
			}
		}
	};

	/** Matching own index or recursively passing further into the pack. */
	template<unsigned  IDX, typename  T0, typename... TI>
	class PackReader<IDX, T0, TI...> {
		PackReader<IDX+1, TI...>  inner;

	public:
		template<typename TO>
		bool read_nb(unsigned const  idx, TO &y, hls::stream<T0>& src0, hls::stream<TI>&... src) {
#pragma HLS inline
			if(idx != IDX)  return  inner.read_nb(idx, y, src...);
			else {
				T0  y0;
				if(!src0.read_nb(y0))  return  false;
				convert_tensor(y0, y);
				return  true;
			}
		}
	};
} // namespace concat
} // namespace detail
} // namespace finn

namespace finn {

/**
 * Channel concatenation as a kernel object: forwards C[0] beats of the
 * first source, then C[1] of the second and so on, round-robin. The source
 * selection and its beat counter are the state the reset clears (rst); the
 * top resets it by FINN_RESET (utils.hpp) before Vitis HLS 2025.2.
 * execute() takes an array of sources of the same type or a pack of
 * sources of different types (converted to the destination type).
 */
template<unsigned...  C>
class Concat {
	static constexpr unsigned  N = sizeof...(C);
	static_assert(std::min({C...}) > 0, "Cannot have a zero channel count.");
	static constexpr unsigned  C0 = std::initializer_list<unsigned>{C...}.begin()[0];

public:
	// The state the reset clears, the initializers are the reset values
	struct {
		ap_uint<clog2(N)>                    sel = 0;
		ap_int<1+clog2(std::max({C...})-1)>  cnt = int(C0)-2;
	}  rst;

	/** For inputs of the same datatype */
	template<typename  TO, typename  TI>
	void execute(
		hls::stream<TO> &dst,
		hls::stream<TI> (&src)[N]
	) {
#pragma HLS pipeline II=1 style=flp
#pragma HLS reset variable=rst
		static unsigned const  CNT_INIT[N] = { (C-2)... };
		TO  y;
		if(src[rst.sel].read_nb(y)) {
			dst.write(y);
			step(CNT_INIT);
		}
	}

	/** For inputs of different datatypes */
	template<typename  TO, typename...  TI>
	void execute(
		hls::stream<TO>    &dst,
		hls::stream<TI>&... src
	) {
#pragma HLS pipeline II=1 style=flp
#pragma HLS reset variable=rst
		static_assert(sizeof...(TI) == N, "Number of channel counts must match number of sources.");
		static unsigned const  CNT_INIT[N] = { (C-2)... };
		detail::concat::PackReader<0, TI...>  reader;
		TO  y;
		if(reader.read_nb(rst.sel, y, src...)) {
			dst.write(y);
			step(CNT_INIT);
		}
	}

private:
	void step(unsigned const (&cnt_init)[N]) {
#pragma HLS inline
		if(rst.cnt >= 0)  rst.cnt--;
		else {
			rst.sel = (rst.sel == N-1)? decltype(rst.sel)(0) : decltype(rst.sel)(rst.sel+1);
			rst.cnt = cnt_init[rst.sel];
		}
	}

}; // Concat

} // namespace finn

#endif
