/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of crop.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are crop's.
 *	FINN interfaces: in0_V -> s_axis_input, out0_V -> m_axis_output.
 ***************************************************************************/

module crop_axi #(
	int unsigned  H,
	int unsigned  W,
	int unsigned  CF,
	int unsigned  DATA_WIDTH,
	int unsigned  CROP_N,
	int unsigned  CROP_E = CROP_N,
	int unsigned  CROP_S = CROP_N,
	int unsigned  CROP_W = CROP_E
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream
	input	logic [DATA_WIDTH-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Output Stream
	output	logic [DATA_WIDTH-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	crop #(
		.H(H), .W(W), .CF(CF), .DATA_WIDTH(DATA_WIDTH),
		.CROP_N(CROP_N), .CROP_E(CROP_E), .CROP_S(CROP_S), .CROP_W(CROP_W)
	) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.idat(s_axis_input_tdata), .ivld(s_axis_input_tvalid), .irdy(s_axis_input_tready),
		.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .ordy(m_axis_output_tready)
	);

`default_nettype wire
endmodule : crop_axi
