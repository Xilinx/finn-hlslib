/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of stream_tap.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming, reset conversion and zero extension of the tap.
 *	TAP_WIDTH defaults to DATA_WIDTH and must be at least as wide.
 *	FINN interfaces: s_axis_0 -> s_axis_input,
 *	m_axis_0 -> m_axis_output, m_axis_1 -> m_axis_tap.
 ***************************************************************************/

module stream_tap_axi #(
	int unsigned  DATA_WIDTH,
	int unsigned  TAP_REP = 1,
	int unsigned  TAP_WIDTH = DATA_WIDTH
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream
	input	logic [DATA_WIDTH-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Forwarded Stream
	output	logic [DATA_WIDTH-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready,

	// Tap Stream
	output	logic [TAP_WIDTH-1:0]  m_axis_tap_tdata,
	output	logic  m_axis_tap_tvalid,
	input	logic  m_axis_tap_tready
);
`default_nettype none

	initial begin
		if(TAP_WIDTH < DATA_WIDTH) begin
			$error("%m: TAP_WIDTH must be at least DATA_WIDTH.");
			$finish;
		end
	end

	uwire [DATA_WIDTH-1:0]  tap_data;
	assign  m_axis_tap_tdata = TAP_WIDTH'(tap_data);

	stream_tap #(.DATA_WIDTH(DATA_WIDTH), .TAP_REP(TAP_REP)) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.idat(s_axis_input_tdata), .ivld(s_axis_input_tvalid), .irdy(s_axis_input_tready),
		.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .ordy(m_axis_output_tready),
		.tdat(tap_data), .tvld(m_axis_tap_tvalid), .trdy(m_axis_tap_tready)
	);

`default_nettype wire
endmodule : stream_tap_axi
