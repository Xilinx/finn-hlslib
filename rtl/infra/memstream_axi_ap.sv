/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of memstream_axi.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are
 *	memstream_axi's. The streams keep memstream_axi's byte-aligned widths.
 *	FINN interfaces: s_axilite -> s_axilite, s_axis_0 -> s_axis_set,
 *	m_axis_0 -> m_axis_output; ap_clk2x feeds the pumped memory.
 ***************************************************************************/

module memstream_axi_ap #(
	int unsigned  SETS,
	int unsigned  DEPTH,
	int unsigned  WIDTH,

	parameter  INIT_FILE = "",
	parameter  RAM_STYLE = "auto",
	bit  PUMPED_MEMORY = 0,
	bit  HIGH_PERFORMANCE = 0,

	localparam int unsigned  AXILITE_ADDR_WIDTH = $clog2(SETS * DEPTH * (2**$clog2((WIDTH+31)/32))) + 2,
	localparam int unsigned  SET_BITS = SETS > 2? $clog2(SETS) : 1
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_clk2x,
	input	logic  ap_rst_n,

	// AXI-Lite Write
	output	logic  s_axilite_AWREADY,
	input	logic  s_axilite_AWVALID,
	input	logic [2:0]  s_axilite_AWPROT,
	input	logic [AXILITE_ADDR_WIDTH-1:0]  s_axilite_AWADDR,

	output	logic  s_axilite_WREADY,
	input	logic  s_axilite_WVALID,
	input	logic [31:0]  s_axilite_WDATA,
	input	logic [ 3:0]  s_axilite_WSTRB,

	input	logic  s_axilite_BREADY,
	output	logic  s_axilite_BVALID,
	output	logic [1:0]  s_axilite_BRESP,

	// AXI-Lite Read
	output	logic  s_axilite_ARREADY,
	input	logic  s_axilite_ARVALID,
	input	logic [2:0]  s_axilite_ARPROT,
	input	logic [AXILITE_ADDR_WIDTH-1:0]  s_axilite_ARADDR,

	input	logic  s_axilite_RREADY,
	output	logic  s_axilite_RVALID,
	output	logic [ 1:0]  s_axilite_RRESP,
	output	logic [31:0]  s_axilite_RDATA,

	// Set Selection (ignored for SETS = 1)
	input	logic [((SET_BITS+7)/8)*8-1:0]  s_axis_set_tdata,
	input	logic  s_axis_set_tvalid,
	output	logic  s_axis_set_tready,

	// Continuous Output Stream
	output	logic [((WIDTH+7)/8)*8-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	memstream_axi #(
		.SETS(SETS), .DEPTH(DEPTH), .WIDTH(WIDTH),
		.INIT_FILE(INIT_FILE), .RAM_STYLE(RAM_STYLE),
		.PUMPED_MEMORY(PUMPED_MEMORY), .HIGH_PERFORMANCE(HIGH_PERFORMANCE)
	) core (
		.clk(ap_clk), .clk2x(ap_clk2x), .rst(!ap_rst_n),

		.awready(s_axilite_AWREADY), .awvalid(s_axilite_AWVALID), .awprot(s_axilite_AWPROT), .awaddr(s_axilite_AWADDR),
		.wready(s_axilite_WREADY),   .wvalid(s_axilite_WVALID),   .wdata(s_axilite_WDATA),   .wstrb(s_axilite_WSTRB),
		.bready(s_axilite_BREADY),   .bvalid(s_axilite_BVALID),   .bresp(s_axilite_BRESP),

		.arready(s_axilite_ARREADY), .arvalid(s_axilite_ARVALID), .arprot(s_axilite_ARPROT), .araddr(s_axilite_ARADDR),
		.rready(s_axilite_RREADY),   .rvalid(s_axilite_RVALID),   .rresp(s_axilite_RRESP),   .rdata(s_axilite_RDATA),

		.s_axis_0_tready(s_axis_set_tready), .s_axis_0_tvalid(s_axis_set_tvalid), .s_axis_0_tdata(s_axis_set_tdata),
		.m_axis_0_tready(m_axis_output_tready), .m_axis_0_tvalid(m_axis_output_tvalid), .m_axis_0_tdata(m_axis_output_tdata)
	);

`default_nettype wire
endmodule : memstream_axi_ap
