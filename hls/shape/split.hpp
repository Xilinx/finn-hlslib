/******************************************************************************
 *  Copyright (c) 2024-2025, Advanced Micro Devices, Inc.
 *  SPDX-License-Identifier: MIT
 *
 * @author	Michal Danilowicz <danilowi@agh.edu.pl>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *******************************************************************************/

#ifndef SPLIT_HPP
#define SPLIT_HPP

#include <hls_stream.h>
#include <ap_int.h>
#include <algorithm>
#include <initializer_list>
#include <utility>

#include "utils.hpp"


//---------------------------------------------------------------------------
// Ultimate backing implementation with destination streams as parameter pack.

// Helper for parameter pack indexing.
namespace finn {
namespace detail {
namespace split {
	/** Recursive selector for writing to stream with represented index. */
	template<unsigned  IDX, typename... TO>
	class PackWriter {};

	/** Terminating with last stream in stream pack. */
	template<unsigned  IDX, typename  T0>
	class PackWriter<IDX, T0> {
	public:
		template<typename TI>
		void write(unsigned const  idx, TI &x, hls::stream<T0>& dst0) {
#pragma HLS inline
			if(idx == IDX)  dst0.write(x);
		}
	};

	/** Matching own index or recursively passing further into the pack. */
	template<unsigned  IDX, typename  T0, typename... TO>
	class PackWriter<IDX, T0, TO...> {
		PackWriter<IDX+1, TO...>  inner;

	public:
		template<typename TI>
		void write(unsigned const  idx, TI &x, hls::stream<T0>& dst0, hls::stream<TO>&... dst) {
#pragma HLS inline
			if(idx != IDX)  return  inner.write(idx, x, dst...);
			else  dst0.write(x);
		}
	};
} // namespace split
} // namespace detail
} // namespace finn

namespace finn {

/**
 * Channel split as a kernel object: forwards C[0] beats to the first
 * destination, then C[1] to the second and so on, round-robin. The
 * destination selection and its beat counter are the state the reset
 * clears (rst); the top resets it by FINN_RESET (utils.hpp) before Vitis
 * HLS 2025.2.
 */
template<unsigned... C>
class Split {
	static constexpr unsigned  N = sizeof...(C);
	static constexpr unsigned  WRAP_INC = (1<<clog2(N))-(N-1);
	static_assert(std::min({C...}) > 0, "Cannot have a zero channel count.");
	static constexpr unsigned  C0 = std::initializer_list<unsigned>{C...}.begin()[0];

public:
	// The state the reset clears, the initializers are the reset values
	struct {
		ap_uint<clog2(N)>                    sel = 0;
		ap_int<1+clog2(std::max({C...})-1)>  cnt = int(C0)-2;
	}  rst;

	template<typename  TI, typename... TO>
	void execute(
		hls::stream<TI>    &src,
		hls::stream<TO>&... dst
	) {
#pragma HLS pipeline II=1 style=flp
#pragma HLS reset variable=rst
		static_assert(sizeof...(TO) == N, "Number of channel counts must match number of destinations.");
		static unsigned const  CNT_INIT[N] = { (C-2)... };
		detail::split::PackWriter<0, TO...>  writer;
		if(!src.empty()) {
			TI const  x = src.read();
			writer.write(rst.sel, x, dst...);
			if(rst.cnt >= 0)  rst.cnt--;
			else {
				rst.sel += (rst.sel == N-1)? WRAP_INC : 1;
				rst.cnt = CNT_INIT[rst.sel];
			}
		}
	}

	/** An array of N destinations of the same type. */
	template<typename  TI, typename  TO, size_t  N>
	void execute(
		hls::stream<TI>  &src,
		hls::stream<TO> (&dst)[N]
	) {
#pragma HLS inline
		execute_array(src, dst, std::make_index_sequence<N>());
	}

private:
	template<typename  TI, typename  TO, size_t... IDXS>
	void execute_array(
		hls::stream<TI>  &src,
		hls::stream<TO> (&dst)[sizeof...(IDXS)],
		std::index_sequence<IDXS...>
	) {
#pragma HLS inline
		execute(src, dst[IDXS]...);
	}

}; // Split

} // namespace finn

#endif
