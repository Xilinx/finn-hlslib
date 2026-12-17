/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of where.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are where's.
 *	FINN interfaces: in0_V -> s_axis_cond, in1_V -> s_axis_x,
 *	in2_V -> s_axis_y, out0_V -> m_axis_output.
 ***************************************************************************/

module where_axi #(
	int unsigned  DATA_WIDTH,
	int unsigned  PE = 1,
	int unsigned  NDIMS,
	int unsigned  OUT_SHAPE[NDIMS]  = '{ default: 1 },
	int unsigned  COND_SHAPE[NDIMS] = '{ default: 1 },
	int unsigned  X_SHAPE[NDIMS]    = '{ default: 1 },
	int unsigned  Y_SHAPE[NDIMS]    = '{ default: 1 },
	parameter  RAM_STYLE = "auto",

	localparam int unsigned  COND_PE = (COND_SHAPE[NDIMS-1] == 1)? 1 : PE,
	localparam int unsigned  X_PE    = (X_SHAPE[NDIMS-1]    == 1)? 1 : PE,
	localparam int unsigned  Y_PE    = (Y_SHAPE[NDIMS-1]    == 1)? 1 : PE
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Condition Stream
	input	logic [COND_PE-1:0]  s_axis_cond_tdata,
	input	logic  s_axis_cond_tvalid,
	output	logic  s_axis_cond_tready,

	// X Stream (selected where the condition holds)
	input	logic [X_PE*DATA_WIDTH-1:0]  s_axis_x_tdata,
	input	logic  s_axis_x_tvalid,
	output	logic  s_axis_x_tready,

	// Y Stream (selected elsewhere)
	input	logic [Y_PE*DATA_WIDTH-1:0]  s_axis_y_tdata,
	input	logic  s_axis_y_tvalid,
	output	logic  s_axis_y_tready,

	// Output Stream
	output	logic [PE*DATA_WIDTH-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	where #(
		.DATA_WIDTH(DATA_WIDTH), .PE(PE), .NDIMS(NDIMS),
		.OUT_SHAPE(OUT_SHAPE), .COND_SHAPE(COND_SHAPE), .X_SHAPE(X_SHAPE), .Y_SHAPE(Y_SHAPE),
		.RAM_STYLE(RAM_STYLE)
	) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.cdat(s_axis_cond_tdata), .cvld(s_axis_cond_tvalid), .crdy(s_axis_cond_tready),
		.xdat(s_axis_x_tdata), .xvld(s_axis_x_tvalid), .xrdy(s_axis_x_tready),
		.ydat(s_axis_y_tdata), .yvld(s_axis_y_tvalid), .yrdy(s_axis_y_tready),
		.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .ordy(m_axis_output_tready)
	);

`default_nettype wire
endmodule : where_axi
