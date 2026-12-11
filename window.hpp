/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: BSD-3-Clause
 ****************************************************************************
 * @brief	Sliding-window server by shift reuse over delay lines.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  HLS counterpart of finn-rtllib/window/hdl/window.sv. Takes a padded
 *  feature map as a stream of beats, each carrying SIMD elements of one
 *  channel fold of one pixel, in (H, W, CF) order with the channel fold
 *  fastest, frames back to back. Every input pixel is stored once and read
 *  once per window row:
 *   - Column: KH-1 row buffers of DH*W*CF slots yield the KH row taps of
 *     the newest pixel column.
 *   - Taps: a shift register over these column words with taps at every
 *     horizontal position some window reads:
 *     x = l*SW + kw*DW for lane l and kernel column kw, counted from the
 *     left edge of lane 0. All tap distances are multiples of CF, so the
 *     taps hold the same channel fold of their pixels.
 *   - Sampling: counters track the newest beat and admit a window if its
 *     row and column lie on the stride grid; other beats pass without
 *     waiting, so frame edges need neither priming nor flushing.
 *   - Serving: each window is served NF times (replay) in S = KW/G sub-
 *     beats of G kernel columns per lane. The taps hold still while they
 *     are read. A beat carries L lanes of G column words of KH taps:
 *       dst element ((l*G + g)*KH + kh)*SIMD + s
 *     is element s of tap (kh, kw = j*G + g) of lane l in sub-beat j. The
 *     channel folds of a window position follow one another, so the weights
 *     of a consumer are ordered (nf, cf, j, l-shared g, kh, s).
 *
 *  Window order: per frame, for oh, for lane group m < OW/L, for cf, for
 *  replay n < NF, for sub-beat j < S. Lane l of group m covers output column
 *  m*L + l. See window.sv for a drawing of the geometry.
 *
 *  Selection of the sub-beat taps into the output register, as in the RTL:
 *   - MUX:   a G-of-KW multiplexer per lane; the taps are read in every
 *            sub-beat.
 *   - SHIFT: an output line with a register per tap position, loaded from
 *            the taps at the first sub-beat of each replay and shifted by
 *            G*DW positions in between, so that each lane reads fixed
 *            positions. The taps may advance during the last S-1 sub-beats.
 *  AUTO selects SHIFT for L > 1, MUX otherwise.
 *
 *  Timing: the output register is the only output stage, and the kernel is
 *  an II = 1 pipeline that stalls as a whole while the consumer does, with
 *  a latency of one cycle more than the RTL. Without stalls, a frame takes
 *  the cycles of the RTL: one per input beat that completes no window and
 *  S*NF per window for MUX (see finn.util.window.Window.period() for
 *  SHIFT). Unlike the RTL, a stalled output also holds back input beats
 *  that would not need to wait.
 *
 *  Requirements: KW divisible by G, the number of output columns OW
 *  divisible by L. Rows and columns beyond the last full window are
 *  dropped as in a convolution without padding. The output stream needs no
 *  register slice (AXI-Stream register_mode=off): the output register of
 *  the kernel serves as such, a slice of the wide beat would cost about as
 *  much as the kernel.
 *****************************************************************************/
#ifndef WINDOW_HPP
#define WINDOW_HPP

#include <ap_int.h>
#include <hls_stream.h>

#include "tensor.hpp"
#include "utils.hpp"


namespace finn {

/** Selection of the sub-beat taps, see Window. */
enum class window_select_e { AUTO, MUX, SHIFT };

/**
 * Storage of the row buffers, named and selected as by finn-rtllib's delay:
 *  - SHIFT:       a shift register, which synthesis maps to SRLs;
 *  - DISTRIBUTED: a LUTRAM ring;
 *  - BLOCK:       a BRAM ring.
 * AUTO takes SHIFT up to 33 slots, DISTRIBUTED up to 257 slots (or for
 * words narrower than 5 bits) and BLOCK beyond.
 */
enum class window_ram_e { AUTO, SHIFT, DISTRIBUTED, BLOCK };

namespace detail {
namespace window {

	constexpr window_ram_e  ram_style(window_ram_e  style, unsigned  depth, unsigned  width) {
		return
			depth <= 2?                     window_ram_e::SHIFT :	// no ring of a single slot
			style != window_ram_e::AUTO?    style :
			depth <= 33?                    window_ram_e::SHIFT :
			(depth <= 257) || (width < 5)?  window_ram_e::DISTRIBUTED :
			/* else */                      window_ram_e::BLOCK;
	}

	/**
	 * A ring step over LINES cascaded lines of DEPTH slots: v[0] enters the
	 * first line, v[r+1] becomes the output of line r, i.e. its input of
	 * DEPTH steps ago. A step reads its slot before overwriting it.
	 */
	template<typename  T, unsigned  LINES, unsigned  DEPTH>
	void ring_step(T (&mem)[LINES][DEPTH], ap_uint<clog2(DEPTH)> &ptr, T (&v)[LINES+1]) {
#pragma HLS inline
		for(unsigned  r = 0; r < LINES; r++) {
#pragma HLS unroll
			v[r+1] = mem[r][ptr];
			mem[r][ptr] = v[r];
		}
		ptr += ((DEPTH-1) & ~ptr) == 0? 1-int(DEPTH) : 1;	// end by the one-bits of DEPTH-1
	}

	/**
	 * Row buffers, specialized by storage as the bind_storage pragma takes
	 * literal options only. They are members of the kernel object; the ring
	 * pointer ptr is the kernel's (in its rst), as the memory itself needs no
	 * reset. The rings have more than two slots (see ram_style()), so that
	 * consecutive steps use different ones: no dependence between them.
	 */
	template<window_ram_e  STYLE, typename  T, unsigned  LINES, unsigned  DEPTH>
	class RowBuffers;

	template<typename  T, unsigned  LINES, unsigned  DEPTH>
	class RowBuffers<window_ram_e::SHIFT, T, LINES, DEPTH> {
		T  sr[LINES][DEPTH];
	public:
		template<typename  PTR>
		void step(PTR&, T (&v)[LINES+1]) {
#pragma HLS inline
#pragma HLS array_partition variable=sr complete dim=0
			for(unsigned  r = 0; r < LINES; r++) {
#pragma HLS unroll
				v[r+1] = sr[r][DEPTH-1];
				for(unsigned  i = DEPTH-1; i > 0; i--) {
#pragma HLS unroll
					sr[r][i] = sr[r][i-1];
				}
				sr[r][0] = v[r];
			}
		}
	};
	template<typename  T, unsigned  LINES, unsigned  DEPTH>
	class RowBuffers<window_ram_e::DISTRIBUTED, T, LINES, DEPTH> {
		T  mem[LINES][DEPTH];
	public:
		void step(ap_uint<clog2(DEPTH)> &ptr, T (&v)[LINES+1]) {
#pragma HLS inline
#pragma HLS array_partition variable=mem complete dim=1
#pragma HLS bind_storage variable=mem type=ram_s2p impl=lutram
#pragma HLS dependence variable=mem inter false
			ring_step(mem, ptr, v);
		}
	};
	template<typename  T, unsigned  LINES, unsigned  DEPTH>
	class RowBuffers<window_ram_e::BLOCK, T, LINES, DEPTH> {
		T  mem[LINES][DEPTH];
	public:
		void step(ap_uint<clog2(DEPTH)> &ptr, T (&v)[LINES+1]) {
#pragma HLS inline
#pragma HLS array_partition variable=mem complete dim=1
#pragma HLS bind_storage variable=mem type=ram_s2p impl=bram
#pragma HLS dependence variable=mem inter false
			ring_step(mem, ptr, v);
		}
	};

	/** Is x = l*SW + kw*DW for some lane l < L and kernel column kw < KW? */
	constexpr bool  is_tap(unsigned  x, unsigned  L, unsigned  KW, unsigned  SW, unsigned  DW) {
		for(unsigned  l = 0; l < L; l++) {
			if((x >= l*SW) && ((x - l*SW) % DW == 0) && ((x - l*SW) / DW < KW))  return  true;
		}
		return  false;
	}

} // namespace window
} // namespace detail



/**
 * Sliding-window server with shift reuse (see file header) as a kernel
 * object. The row buffers, the taps and the output register are members
 * without a reset (only words behind the sampling counters are read); the
 * sampling counters, the serving state and the ring pointer of the row
 * buffers are the state the reset clears (rst). The top resets it by
 * FINN_RESET (utils.hpp) before Vitis HLS 2025.2.
 *
 * execute() is the free-running kernel: per invocation, it reads at most
 * one beat from src and writes at most one beat to dst. The output beat
 * type is tensor<T, L, G, KH, SIMD>, so that dst[l][g][kh] is the SIMD
 * elements of tap (kh, j*G + g) of lane l in sub-beat j.
 */
template<
	typename  T,	// element type
	unsigned  SIMD,	// elements per input beat
	unsigned  H,	// padded input height
	unsigned  W,	// padded input width
	unsigned  CF,	// channel folds per pixel
	unsigned  KH,	// kernel height
	unsigned  KW,	// kernel width
	unsigned  SH = 1,	// vertical stride
	unsigned  SW = 1,	// horizontal stride
	unsigned  DH = 1,	// vertical dilation
	unsigned  DW = 1,	// horizontal dilation
	unsigned  L  = 1,	// lanes: output columns per beat
	unsigned  G  = KW,	// kernel columns per sub-beat and lane
	unsigned  NF = 1,	// replays of each window
	window_select_e  SELECT = window_select_e::AUTO,	// selection of the sub-beat taps
	window_ram_e  RAM_STYLE = window_ram_e::AUTO	// storage of the row buffers
>
class Window {
	static constexpr unsigned  S = KW / G;	// sub-beats per window
	static constexpr unsigned  P = (KW-1)*DW + (L-1)*SW;	// span of the lane windows in pixels
	static constexpr unsigned  OW = (W - (KW-1)*DW - 1)/SW + 1;
	static constexpr bool  SHIFT = (SELECT == window_select_e::SHIFT) || ((SELECT == window_select_e::AUTO) && (L > 1));
	static_assert((KH > 0) && (KW > 0) && (SH > 0) && (SW > 0) && (DH > 0) && (DW > 0), "Kernel, stride and dilation must be positive.");
	static_assert((L > 0) && (NF > 0) && (CF > 0) && (SIMD > 0), "Lanes, replays, channel folds and SIMD must be positive.");
	static_assert((G > 0) && (KW % G == 0), "G must divide KW.");
	static_assert((H > (KH-1)*DH) && (W > (KW-1)*DW), "Input smaller than the dilated kernel.");
	static_assert(OW % L == 0, "Output width not divisible by the lanes.");

	using  pix_t  = tensor<T, SIMD>;	// one channel fold of one pixel
	using  col_t  = tensor<T, KH, SIMD>;	// column of KH taps, kh = 0 on top
	using  beat_t = tensor<T, L, G, KH, SIMD>;

	//=======================================================================
	// Sampling: position of the incoming beat and the stride grid
	static constexpr unsigned  ROW_FIRST = (KH-1)*DH;	// first row on the grid
	static constexpr unsigned  COL_FIRST = P;	// first column on the grid
	static constexpr unsigned  COL_STEP  = L*SW;
	// distances to the grid at the last row and column, reloaded from
	static constexpr unsigned  ROW_LAST = (H-1 - ROW_FIRST) % SH == 0? 0 : SH - (H-1 - ROW_FIRST) % SH;
	static constexpr unsigned  COL_LAST = (W-1 - COL_FIRST) % COL_STEP == 0? 0 : COL_STEP - (W-1 - COL_FIRST) % COL_STEP;
	static constexpr unsigned  ROW_MAX = ROW_FIRST > SH-1? ROW_FIRST : SH-1;
	static constexpr unsigned  COL_MAX = COL_FIRST > COL_STEP-1? COL_FIRST : COL_STEP-1;

	//=======================================================================
	// Column: KH-1 cascaded row buffers of DH rows each
	static constexpr unsigned  LINES = KH-1;
	static constexpr unsigned  LINES_PAD = LINES? LINES : 1;	// no arrays of size 0
	static constexpr unsigned  DEPTH = DH*W*CF;
	static constexpr window_ram_e  ROW_STYLE = detail::window::ram_style(RAM_STYLE, DEPTH, pix_t::width);
	detail::window::RowBuffers<ROW_STYLE, ap_uint<pix_t::width>, LINES_PAD, DEPTH>  rows;

	//=======================================================================
	// Taps: Taps[i] holds the column i beats behind the newest, i.e. tap
	// position x = P - i/CF for i a multiple of CF. Positions no window
	// reads are kept as plain delays, which synthesis maps to SRLs.
	col_t  Taps[P*CF + 1];

	// output register: the beat for MUX, the line of tap positions for SHIFT
	beat_t  ODat;
	col_t  Line[P+1];

public:
	// The state the reset clears, the initializers are the reset values
	struct {
		// end-of-period counters running down to -1: the sign marks the last
		ap_int<1+clog2(CF-1)>  C = CF-2;
		ap_int<1+clog2(W-1)>   X = W-2;
		ap_int<1+clog2(H-1)>   Y = H-2;
		// distances to the next row and column on the grid minus one: the
		// sign marks a row or column on the grid
		ap_int<1+clog2(ROW_MAX)>  RowGrid = int(ROW_FIRST)-1;
		ap_int<1+clog2(COL_MAX)>  ColGrid = int(COL_FIRST)-1;

		// Serving: sub-beats and replays of each window
		bool  Pending = false;	// the taps hold a window still to be read
		bool  OVld = false;
		// sub-beat (S-2, ..., -1) and replay (NF-2, ..., -1) in the output
		// register, the signs mark the last; both rest at -1 while it is
		// empty or at its last sub-beat, so that a window starts as if
		// continuing a completed one
		ap_int<1+clog2(S -1)>  J = -1;
		ap_int<1+clog2(NF-1)>  N = -1;

		// ring pointer of the row buffers (unused for shift registers)
		ap_uint<clog2(DEPTH)>  Ptr = 0;
	}  rst;

	void execute(
		hls::stream<pix_t> &src,
		hls::stream<beat_t> &dst
	) {
#pragma HLS pipeline II=1 style=flp
		// The serving control is a recurrence of one cycle, all else feeds
		// the output register directly: no further pipeline registers.
#pragma HLS latency max=1
#pragma HLS reset variable=rst
#pragma HLS array_partition variable=Taps complete
#pragma HLS array_partition variable=Line complete

		if(rst.OVld) {
			// Blocking: the pipeline stalls with the consumer.
			if(!SHIFT)  dst.write(ODat);
			else {
				beat_t  y;
				for(unsigned  l = 0; l < L; l++) {
#pragma HLS unroll
					for(unsigned  g = 0; g < G; g++) {
#pragma HLS unroll
						y[l][g] = Line[l*SW + g*DW];
					}
				}
				dst.write(y);
			}
		}

		bool const  last_j = rst.J < 0;
		bool const  last_n = rst.N < 0;
		bool const  load = (rst.OVld && !(last_j && last_n)) || rst.Pending;	// continue or start a window
		ap_int<1+clog2(S -1)> const  jj = rst.J + (last_j? int(S)-1 : -1);
		ap_int<1+clog2(NF-1)> const  nn = rst.N + (last_j? (last_n? int(NF)-1 : -1) : 0);
		if(load) {
			if(!SHIFT) {
				// sub-beat j = S-2-jj: a G-of-KW selection per lane
				for(unsigned  l = 0; l < L; l++) {
#pragma HLS unroll
					for(unsigned  g = 0; g < G; g++) {
#pragma HLS unroll
						col_t  c = Taps[(P - l*SW - g*DW)*CF];
						for(unsigned  j = 1; j < S; j++) {
#pragma HLS unroll
							if(jj == int(S)-2-int(j))  c = Taps[(P - l*SW - (j*G + g)*DW)*CF];
						}
						ODat[l][g] = c;
					}
				}
			}
			else {
				// reload at the first sub-beat, then shift: every position on
				// the way is a tap
				for(unsigned  x = 0; x <= P; x++) {
#pragma HLS unroll
					if(detail::window::is_tap(x, L, KW, SW, DW)) {
						Line[x] = last_j? col_t(Taps[(P-x)*CF]) : col_t(Line[x + G*DW <= P? x + G*DW : x]);
					}
				}
			}
			rst.J = jj;
			rst.N = nn;
		}
		rst.OVld = load;

		// last sub-beat that reads the taps: then they may advance
		bool const  done = load && (nn < 0) && (SHIFT? last_j : jj < 0);
		if(!rst.Pending || done) {
			rst.Pending = false;
			pix_t  x;
			if(src.read_nb(x)) {
				// Sampling
				bool const  last_c = rst.C < 0;
				bool const  last_x = rst.X < 0;
				bool const  last_y = rst.Y < 0;
				bool const  grid_r = rst.RowGrid < 0;
				bool const  grid_c = rst.ColGrid < 0;
				rst.Pending = grid_r && grid_c;
				rst.C += last_c? int(CF)-1 : -1;
				if(last_c) {
					rst.X += last_x? int(W)-1 : -1;
					rst.ColGrid +=
						last_x?    int(COL_FIRST) - int(COL_LAST) :
						grid_c?    int(COL_STEP)-1 :
						/* else */ -1;
					if(last_x) {
						rst.Y += last_y? int(H)-1 : -1;
						rst.RowGrid +=
							last_y?    int(ROW_FIRST) - int(ROW_LAST) :
							grid_r?    int(SH)-1 :
							/* else */ -1;
					}
				}

				// Column: v[r] is r*DH rows above the newest
				ap_uint<pix_t::width>  v[LINES_PAD+1];
				v[0] = ap_uint<pix_t::width>(x);
				if(LINES > 0)  rows.step(rst.Ptr, v);
				col_t  c;
				for(unsigned  kh = 0; kh < KH; kh++) {
#pragma HLS unroll
					c[kh] = pix_t(v[KH-1-kh]);
				}

				// Taps
				for(unsigned  i = P*CF; i > 0; i--) {
#pragma HLS unroll
					Taps[i] = Taps[i-1];
				}
				Taps[0] = c;
			}
		}

	} // execute()

}; // Window

} // namespace finn

#endif
