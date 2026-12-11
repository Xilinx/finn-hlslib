/****************************************************************************
 * Copyright (C) 2024, Advanced Micro Devices, Inc.
 * All rights reserved.
 *
 * SPDX-License-Identifier: BSD-3-Clause
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ****************************************************************************/
#ifndef CROP_HPP
#define CROP_HPP

#include "utils.hpp"
#include <hls_stream.h>
#include <ap_int.h>


namespace finn {

/**
 * Cropping as a kernel object: passes the beats of the H x W x CF input
 * frame inside the CROP_N, CROP_E, CROP_S and CROP_W borders and drops the
 * rest. The frame position is the state the reset clears (rst); the top
 * resets it by FINN_RESET (utils.hpp) before Vitis HLS 2025.2.
 *
 * execute() is the free-running kernel: per invocation, it reads one beat
 * when available and forwards it unless cropped.
 */
template<
	typename  T,	// beat type
	unsigned  H,	// height of input feature map
	unsigned  W,	// width of input feature map
	unsigned  CF,	// channel fold (temporal, rather than spatial, factor of channel count)
	unsigned  CROP_N,	// cropping north
	unsigned  CROP_E = CROP_N,	// cropping east
	unsigned  CROP_S = CROP_N,	// cropping south
	unsigned  CROP_W = CROP_E	// cropping west
>
class Crop {
	static_assert(CROP_N+CROP_S < H, "Image height too small for cropping.");
	static_assert(CROP_W+CROP_E < W, "Image width too small for cropping.");

public:
	// The state the reset clears, the initializers are the reset values
	struct {
		ap_uzint<clog2(H)>  h = 0;
		ap_uzint<clog2(W)>  w = 0;
		ModCounter<CF>  cf;
	}  rst;

	void execute(hls::stream<T> &src, hls::stream<T> &dst) {
#pragma HLS pipeline II=1 style=flp
#pragma HLS reset variable=rst
		if(!src.empty()) {
			auto const  val = src.read();
			if(
				((CROP_N <= rst.h) && (rst.h < H-CROP_S)) &&
				((CROP_W <= rst.w) && (rst.w < W-CROP_E))
			) {
				dst.write(val);
			}

			if(rst.cf.tick()) {
				if(rst.w != W-1)  rst.w++;
				else {
					rst.w = 0;
					if(rst.h != H-1)  rst.h++;
					else  rst.h = 0;
				}
			}
		}
	}

}; // Crop

} // namespace finn

#endif
