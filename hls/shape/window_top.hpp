/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Configurations and synthesis top of the window() unit test.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  Configurations 0 to 16 are those of rtl/shape/window_tb.sv,
 *  17 and 18 the geometries of the RTL resource comparison. WINDOW_CFG
 *  selects the configuration of the synthesis top, WINDOW_SELECT and
 *  WINDOW_RAM_STYLE its tap selection and row buffer storage.
 ***************************************************************************/
#ifndef WINDOW_TOP_HPP
#define WINDOW_TOP_HPP

#include <ap_int.h>
#include <hls_stream.h>

#include "tensor.hpp"
#include "shape/window.hpp"

using  finn::window_select_e;
using  finn::window_ram_e;

/**
 * One kernel object per kernel type, at namespace scope: the synthesis top
 * instantiates one configuration; in csim, the configurations run one after
 * the other.
 */
template<typename  K>
K  window_object;

#ifndef WINDOW_CFG
# define WINDOW_CFG 15
#endif
#ifndef WINDOW_SELECT
# define WINDOW_SELECT AUTO
#endif
#ifndef WINDOW_RAM_STYLE
# define WINDOW_RAM_STYLE AUTO
#endif

template<
	unsigned  SIMD_, unsigned  ELEM_WIDTH_,
	unsigned  H_, unsigned  W_, unsigned  CF_,
	unsigned  KH_, unsigned  KW_, unsigned  SH_, unsigned  SW_, unsigned  DH_, unsigned  DW_,
	unsigned  L_, unsigned  G_, unsigned  NF_
>
struct window_geom {
	static constexpr unsigned  SIMD = SIMD_;
	static constexpr unsigned  H = H_, W = W_, CF = CF_;
	static constexpr unsigned  KH = KH_, KW = KW_, SH = SH_, SW = SW_, DH = DH_, DW = DW_;
	static constexpr unsigned  L = L_, G = G_, NF = NF_;

	using  elem_t = ap_uint<ELEM_WIDTH_>;
	using  in_t   = tensor<elem_t, SIMD>;
	using  out_t  = tensor<elem_t, L, G, KH, SIMD>;

	template<window_select_e  SELECT = window_select_e::AUTO, window_ram_e  RAM_STYLE = window_ram_e::AUTO>
	static void run(hls::stream<in_t> &src, hls::stream<out_t> &dst) {
#pragma HLS inline
		using  kernel_t = finn::Window<elem_t, SIMD, H, W, CF, KH, KW, SH, SW, DH, DW, L, G, NF, SELECT, RAM_STYLE>;
FINN_RESET(window_object<kernel_t>)
		window_object<kernel_t>.execute(src, dst);
	}
#ifndef __SYNTHESIS__
	// C simulation: reset the kernel object (finn::reset_csim)
	template<window_select_e  SELECT = window_select_e::AUTO, window_ram_e  RAM_STYLE = window_ram_e::AUTO>
	static void reset() {
		using  kernel_t = finn::Window<elem_t, SIMD, H, W, CF, KH, KW, SH, SW, DH, DW, L, G, NF, SELECT, RAM_STYLE>;
		finn::reset_csim(window_object<kernel_t>);
	}
#endif
};

template<unsigned  ID>
struct window_cfg;
//                                       SIMD EW   H   W  CF KH KW SH SW DH DW  L  G NF
template<> struct window_cfg< 0> : window_geom<2, 4,  6,  7,  1, 3, 3, 1, 1, 1, 1, 1, 3, 1> {};	// 3x3, whole window per beat
template<> struct window_cfg< 1> : window_geom<2, 4,  5,  6,  3, 3, 3, 1, 1, 1, 1, 1, 1, 2> {};	// column sub-beats, replay
template<> struct window_cfg< 2> : window_geom<2, 4,  7,  7,  2, 3, 3, 2, 2, 1, 1, 1, 3, 1> {};	// stride 2
template<> struct window_cfg< 3> : window_geom<2, 4,  8,  8,  2, 3, 3, 1, 1, 2, 2, 1, 1, 1> {};	// dilation 2
template<> struct window_cfg< 4> : window_geom<2, 4,  5,  6,  1, 3, 3, 1, 1, 1, 1, 2, 3, 1> {};	// 2 lanes
template<> struct window_cfg< 5> : window_geom<2, 4,  5, 10,  4, 3, 3, 1, 1, 1, 1, 4, 1, 3> {};	// 4 lanes, sub-beats, replay
template<> struct window_cfg< 6> : window_geom<2, 4,  7,  9,  2, 3, 3, 2, 2, 1, 1, 2, 3, 1> {};	// lanes with stride 2
template<> struct window_cfg< 7> : window_geom<2, 4,  6,  8,  3, 2, 2, 2, 2, 1, 1, 2, 2, 1> {};	// non-overlapping 2x2/2, lanes
template<> struct window_cfg< 8> : window_geom<2, 4,  3,  4,  2, 1, 1, 1, 1, 1, 1, 1, 1, 2> {};	// 1x1
template<> struct window_cfg< 9> : window_geom<2, 4,  2,  9,  1, 1, 5, 1, 1, 1, 1, 1, 1, 1> {};	// 1x5
template<> struct window_cfg<10> : window_geom<2, 4,  7,  5,  2, 5, 3, 1, 1, 1, 1, 1, 3, 1> {};	// 5x3
template<> struct window_cfg<11> : window_geom<1, 4,  5, 10,  1, 3, 3, 1, 1, 1, 2, 3, 1, 1> {};	// dilation 2 with 3 lanes
template<> struct window_cfg<12> : window_geom<4, 8,  4, 70,  4, 3, 3, 1, 1, 1, 1, 1, 3, 1> {};	// block row buffers
template<> struct window_cfg<13> : window_geom<1, 4,  4,  5, 40, 3, 3, 1, 1, 1, 1, 1, 1, 1> {};	// long tap segments
template<> struct window_cfg<14> : window_geom<2, 4,  6,  8,  2, 3, 3, 1, 1, 1, 1, 2, 1, 2> {};	// 2 lanes, column sub-beats, replay
template<> struct window_cfg<15> : window_geom<2, 4,  4,  9,  2, 2, 4, 1, 1, 1, 1, 2, 2, 2> {};	// 2 of 4 columns per sub-beat, 2 lanes, replay
template<> struct window_cfg<16> : window_geom<2, 4,  2, 14,  1, 1, 6, 1, 1, 1, 2, 1, 2, 1> {};	// 2 of 6 columns per sub-beat, dilation 2
template<> struct window_cfg<17> : window_geom<8, 8, 34, 34,  4, 3, 3, 1, 1, 1, 1, 4, 1, 1> {};	// resource comparison (a): 4 lanes
template<> struct window_cfg<18> : window_geom<8, 8, 34, 34,  4, 3, 3, 1, 1, 1, 1, 1, 3, 1> {};	// resource comparison (b): whole window
constexpr unsigned  WINDOW_CFG_COUNT = 19;

using  top_cfg = window_cfg<WINDOW_CFG>;
constexpr window_select_e  TOP_SELECT = window_select_e::WINDOW_SELECT;
constexpr window_ram_e  TOP_RAM_STYLE = window_ram_e::WINDOW_RAM_STYLE;

void window_top(
	hls::stream<top_cfg::in_t> &src,
	hls::stream<top_cfg::out_t> &dst
);

#ifndef __SYNTHESIS__
// C simulation: reset the kernel object of the top (finn::reset_csim)
void window_top_reset();
#endif

#endif
