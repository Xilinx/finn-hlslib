/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Composability tops: two kernel instances with identical template
 *		arguments in one free-running dataflow top.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  Each top runs two independent channels A and B through the same kernel:
 *   - dotp_class_top():      two finn::Dotp objects;
 *   - input_gen_class_top(): two finn::InputGen objects.
 *  Each object has its own state although both share the template arguments.
 ***************************************************************************/
#ifndef COMPOSE_TOP_HPP
#define COMPOSE_TOP_HPP

#include <ap_int.h>
#include <hls_stream.h>

#include "linalg/dotp.hpp"
#include "shape/input_gen.hpp"
#include "tensor.hpp"
#include "utils.hpp"

namespace compose {
	// finn::Dotp: dense, streamed weights
	constexpr unsigned  PE = 2;
	constexpr unsigned  SIMD = 2;
	using  TI = ap_uint<4>;
	using  TW = ap_int<4>;
	using  TA = ap_int<14>;
	using  wgt_t = tensor<TW, PE, SIMD>;
	using  act_t = flit_t<tensor<TI, SIMD>>;
	using  out_t = tensor<TA, PE>;

	// finn::InputGen: each vector of SF pixels replayed NF times, last per SF
	constexpr unsigned  SF = 3;
	constexpr unsigned  NF = 2;
	using  pix_t = ap_uint<8>;
	using  rep_t = flit_t<pix_t>;
}

#define COMPOSE_DOTP_ARGS \
	hls::stream<compose::wgt_t> &wa, hls::stream<compose::act_t> &sa, hls::stream<compose::out_t> &da, \
	hls::stream<compose::wgt_t> &wb, hls::stream<compose::act_t> &sb, hls::stream<compose::out_t> &db
#define COMPOSE_INPUT_GEN_ARGS \
	hls::stream<compose::pix_t> &sa, hls::stream<compose::rep_t> &da, \
	hls::stream<compose::pix_t> &sb, hls::stream<compose::rep_t> &db

void dotp_class_top(COMPOSE_DOTP_ARGS);
void input_gen_class_top(COMPOSE_INPUT_GEN_ARGS);

#endif
