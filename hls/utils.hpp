/******************************************************************************
 *  Copyright (c) 2019, Xilinx, Inc.
 *  SPDX-License-Identifier: MIT
 *
 *******************************************************************************/

/*******************************************************************************
 *
 *  Authors: Giulio Gambardella <giuliog@xilinx.com>
 *           Thomas B. Preusser <thomas.preusser@utexas.edu>
 *             Marie-Curie Fellow, Xilinx Ireland, Grant Agreement No. 751339
 *           Christoph Doehring <cdoehrin@xilinx.com>
 *
 *  @file utils.hpp
 *
 *  This project has received funding from the European Union's Framework
 *  Programme for Research and Innovation Horizon 2020 (2014-2020) under
 *  the Marie Skłodowska-Curie Grant Agreement No. 751339.
 *
 *******************************************************************************/

#ifndef UTILS_HPP
#define UTILS_HPP

#include <limits>
#include <cstddef>
#include <utility>

#include <ap_int.h>
#include <hls_stream.h>
#include <utils/hls_version.h>
#if XILINX_HLS_VERSION_RELEASE >= 20242
#  include <ap_float.h>
#endif

#include "bitimage.hpp"

//- Kernel Object Reset -----------------------------------------------------

/**
 * Resets the kernel object obj from the scope that declares it: the reset
 * clears its public member rst, the state that must start defined after a
 * reset (storage such as buffers and masked accumulators stays outside rst):
 *
 *	finn::Dotp<PE, SIMD, WMEM, TA>  dot;	// at namespace scope: no guarded init
 *	void top(...) {
 *		...
 *	FINN_RESET(dot)
 *		dot.execute(wgt, src, dst);
 *	}
 *
 * A kernel class resets rst itself by `#pragma HLS reset variable=rst` in its
 * member functions. Vitis HLS honours that from 2025.2 only: earlier releases
 * ignore a reset pragma on a member (warning HLS 207-5555 on 2024.x, silently
 * on 2023.2 and 2025.1), so that rst would only hold its power-on values.
 * FINN_RESET covers these releases and expands to nothing from 2025.2 on
 * (by XILINX_HLS_VERSION_RELEASE of utils/hls_version.h) and wherever the
 * release is unknown, e.g. in a plain C++ build. Write it at every
 * instantiation regardless of the release.
 */
#define FINN_STR(...)  #__VA_ARGS__
#define FINN_PRAGMA(...)  _Pragma(FINN_STR(__VA_ARGS__))
#if defined(XILINX_HLS_VERSION_RELEASE) && (XILINX_HLS_VERSION_RELEASE < 20252)
# define FINN_RESET(...)  FINN_PRAGMA(HLS reset variable=__VA_ARGS__.rst)
#else
# define FINN_RESET(...)
#endif

/**
 * FINN_CSIM_RESET is 1 where a testbench can reset the kernel objects of a
 * top mid-stream: in C simulation and plain C++ builds, but not in the C/RTL
 * co-simulation, whose top is the RTL (Vitis HLS defines __HLS_COSIM__ for
 * both and __HLS_CSIM__ only for C simulation).
 */
#if !defined(__HLS_COSIM__) || defined(__HLS_CSIM__)
# define FINN_CSIM_RESET 1
#else
# define FINN_CSIM_RESET 0
#endif

#ifndef __SYNTHESIS__
namespace finn {
/** Empties stream s (C simulation). */
template<typename  T>
void drain(hls::stream<T> &s) {
	while(!s.empty())  s.read();
}

namespace detail {
	template<typename  K>
	auto clear_streams(K &obj, int) -> decltype(obj.clear_streams()) { obj.clear_streams(); }
	template<typename  K>
	void clear_streams(K&, long) {}
}

/**
 * C simulation model of a reset of the kernel object obj, for testbenches
 * that reset a kernel mid-stream (a top offers <top>_reset() to reach its
 * objects): rst takes its reset values, the initializers, while all other
 * members keep their contents, as storage does through a reset. A kernel
 * class owning streams between its processes (a dataflow class) empties
 * them in a member clear_streams(), which is called where it exists, as a
 * reset empties the FIFOs.
 */
template<typename  K>
void reset_csim(K &obj) {
	obj.rst = decltype(obj.rst)();
	detail::clear_streams(obj, 0);
}
} // namespace finn
#endif

//- Compile-Time Functions --------------------------------------------------

// ceil(log2(x))
template<typename T>
constexpr unsigned clog2(T  x) {
  return  x<2? 0 : 1+clog2((x+1)/2);
}

template<typename T>
constexpr unsigned gcd(T  a, T  b) {
	if(b == 0)  return  a;
	else {
		T const  r = a%b;
		return  (r == 0)? b : gcd(b, r);
	}
}
//- Resource Representatives -------------------------------------------------
class ap_resource_dflt {};
class ap_resource_lut {};
class ap_resource_dsp {};
//- Resource Representatives for sliding window-------------------------------
class ap_resource_lutram {};
class ap_resource_bram {};
class ap_resource_uram {};


//- Type Traits -------------------------------------------------------------

template<typename T>
struct is_ap_float : std::false_type {};

#ifdef __AP_FLOAT_H__
template<int W, int I>
struct is_ap_float<ap_float<W,I>> : std::true_type {};
#endif

template<typename T>
struct is_floating_point_or_ap_float
    : std::integral_constant<bool, std::is_floating_point<T>::value || is_ap_float<T>::value> {};

//- Custom std::numeric_limits<ap_(u)int<W>> for releases prior to 2025.2.
#if XILINX_HLS_VERSION_RELEASE < 20252
template<int  W>
class std::numeric_limits<ap_uint<W>> : public std::numeric_limits<void> {
public:
	static constexpr bool  is_specialized = true;
	static constexpr bool  is_signed = false;
	static constexpr bool  is_integer = true;
	static constexpr bool  is_exact = true;
	static constexpr bool  is_bounded = true;
	static constexpr bool  is_modulo = true;
	static constexpr unsigned  digits = W;
	static constexpr unsigned  radix  = 2;

	static ap_uint<W> min   () {
#pragma HLS inline
		return  0;
	}
	static ap_uint<W> lowest() {
#pragma HLS inline
		return  0;
	}
	static ap_uint<W> max   () {
#pragma HLS inline
		return  ap_uint<W>(0) - 1;
	}
};

template<int  W>
class std::numeric_limits<ap_int<W>> : public std::numeric_limits<void> {
public:
	static constexpr bool  is_specialized = true;
	static constexpr bool  is_signed = true;
	static constexpr bool  is_integer = true;
	static constexpr bool  is_exact = true;
	static constexpr bool  is_bounded = true;
	static constexpr bool  is_modulo = true;
	static constexpr unsigned  digits = W-1;
	static constexpr unsigned  radix  = 2;

	static ap_int<W> min   () {
#pragma HLS inline
		ap_int<W>  res = 0; res[W - 1] = 1; return  res;
	}
	static ap_int<W> lowest() {
#pragma HLS inline
		ap_int<W>  res = 0; res[W - 1] = 1; return  res;
	}
	static ap_int<W> max   () {
#pragma HLS inline
		ap_int<W>  res = 0; res[W - 1] = 1; return ~res;
	}
};
#endif

//- Streaming Flit with `last` Marking --------------------------------------
template<typename T>
struct flit_t {
	bool  last;
	T     data;

public:
	flit_t() {}
	flit_t(bool  last_, T const &data_) : last(last_), data(data_) {}
	~flit_t() {}
};

//- Zero-Width-Enabled Arbitrary-Precision Numbers ..........................

// Non-zero-width instances as thinnest possible wrapper around ap_uint<N>.
template<unsigned N> class ap_uzint : public ap_uint<N> {
public:
	template<typename... T> ap_uzint(T&&... val) : ap_uint<N>(std::forward<T>(val)...) {}
};

// Zero-width specialization avoiding the illegal ap_uint<0> parametrization.
template<> class ap_uzint<0> : public std::false_type {
	// Enable initialization and assignment from any source type with complete truncation.
public:
	template<typename... T> ap_uzint(T&&...) {}
	template<typename T> ap_uzint& operator=(T&&) { return *this; }

	// Allow but neutralize increment operators
	ap_uzint& operator++()    { return *this; }
	ap_uzint& operator++(int) { return *this; }
	ap_uzint& operator--()    { return *this; }
	ap_uzint& operator--(int) { return *this; }
	template<typename T> ap_uzint& operator+=(T&&) { return *this; }
	template<typename T> ap_uzint& operator-=(T&&) { return *this; }
};

// Non-zero-width instances as thinnest possible wrapper around ap_uint<N>.
template<unsigned N> class ap_zint : public ap_int<N> {
public:
	template<typename... T> ap_zint(T&&... val) : ap_int<N>(std::forward<T>(val)...) {}
};

// Zero-width specialization avoiding the illegal ap_uint<0> parametrization.
template<> class ap_zint<0> : public std::false_type {
	// Enable initialization and assignment from any source type with complete truncation.
public:
	template<typename... T> ap_zint(T&&...) {}
	template<typename T> ap_zint& operator=(T&&) { return *this; }

	// Allow but neutralize increment operators
	ap_zint& operator++()    { return *this; }
	ap_zint& operator++(int) { return *this; }
	ap_zint& operator--()    { return *this; }
	ap_zint& operator--(int) { return *this; }
	template<typename T> ap_zint& operator+=(T&&) { return *this; }
	template<typename T> ap_zint& operator-=(T&&) { return *this; }
};

//- Streaming Copy ----------------------------------------------------------
namespace finn {
	/** Stream copy: per invocation, moves one element when available. No state. */
	class Move {
	public:
		template<typename  T>
		void execute(hls::stream<T> &src, hls::stream<T> &dst) {
#pragma HLS pipeline II=1 style=flp
			if(!src.empty())  dst.write(src.read());
		}
	};
}

//- Modulus Counter ---------------------------------------------------------

/**
 * Modulus counter returning true upon each N-th call of tick.
 * @description
 *	The implementation internally counts from N-2, ..., 0, -1 wrapping back to
 *	N-2 so that the sign bit of the counter value can directly serve as the
 *	wrap-around indicator without requiring a multi-bit comparator.
 *	The counter starts at phase INIT (0 <= INIT < N) so that the first tick
 *	returning true is the (N-INIT)-th.
 */
template<unsigned  N, unsigned  INIT = 0> class ModCounter {
	static_assert(INIT < N, "Initial phase must be below modulus.");
	ap_int<1+clog2(N-1)>  cnt = int(N-2) - int(INIT);
public:
	bool last() const {
#pragma HLS inline
		return  cnt < 0;
	}
	/** Is the current phase within [lo, hi)? Intended for constant bounds. */
	bool between(unsigned const  lo, unsigned const  hi) const {
#pragma HLS inline
		return  (int(N-1) - int(hi) <= cnt) && (cnt <= int(N-2) - int(lo));
	}
	bool tick() {
#pragma HLS inline
		bool const  ret = last();
		cnt += ret? N-1 : -1;
		return  ret;
	}
};
template<unsigned  INIT> class ModCounter<1, INIT> {
public:
	bool last() const {
#pragma HLS inline
		return  true;
	}
	bool between(unsigned const  lo, unsigned const  hi) const {
#pragma HLS inline
		return  (lo == 0) && (0 < hi);
	}
	bool tick() const {
#pragma HLS inline
		return  true;
	}
};
template<unsigned  INIT> class ModCounter<0, INIT> {};

#endif
