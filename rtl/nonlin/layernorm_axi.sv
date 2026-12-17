/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of layernorm.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are
 *	layernorm's. FINN interfaces: in0_V -> s_axis_input,
 *	out0_V -> m_axis_output.
 ***************************************************************************/

module layernorm_axi #(
	int unsigned  N,
	int unsigned  SIMD,
	int unsigned  NUM_RSQRT_REFINEMENTS = 1,
	bit  FORCE_BEHAVIORAL = 0
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream
	input	logic [SIMD*32-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Output Stream
	output	logic [SIMD*32-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	layernorm #(
		.N(N), .SIMD(SIMD),
		.NUM_RSQRT_REFINEMENTS(NUM_RSQRT_REFINEMENTS), .FORCE_BEHAVIORAL(FORCE_BEHAVIORAL)
	) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.xdat(s_axis_input_tdata), .xvld(s_axis_input_tvalid), .xrdy(s_axis_input_tready),
		.ydat(m_axis_output_tdata), .yvld(m_axis_output_tvalid), .yrdy(m_axis_output_tready)
	);

`default_nettype wire
endmodule : layernorm_axi
