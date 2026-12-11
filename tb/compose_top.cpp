/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: BSD-3-Clause
 ****************************************************************************
 * @brief	Composability tops, see compose_top.hpp.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 ***************************************************************************/
#include "compose_top.hpp"

using namespace compose;

// the kernel objects at namespace scope
static finn::Dotp<PE, SIMD, 1, TA>  dotp_a, dotp_b;
static finn::InputGen<pix_t, 1, SF, NF, 0, SF, 1>  gen_a, gen_b;

void dotp_class_top(COMPOSE_DOTP_ARGS) {
#pragma HLS interface axis port=wa register_mode=off
#pragma HLS interface axis port=wb register_mode=off
#pragma HLS interface axis port=sa register_mode=off
#pragma HLS interface axis port=da register_mode=off
#pragma HLS interface axis port=sb register_mode=off
#pragma HLS interface axis port=db register_mode=off
#pragma HLS aggregate variable=sa compact=bit
#pragma HLS aggregate variable=sb compact=bit
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
FINN_RESET(dotp_a)
FINN_RESET(dotp_b)
	dotp_a.execute(wa, sa, da);
	dotp_b.execute(wb, sb, db);
}

void input_gen_class_top(COMPOSE_INPUT_GEN_ARGS) {
#pragma HLS interface axis port=sa
#pragma HLS interface axis port=da
#pragma HLS interface axis port=sb
#pragma HLS interface axis port=db
#pragma HLS aggregate variable=da compact=bit
#pragma HLS aggregate variable=db compact=bit
#pragma HLS interface ap_ctrl_none port=return
#pragma HLS dataflow disable_start_propagation
FINN_RESET(gen_a)
FINN_RESET(gen_b)
	gen_a.execute(sa, da);
	gen_b.execute(sb, db);
}
