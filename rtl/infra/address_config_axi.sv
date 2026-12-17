/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of address_config (MLO base address register).
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming and reset conversion only; the parameters are
 *	address_config's with the defaults of FINN's address_config_wrapper.
 *	FINN interfaces: s_axilite by the same name; base_address is a
 *	side-band output (FINN ap_none).
 ***************************************************************************/

module address_config_axi #(
	int unsigned  BASE_ADDR_BITS = 64,
	int unsigned  AXIL_DATA_BITS = 32,

	localparam int unsigned  AXIL_ADDR_BITS = $clog2((1 + (BASE_ADDR_BITS-1)/AXIL_DATA_BITS) * (AXIL_DATA_BITS/8))
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// AXI-Lite Write
	input	logic  s_axilite_AWVALID,
	output	logic  s_axilite_AWREADY,
	input	logic [AXIL_ADDR_BITS-1:0]  s_axilite_AWADDR,
	input	logic [2:0]  s_axilite_AWPROT,
	input	logic  s_axilite_WVALID,
	output	logic  s_axilite_WREADY,
	input	logic [AXIL_DATA_BITS-1:0]  s_axilite_WDATA,
	input	logic [AXIL_DATA_BITS/8-1:0]  s_axilite_WSTRB,
	output	logic  s_axilite_BVALID,
	input	logic  s_axilite_BREADY,
	output	logic [1:0]  s_axilite_BRESP,

	// AXI-Lite Read
	input	logic  s_axilite_ARVALID,
	output	logic  s_axilite_ARREADY,
	input	logic [AXIL_ADDR_BITS-1:0]  s_axilite_ARADDR,
	input	logic [2:0]  s_axilite_ARPROT,
	output	logic  s_axilite_RVALID,
	input	logic  s_axilite_RREADY,
	output	logic [AXIL_DATA_BITS-1:0]  s_axilite_RDATA,
	output	logic [1:0]  s_axilite_RRESP,

	// Side-band: configured base address
	output	logic [BASE_ADDR_BITS-1:0]  base_address
);
`default_nettype none

	address_config #(.BASE_ADDR_BITS(BASE_ADDR_BITS), .AXIL_DATA_BITS(AXIL_DATA_BITS)) core (
		.aclk(ap_clk), .aresetn(ap_rst_n),
		.s_axilite_awaddr(s_axilite_AWADDR), .s_axilite_awprot(s_axilite_AWPROT),
		.s_axilite_awvalid(s_axilite_AWVALID), .s_axilite_awready(s_axilite_AWREADY),
		.s_axilite_wdata(s_axilite_WDATA), .s_axilite_wstrb(s_axilite_WSTRB),
		.s_axilite_wvalid(s_axilite_WVALID), .s_axilite_wready(s_axilite_WREADY),
		.s_axilite_bresp(s_axilite_BRESP), .s_axilite_bvalid(s_axilite_BVALID), .s_axilite_bready(s_axilite_BREADY),
		.s_axilite_araddr(s_axilite_ARADDR), .s_axilite_arprot(s_axilite_ARPROT),
		.s_axilite_arvalid(s_axilite_ARVALID), .s_axilite_arready(s_axilite_ARREADY),
		.s_axilite_rdata(s_axilite_RDATA), .s_axilite_rresp(s_axilite_RRESP),
		.s_axilite_rvalid(s_axilite_RVALID), .s_axilite_rready(s_axilite_RREADY),
		.base_address
	);

`default_nettype wire
endmodule : address_config_axi
