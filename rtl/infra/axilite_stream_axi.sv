/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of axilite_stream.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Clock and reset renaming only (aclk/aresetn -> ap_clk/ap_rst_n); the
 *	parameters and the other ports are axilite_stream's. The request and
 *	response streams keep axilite_stream's byte-aligned widths.
 *	FINN interfaces: s_axilite, m_axis_req and s_axis_rsp by the same names.
 ***************************************************************************/

module axilite_stream_axi #(
	int unsigned  ADDR_WIDTH,
	int unsigned  IP_DATA_WIDTH,
	int unsigned  IP_ADDR_WIDTH = ADDR_WIDTH - 2,

	localparam int unsigned  REQ_WIDTH = (IP_DATA_WIDTH + IP_ADDR_WIDTH + 1 + 7)/8 * 8,
	localparam int unsigned  RSP_WIDTH = (IP_DATA_WIDTH + 7)/8 * 8
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// AXI-Lite Write
	output	logic  s_axilite_AWREADY,
	input	logic  s_axilite_AWVALID,
	input	logic [2:0]  s_axilite_AWPROT,
	input	logic [ADDR_WIDTH-1:0]  s_axilite_AWADDR,

	output	logic  s_axilite_WREADY,
	input	logic  s_axilite_WVALID,
	input	logic [ 3:0]  s_axilite_WSTRB,
	input	logic [31:0]  s_axilite_WDATA,

	input	logic  s_axilite_BREADY,
	output	logic  s_axilite_BVALID,
	output	logic [1:0]  s_axilite_BRESP,

	// AXI-Lite Read
	output	logic  s_axilite_ARREADY,
	input	logic  s_axilite_ARVALID,
	input	logic [2:0]  s_axilite_ARPROT,
	input	logic [ADDR_WIDTH-1:0]  s_axilite_ARADDR,

	input	logic  s_axilite_RREADY,
	output	logic  s_axilite_RVALID,
	output	logic [ 1:0]  s_axilite_RRESP,
	output	logic [31:0]  s_axilite_RDATA,

	// Request Stream
	output	logic [REQ_WIDTH-1:0]  m_axis_req_tdata,
	output	logic  m_axis_req_tvalid,
	input	logic  m_axis_req_tready,

	// Response Stream
	input	logic [RSP_WIDTH-1:0]  s_axis_rsp_tdata,
	input	logic  s_axis_rsp_tvalid,
	output	logic  s_axis_rsp_tready
);
`default_nettype none

	axilite_stream #(
		.ADDR_WIDTH(ADDR_WIDTH), .IP_DATA_WIDTH(IP_DATA_WIDTH), .IP_ADDR_WIDTH(IP_ADDR_WIDTH)
	) core (
		.aclk(ap_clk), .aresetn(ap_rst_n),

		.s_axilite_AWREADY, .s_axilite_AWVALID, .s_axilite_AWPROT, .s_axilite_AWADDR,
		.s_axilite_WREADY,  .s_axilite_WVALID,  .s_axilite_WSTRB,  .s_axilite_WDATA,
		.s_axilite_BREADY,  .s_axilite_BVALID,  .s_axilite_BRESP,
		.s_axilite_ARREADY, .s_axilite_ARVALID, .s_axilite_ARPROT, .s_axilite_ARADDR,
		.s_axilite_RREADY,  .s_axilite_RVALID,  .s_axilite_RRESP,  .s_axilite_RDATA,

		.m_axis_req_tdata, .m_axis_req_tvalid, .m_axis_req_tready,
		.s_axis_rsp_tdata, .s_axis_rsp_tvalid, .s_axis_rsp_tready
	);

`default_nettype wire
endmodule : axilite_stream_axi
