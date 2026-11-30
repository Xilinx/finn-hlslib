/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: BSD-3-Clause
 ****************************************************************************
 * @brief	Sliding-window server by shift reuse over delay lines.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  HLS counterpart of finn-rtllib/window/hdl/window.sv with its "mux" tap
 *  selection. Takes a padded feature map as a stream of beats, each carrying
 *  SIMD elements of one channel fold of one pixel, in (H, W, CF) order with
 *  the channel fold fastest, frames back to back. Every input pixel is stored
 *  once and read once per window row:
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
 *  An invocation either takes an input beat or emits a sub-beat. The last
 *  sub-beat of a window also takes the next input beat so that a frame
 *  takes one invocation per input beat that completes no window and S*NF
 *  per window, the throughput of the RTL "mux" selection.
 *
 *  Requirements: KW divisible by G, the number of output columns OW
 *  divisible by L. Rows and columns beyond the last full window are
 *  dropped as in a convolution without padding.
 *****************************************************************************/
#ifndef WINDOW_HPP
#define WINDOW_HPP

#include <ap_int.h>
#include <hls_stream.h>

#include "tensor.hpp"
#include "utils.hpp"


/**
 * Sliding-window server with shift reuse (see file header).
 *
 * Reads at most one beat from src and writes at most one beat to dst per
 * invocation. The output beat type is tensor<T, L, G, KH, SIMD>, so that
 * dst[l][g][kh] is the SIMD elements of tap (kh, j*G + g) of lane l in
 * sub-beat j.
 */
template<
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
	typename  T,	// (inferred) element type
	unsigned  SIMD	// (inferred) elements per input beat
>
void window(
	hls::stream<tensor<T, SIMD>> &src,
	hls::stream<tensor<T, L, G, KH, SIMD>> &dst
) {
#pragma HLS pipeline II=1 style=flp

	constexpr unsigned  S = KW / G;	// sub-beats per window
	constexpr unsigned  P = (KW-1)*DW + (L-1)*SW;	// span of the lane windows in pixels
	constexpr unsigned  OW = (W - (KW-1)*DW - 1)/SW + 1;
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
	constexpr unsigned  ROW_FIRST = (KH-1)*DH;	// first row on the grid
	constexpr unsigned  COL_FIRST = P;	// first column on the grid
	constexpr unsigned  COL_STEP  = L*SW;
	// distances to the grid at the last row and column, reloaded from
	constexpr unsigned  ROW_LAST = (H-1 - ROW_FIRST) % SH == 0? 0 : SH - (H-1 - ROW_FIRST) % SH;
	constexpr unsigned  COL_LAST = (W-1 - COL_FIRST) % COL_STEP == 0? 0 : COL_STEP - (W-1 - COL_FIRST) % COL_STEP;
	constexpr unsigned  ROW_MAX = ROW_FIRST > SH-1? ROW_FIRST : SH-1;
	constexpr unsigned  COL_MAX = COL_FIRST > COL_STEP-1? COL_FIRST : COL_STEP-1;

	// end-of-period counters running down to -1: the sign marks the last
	static ap_int<1+clog2(CF-1)>  C = CF-2;
	static ap_int<1+clog2(W-1)>   X = W-2;
	static ap_int<1+clog2(H-1)>   Y = H-2;
	// distances to the next row and column on the grid minus one: the sign
	// marks a row or column on the grid
	static ap_int<1+clog2(ROW_MAX)>  RowGrid = int(ROW_FIRST)-1;
	static ap_int<1+clog2(COL_MAX)>  ColGrid = int(COL_FIRST)-1;
#pragma HLS reset variable=C
#pragma HLS reset variable=X
#pragma HLS reset variable=Y
#pragma HLS reset variable=RowGrid
#pragma HLS reset variable=ColGrid

	//=======================================================================
	// Column: KH-1 row buffers, each delaying the one above by DEPTH steps.
	// As the block RAM delay of finn-rtllib, a line is a ring of DEPTH-1
	// slots and a prefetch register: a step writes its slot and reads the
	// slot of the next step, which arrives after the read latency and waits
	// for the step after the next. Two such reads are in flight, so the
	// prefetch registers alternate by the parity of the step. This keeps the
	// memory latency out of the recurrence through the serving control: the
	// column of a step is complete in registers when the step is taken.
	constexpr unsigned  LINES = KH-1;
	constexpr unsigned  DEPTH = DH*W*CF;
	constexpr unsigned  RING  = DEPTH-1;
	// The slot read by a step must differ from the one it writes.
	static_assert((LINES == 0) || (RING > 1), "Row buffers of less than three slots are not supported.");
	static ap_uint<pix_t::width>  RowBuf[LINES? LINES : 1][RING];
	using  ptr_t = ap_uint<clog2(RING > 1? RING : 2)>;
	static ptr_t  Ptr = 0;	// slot of the next step, counting up
	static pix_t  Prefetch[LINES? LINES : 1][2];
	static bool  Odd = false;	// parity of the next step
#pragma HLS array_partition variable=RowBuf dim=1 complete
#pragma HLS bind_storage variable=RowBuf type=ram_s2p
#pragma HLS reset variable=RowBuf off
#pragma HLS reset variable=Ptr
#pragma HLS array_partition variable=Prefetch complete dim=0
	// A prefetch register is written at the step after it was read and next
	// read at the step after the next.
#pragma HLS dependence variable=Prefetch inter distance=2 true
#pragma HLS reset variable=Prefetch off
#pragma HLS reset variable=Odd

	//=======================================================================
	// Taps: Taps[i] holds the column i beats behind the newest, i.e. tap
	// position x = P - i/CF for i a multiple of CF. Positions no window
	// reads are kept as plain delays, which synthesis maps to SRLs.
	static col_t  Taps[P*CF + 1];
#pragma HLS array_partition variable=Taps complete
#pragma HLS reset variable=Taps off

	//=======================================================================
	// Serving: sub-beats and replays of the window held by the taps
	static bool  Pending = false;	// the taps hold a window still to be served
	// sub-beat (S-2, ..., -1) and replay (NF-2, ..., -1) of the next output
	// beat, the signs mark the last
	static ap_int<1+clog2(S -1)>  J = int(S)-2;
	static ap_int<1+clog2(NF-1)>  N = int(NF)-2;
#pragma HLS reset variable=Pending
#pragma HLS reset variable=J
#pragma HLS reset variable=N

	bool  take = !Pending;	// the taps may advance
	if(Pending) {
		// Sub-beat j = S-2-J: a G-of-KW selection per lane
		beat_t  y;
		for(unsigned  l = 0; l < L; l++) {
#pragma HLS unroll
			for(unsigned  g = 0; g < G; g++) {
#pragma HLS unroll
				col_t  c = Taps[(P - l*SW - g*DW)*CF];
				for(unsigned  j = 1; j < S; j++) {
#pragma HLS unroll
					if(J == int(S)-2-int(j))  c = Taps[(P - l*SW - (j*G + g)*DW)*CF];
				}
				y[l][g] = c;
			}
		}
		if(dst.write_nb(y)) {
			bool const  last_j = J < 0;
			bool const  last_n = N < 0;
			J += last_j? int(S)-1 : -1;
			N += last_j? (last_n? int(NF)-1 : -1) : 0;
			take = last_j && last_n;
		}
	}

	if(take) {
		Pending = false;
		pix_t  x;
		if(src.read_nb(x)) {
			// Sampling
			bool const  last_c = C < 0;
			bool const  last_x = X < 0;
			bool const  last_y = Y < 0;
			bool const  grid_r = RowGrid < 0;
			bool const  grid_c = ColGrid < 0;
			Pending = grid_r && grid_c;
			C += last_c? int(CF)-1 : -1;
			if(last_c) {
				X += last_x? int(W)-1 : -1;
				ColGrid +=
					last_x?    int(COL_FIRST) - int(COL_LAST) :
					grid_c?    int(COL_STEP)-1 :
					/* else */ -1;
				if(last_x) {
					Y += last_y? int(H)-1 : -1;
					RowGrid +=
						last_y?    int(ROW_FIRST) - int(ROW_LAST) :
						grid_r?    int(SH)-1 :
						/* else */ -1;
				}
			}

			// Column: row r of the column is r*DH rows above the newest
			ptr_t const  ptr_next = Ptr + (((RING-1) & ~Ptr) == 0? 1-int(RING) : 1);
			col_t  c;
			c[KH-1] = x;
			pix_t  above = x;
			for(unsigned  r = 0; r < LINES; r++) {
#pragma HLS unroll
				pix_t const  v = Prefetch[r][Odd];
				RowBuf[r][Ptr] = ap_uint<pix_t::width>(above);
				Prefetch[r][Odd] = pix_t(RowBuf[r][ptr_next]);
				c[KH-2-r] = v;
				above = v;
			}
			Ptr = ptr_next;
			Odd = !Odd;

			// Taps
			for(unsigned  i = P*CF; i > 0; i--) {
#pragma HLS unroll
				Taps[i] = Taps[i-1];
			}
			Taps[0] = c;
		}
	}

} // window()

#endif
