/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Alexander Klassen <klassen9@gmx.de>
 ****************************************************************************/
#ifndef PAD_HPP
#define PAD_HPP

#include <hls_stream.h>
#include <ap_int.h>

#include "utils.hpp"

namespace finn {

/**
 * Padding as a kernel object: emits a frame of H x W pixels of CF channel
 * folds each, spaced by SY rows and SX columns, framed by PAD_N, PAD_E,
 * PAD_S and PAD_W positions of pad_val. The positions of the frame are the
 * state the reset clears (rst); the top resets it by FINN_RESET (utils.hpp)
 * before Vitis HLS 2025.2.
 *
 * execute() is the free-running kernel: per invocation, it writes one beat
 * of the padded frame, a padding beat or the next input beat when available.
 * Unless EAGER, the leading padding of a frame waits for its first input.
 */
template<
	typename  T,	// beat type
	unsigned  H,	// height of input feature map
	unsigned  W,	// width of input feature map
	unsigned  CF,	// channel fold (temporal, rather than spatial, factor of channel count)
	unsigned  PAD_N,	// padding north
	unsigned  PAD_E = PAD_N,	// padding east
	unsigned  PAD_S = PAD_N,	// padding south
	unsigned  PAD_W = PAD_E,	// padding west
	unsigned  SY = 1,	// spacing of image rows (interior padding of SY-1 rows)
	unsigned  SX = 1,	// spacing of image columns (interior padding of SX-1 columns)
	bool      EAGER = true	// emit leading padding without waiting for input
>
class Pad {
	/**
	 * One axis of the padded frame: LEAD leading positions, N data positions
	 * spaced by S (S-1 interior padding positions between neighbours) and
	 * TRAIL trailing positions.
	 *
	 * The phase counter only advances between the first and the last data
	 * position, i.e., (N-1)*S times per pass. Being a multiple of S, it
	 * returns to its initial last phase without ever being restarted.
	 */
	template<unsigned  N, unsigned  LEAD, unsigned  TRAIL, unsigned  S>
	class Axis {
		static_assert(N >= 1 && S >= 1, "Axis needs at least one data position and spacing of one.");
		static constexpr unsigned  SPAN = (N-1)*S + 1;
		static constexpr unsigned  LEN  = LEAD + SPAN + TRAIL;

		ModCounter<LEN>     pos;
		ModCounter<S, S-1>  ph;	// on its last phase at every data position

	public:
		/** Does the current position hold data (instead of padding)? */
		bool data() const {
#pragma HLS inline
			return  pos.between(LEAD, LEAD+SPAN) && ph.last();
		}
		/**
		 * Advance to the next position, wrapping around after the last.
		 * @return whether the axis wrapped around
		 */
		bool tick() {
#pragma HLS inline
			if(pos.between(LEAD, LEAD+SPAN-1))  ph.tick();
			return  pos.tick();
		}
	};

public:
	// The state the reset clears, the initializers are the reset values
	struct {
		Axis<H, PAD_N, PAD_S, SY>  ya;
		Axis<W, PAD_W, PAD_E, SX>  xa;
		ModCounter<CF>  cf;
		bool  lead = true;	// leading padding of the frame pending, only used if !EAGER
	}  rst;

	void execute(hls::stream<T> &src, hls::stream<T> &dst, T const &pad_val = from_bitimage<T>(0)) {
#pragma HLS function_instantiate variable=pad_val
#pragma HLS pipeline II=1 style=flp
#pragma HLS reset variable=rst
		bool  wr = true;
		if(!EAGER && rst.lead) {
			// Leading padding waits for the first input of the frame.
			if(src.empty())  wr = false;
			else             rst.lead = false;
		}
		bool const  d = rst.ya.data() && rst.xa.data();
		if(wr && d)  wr = !src.empty();
		if(wr) {
			dst.write(d? src.read() : pad_val);
			if(rst.cf.tick() && rst.xa.tick() && rst.ya.tick() && !EAGER)  rst.lead = true;
		}
	}

}; // Pad

} // namespace finn

#endif
