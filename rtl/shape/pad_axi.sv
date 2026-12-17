/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of pad.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are pad's.
 *	FINN interfaces: in0_V -> s_axis_input, out0_V -> m_axis_output.
 ***************************************************************************/

module pad_axi #(
	int unsigned  C,
	int unsigned  PE = 1,
	int unsigned  W,

	int unsigned  IH = 1,
	int unsigned  IW,
	int unsigned  PAD_N = 0,
	int unsigned  PAD_S = 0,
	int unsigned  PAD_W = 0,
	int unsigned  PAD_E = 0,
	logic [W-1:0]  PAD_VALUE = '0,

	bit  EAGER  = 1,
	bit  TOKENS = 0,

	localparam int unsigned  TOKENS_W_DEPTH = (PAD_W > 0)? PAD_W : 1,
	localparam int unsigned  TOKENS_E_DEPTH = (PAD_E > 0)? PAD_E : 1,
	parameter logic [TOKENS_W_DEPTH-1:0][C-1:0][W-1:0]  TOKENS_W = '0,
	parameter logic [TOKENS_E_DEPTH-1:0][C-1:0][W-1:0]  TOKENS_E = '0
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream
	input	logic [PE*W-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Output Stream
	output	logic [PE*W-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	pad #(
		.C(C), .PE(PE), .W(W),
		.IH(IH), .IW(IW),
		.PAD_N(PAD_N), .PAD_S(PAD_S), .PAD_W(PAD_W), .PAD_E(PAD_E), .PAD_VALUE(PAD_VALUE),
		.EAGER(EAGER), .TOKENS(TOKENS), .TOKENS_W(TOKENS_W), .TOKENS_E(TOKENS_E)
	) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.idat(s_axis_input_tdata), .ivld(s_axis_input_tvalid), .irdy(s_axis_input_tready),
		.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .ordy(m_axis_output_tready)
	);

`default_nettype wire
endmodule : pad_axi
