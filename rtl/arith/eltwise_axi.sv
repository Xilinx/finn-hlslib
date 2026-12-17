/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of eltwise.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are eltwise's.
 *	FINN interfaces: in0_V -> s_axis_in0 (operand a),
 *	in1_V -> s_axis_in1 (operand b), out0_V -> m_axis_output.
 ***************************************************************************/

module eltwise_axi #(
	parameter  OP,
	int unsigned  PE = 1,
	shortreal  B_SCALE = 1.0,
	bit  FORCE_BEHAVIORAL = 0,
	bit  A_FLOAT = 1,
	bit  B_FLOAT = 1,
	int unsigned  A_WIDTH  = 32,
	bit           A_SIGNED = 0,
	int unsigned  B_WIDTH  = 32,
	bit           B_SIGNED = 0,
	int unsigned  B_REP_D  = 0,
	bit [(B_REP_D? B_REP_D-1 : 0):0][31:0]  B_REP_DIMS  = '0,
	bit [(B_REP_D? B_REP_D-1 : 0):0][31:0]  B_REP_COEFS = '0,

	// Port widths as in eltwise
	localparam int unsigned  A_DAT_W = A_FLOAT? 32 : A_WIDTH,
	localparam int unsigned  B_DAT_W = B_FLOAT? 32 : B_WIDTH,
	localparam bit           BOTH_INT = !A_FLOAT && !B_FLOAT,
	localparam bit           IS_MUL   = (OP == "MUL"),
	localparam int unsigned  INT_WIDTH = BOTH_INT? A_WIDTH : 0,
	localparam int unsigned  O_WIDTH =
		BOTH_INT? (IS_MUL? 2*INT_WIDTH : INT_WIDTH + 1) : 32
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Operand a
	input	logic [PE*A_DAT_W-1:0]  s_axis_in0_tdata,
	input	logic  s_axis_in0_tvalid,
	output	logic  s_axis_in0_tready,

	// Operand b
	input	logic [PE*B_DAT_W-1:0]  s_axis_in1_tdata,
	input	logic  s_axis_in1_tvalid,
	output	logic  s_axis_in1_tready,

	// Output Stream
	output	logic [PE*O_WIDTH-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	eltwise #(
		.OP(OP), .PE(PE), .B_SCALE(B_SCALE), .FORCE_BEHAVIORAL(FORCE_BEHAVIORAL),
		.A_FLOAT(A_FLOAT), .B_FLOAT(B_FLOAT),
		.A_WIDTH(A_WIDTH), .A_SIGNED(A_SIGNED), .B_WIDTH(B_WIDTH), .B_SIGNED(B_SIGNED),
		.B_REP_D(B_REP_D), .B_REP_DIMS(B_REP_DIMS), .B_REP_COEFS(B_REP_COEFS)
	) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.adat(s_axis_in0_tdata), .avld(s_axis_in0_tvalid), .ardy(s_axis_in0_tready),
		.bdat(s_axis_in1_tdata), .bvld(s_axis_in1_tvalid), .brdy(s_axis_in1_tready),
		.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .ordy(m_axis_output_tready)
	);

`default_nettype wire
endmodule : eltwise_axi
