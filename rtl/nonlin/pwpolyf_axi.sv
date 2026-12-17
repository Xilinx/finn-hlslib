/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of pwpolyf.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are pwpolyf's
 *	(its coefficients come from the package pwpolyf_pkg). FINN interfaces:
 *	in0_V -> s_axis_input, out0_V -> m_axis_output.
 ***************************************************************************/

module pwpolyf_axi #(
	int unsigned  PE = 1,
	string  FUNC = "gelu"
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream
	input	logic [PE*32-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Output Stream
	output	logic [PE*32-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	pwpolyf #(.PE(PE), .FUNC(FUNC)) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.xdat(s_axis_input_tdata), .xvld(s_axis_input_tvalid), .xrdy(s_axis_input_tready),
		.ydat(m_axis_output_tdata), .yvld(m_axis_output_tvalid), .yrdy(m_axis_output_tready)
	);

`default_nettype wire
endmodule : pwpolyf_axi
