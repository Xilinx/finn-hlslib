/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of input_gen.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are
 *	input_gen's. The loop-nest markers olst and odone are not exposed.
 *	FINN interfaces (InnerShuffle): in0_V -> s_axis_input,
 *	out0_V -> m_axis_output.
 ***************************************************************************/

module input_gen_axi #(
	int unsigned  DATA_WIDTH,
	int unsigned  FM_SIZE,
	int unsigned  D,
	int unsigned  DIMS[D],
	int unsigned  COEFS[D],
	int unsigned  I = 1,
	int unsigned  P = 1,
	int unsigned  PDIMS[P]  = '{ default: 1 },
	int unsigned  PCOEFS[P] = '{ default: 0 },
	int unsigned  B = 1,
	int unsigned  NB = 1,
	int unsigned  K = 1,
	bit  SKEW = 0,
	int unsigned  Q = 1,
	int unsigned  G = 0,
	int unsigned  PHASE = 2,
	bit  ROW_OR = 0,
	bit  ADDR_REG = 0,
	int unsigned  CAP = 0,
	parameter  RAM_STYLE = "auto",
	int unsigned  READ_AHEAD_DEPTH = 262144
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream
	input	logic [I*DATA_WIDTH-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Output Stream
	output	logic [B*DATA_WIDTH-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	input_gen #(
		.DATA_WIDTH(DATA_WIDTH), .FM_SIZE(FM_SIZE),
		.D(D), .DIMS(DIMS), .COEFS(COEFS),
		.I(I), .P(P), .PDIMS(PDIMS), .PCOEFS(PCOEFS), .B(B),
		.NB(NB), .K(K), .SKEW(SKEW), .Q(Q), .G(G),
		.PHASE(PHASE), .ROW_OR(ROW_OR), .ADDR_REG(ADDR_REG), .CAP(CAP),
		.RAM_STYLE(RAM_STYLE), .READ_AHEAD_DEPTH(READ_AHEAD_DEPTH)
	) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.idat(s_axis_input_tdata), .ivld(s_axis_input_tvalid), .irdy(s_axis_input_tready),
		.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .olst(), .odone(),
		.ordy(m_axis_output_tready)
	);

`default_nettype wire
endmodule : input_gen_axi
