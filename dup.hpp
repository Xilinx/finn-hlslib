/****************************************************************************
 * Copyright (C) 2024 - 2026, Advanced Micro Devices, Inc.
 * All rights reserved.
 *
 * SPDX-License-Identifier: BSD-3-Clause
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef DUP_HPP
#define DUP_HPP

#include <hls_stream.h>
#include <initializer_list>
#include <utility>


namespace finn {

/**
 * Stream duplication: per invocation, reads one element when available and
 * writes it to every destination. No state, so no rst; FINN_RESET is not
 * needed.
 */
class Dup {
public:
	/** Destinations as a parameter pack. */
	template<
		typename    TI, // Type carried on input stream
		typename... TO  // Types carried on output streams, must be assignable from TI
	>
	void execute(
		hls::stream<TI>    &src,
		hls::stream<TO>&... dst
	) {
#pragma HLS pipeline II=1 style=flp
		if(!src.empty()) {
			TI const  x = src.read();
			(void)std::initializer_list<int>{(dst.write(x), 0)...};
		}
	}

	/** An array of N destinations of the same type. */
	template<
		typename     TI, // Type carried on input stream
		typename     TO, // Type carried on output streams, must be assignable from TI
		std::size_t  N   // Number of output streams
	>
	void execute(
		hls::stream<TI>  &src,
		hls::stream<TO> (&dst)[N]
	) {
#pragma HLS inline
		execute_array(src, dst, std::make_index_sequence<N>());
	}

private:
	template<typename  TI, typename  TO, std::size_t... IDXS>
	void execute_array(
		hls::stream<TI>  &src,
		hls::stream<TO> (&dst)[sizeof...(IDXS)],
		std::index_sequence<IDXS...>
	) {
#pragma HLS inline
		execute(src, dst[IDXS]...);
	}

}; // Dup

} // namespace finn

#endif
