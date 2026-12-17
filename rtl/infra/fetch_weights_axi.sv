/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of fetch_weights: weights fetched from external
 *	memory for DotProd (mem_mode external_mem).
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	The composition of FINN's fetch_weights_wrapper: the vpc width
 *	converter between fetch_weights' DMA and its local weight buffer.
 *	The vpc with N = MH*MW crops the partial last AXI beat so that
 *	consecutive DMA transfers do not bleed stale data across boundaries.
 *	Its output group of IWSIMD real weight elements (one dot-product group
 *	for TH = 1, one tile slice for TH > 1) is zero-extended to the
 *	byte-aligned width fetch_weights takes; the pad bits are unused.
 *
 *	EN_MLO replaces the wrapper's `EN_MLO define: with it, the layer index
 *	comes from s_axis_idx; without it, s_axis_idx is ignored and layer 0 is
 *	fetched over and over. HAS_BASE_ADDRESS replaces the `HAS_BASE_ADDRESS
 *	define: without it, the base_address input is ignored and the weights
 *	sit at ADDRESS_OFFSET.
 *
 *	The output stream carries OWSIMD weights (OWSIMD = WSIMD for TH > 1,
 *	PE*SIMD for TH = 1) without the wrapper's byte padding, which is zero.
 *
 *	FINN interfaces: axi_mm -> m_axi_weights, in_idx0_V -> s_axis_idx,
 *	out0_V -> m_axis_output; base_address is a side-band input and done
 *	(the wrapper's out_done, a pulse per completed DMA transfer) a
 *	side-band output (FINN ap_none).
 ***************************************************************************/

module fetch_weights_axi #(
	int unsigned  MW,
	int unsigned  MH,
	int unsigned  PE,
	int unsigned  SIMD,
	int unsigned  TH = 1,
	int unsigned  WSIMD = PE*SIMD,	// weights per beat for TH > 1
	int unsigned  N_REPS,
	int unsigned  WEIGHT_WIDTH,
	int unsigned  N_LAYERS,

	int unsigned  ADDR_BITS = 64,
	int unsigned  DATA_BITS,
	int unsigned  LEN_BITS = 32,
	int unsigned  IDX_BITS = 16,

	bit [ADDR_BITS-1:0]  ADDRESS_OFFSET = 0,	// added to the base address
	bit  EN_MLO = 0,	// layer index from s_axis_idx, else always layer 0
	bit  HAS_BASE_ADDRESS = 0,	// use the base_address input, else a zero base

	localparam int unsigned  OWSIMD = (TH > 1)? WSIMD : PE*SIMD
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// External Memory
	output	logic [ADDR_BITS-1:0]  m_axi_weights_ARADDR,
	output	logic [1:0]  m_axi_weights_ARBURST,
	output	logic [3:0]  m_axi_weights_ARCACHE,
	output	logic [1:0]  m_axi_weights_ARID,
	output	logic [7:0]  m_axi_weights_ARLEN,
	output	logic  m_axi_weights_ARLOCK,
	output	logic [2:0]  m_axi_weights_ARPROT,
	output	logic [2:0]  m_axi_weights_ARSIZE,
	input	logic  m_axi_weights_ARREADY,
	output	logic  m_axi_weights_ARVALID,
	output	logic [ADDR_BITS-1:0]  m_axi_weights_AWADDR,
	output	logic [1:0]  m_axi_weights_AWBURST,
	output	logic [3:0]  m_axi_weights_AWCACHE,
	output	logic [1:0]  m_axi_weights_AWID,
	output	logic [7:0]  m_axi_weights_AWLEN,
	output	logic  m_axi_weights_AWLOCK,
	output	logic [2:0]  m_axi_weights_AWPROT,
	output	logic [2:0]  m_axi_weights_AWSIZE,
	input	logic  m_axi_weights_AWREADY,
	output	logic  m_axi_weights_AWVALID,
	input	logic [DATA_BITS-1:0]  m_axi_weights_RDATA,
	input	logic [1:0]  m_axi_weights_RID,
	input	logic  m_axi_weights_RLAST,
	input	logic [1:0]  m_axi_weights_RRESP,
	output	logic  m_axi_weights_RREADY,
	input	logic  m_axi_weights_RVALID,
	output	logic [DATA_BITS-1:0]  m_axi_weights_WDATA,
	output	logic  m_axi_weights_WLAST,
	output	logic [DATA_BITS/8-1:0]  m_axi_weights_WSTRB,
	input	logic  m_axi_weights_WREADY,
	output	logic  m_axi_weights_WVALID,
	input	logic [1:0]  m_axi_weights_BID,
	input	logic [1:0]  m_axi_weights_BRESP,
	output	logic  m_axi_weights_BREADY,
	input	logic  m_axi_weights_BVALID,

	// Layer Index (EN_MLO)
	input	logic [IDX_BITS-1:0]  s_axis_idx_tdata,
	input	logic  s_axis_idx_tvalid,
	output	logic  s_axis_idx_tready,

	// Weight Stream
	output	logic [OWSIMD*WEIGHT_WIDTH-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready,

	// Side-band: base address (HAS_BASE_ADDRESS) and transfer completion
	input	logic [ADDR_BITS-1:0]  base_address,
	output	logic  done
);
`default_nettype none

	localparam int unsigned  IWSIMD = (TH > 1)? WSIMD : SIMD;
	localparam int unsigned  DS_BITS_BA = (IWSIMD*WEIGHT_WIDTH+7)/8 * 8;
	localparam int unsigned  WS_BITS_BA = (OWSIMD*WEIGHT_WIDTH+7)/8 * 8;

	//=== Layer Index =======================================================
	uwire  idx_vld = EN_MLO? s_axis_idx_tvalid : 1;
	uwire [IDX_BITS-1:0]  idx_dat = EN_MLO? s_axis_idx_tdata : 0;
	uwire  idx_rdy;
	assign	s_axis_idx_tready = EN_MLO && idx_rdy;

	//=== DMA Width Converter ===============================================
	uwire  axis_dma_tvalid;
	uwire  axis_dma_tready;
	uwire [DATA_BITS-1:0]  axis_dma_tdata;

	uwire  axis_dwc_tvalid;
	uwire  axis_dwc_tready;
	uwire [IWSIMD*WEIGHT_WIDTH-1:0]  vpc_odat;
	vpc #(.W(WEIGHT_WIDTH), .N(MH*MW), .PI(DATA_BITS/WEIGHT_WIDTH), .PO(IWSIMD)) inst_dwc (
		.clk(ap_clk), .rst(!ap_rst_n),
		.ivld(axis_dma_tvalid), .irdy(axis_dma_tready),
		.idat(axis_dma_tdata[DATA_BITS/WEIGHT_WIDTH*WEIGHT_WIDTH-1:0]),
		.ovld(axis_dwc_tvalid), .ordy(axis_dwc_tready),
		.odat(vpc_odat)
	);
	uwire [DS_BITS_BA-1:0]  axis_dwc_tdata = vpc_odat;	// zero-extended

	//=== Weight Fetch ======================================================
	uwire [WS_BITS_BA-1:0]  m_axis_tdata;
	fetch_weights #(
		.PE(PE), .SIMD(SIMD), .TH(TH),
		.MH(MH), .MW(MW), .N_REPS(N_REPS),
		.WEIGHT_WIDTH(WEIGHT_WIDTH),
		.IWSIMD(IWSIMD), .OWSIMD(OWSIMD),
		.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS), .LEN_BITS(LEN_BITS), .IDX_BITS(IDX_BITS),
		.N_LAYERS(N_LAYERS), .ADDRESS_OFFSET(ADDRESS_OFFSET)
	) inst (
		.aclk(ap_clk), .aresetn(ap_rst_n),
		.m_done(done),

		.m_axi_ddr_araddr(m_axi_weights_ARADDR),
		.m_axi_ddr_arburst(m_axi_weights_ARBURST),
		.m_axi_ddr_arcache(m_axi_weights_ARCACHE),
		.m_axi_ddr_arid(m_axi_weights_ARID),
		.m_axi_ddr_arlen(m_axi_weights_ARLEN),
		.m_axi_ddr_arlock(m_axi_weights_ARLOCK),
		.m_axi_ddr_arprot(m_axi_weights_ARPROT),
		.m_axi_ddr_arsize(m_axi_weights_ARSIZE),
		.m_axi_ddr_arready(m_axi_weights_ARREADY),
		.m_axi_ddr_arvalid(m_axi_weights_ARVALID),
		.m_axi_ddr_awaddr(m_axi_weights_AWADDR),
		.m_axi_ddr_awburst(m_axi_weights_AWBURST),
		.m_axi_ddr_awcache(m_axi_weights_AWCACHE),
		.m_axi_ddr_awid(m_axi_weights_AWID),
		.m_axi_ddr_awlen(m_axi_weights_AWLEN),
		.m_axi_ddr_awlock(m_axi_weights_AWLOCK),
		.m_axi_ddr_awprot(m_axi_weights_AWPROT),
		.m_axi_ddr_awsize(m_axi_weights_AWSIZE),
		.m_axi_ddr_awready(m_axi_weights_AWREADY),
		.m_axi_ddr_awvalid(m_axi_weights_AWVALID),
		.m_axi_ddr_rdata(m_axi_weights_RDATA),
		.m_axi_ddr_rid(m_axi_weights_RID),
		.m_axi_ddr_rlast(m_axi_weights_RLAST),
		.m_axi_ddr_rresp(m_axi_weights_RRESP),
		.m_axi_ddr_rready(m_axi_weights_RREADY),
		.m_axi_ddr_rvalid(m_axi_weights_RVALID),
		.m_axi_ddr_wdata(m_axi_weights_WDATA),
		.m_axi_ddr_wlast(m_axi_weights_WLAST),
		.m_axi_ddr_wstrb(m_axi_weights_WSTRB),
		.m_axi_ddr_wready(m_axi_weights_WREADY),
		.m_axi_ddr_wvalid(m_axi_weights_WVALID),
		.m_axi_ddr_bid(m_axi_weights_BID),
		.m_axi_ddr_bresp(m_axi_weights_BRESP),
		.m_axi_ddr_bready(m_axi_weights_BREADY),
		.m_axi_ddr_bvalid(m_axi_weights_BVALID),

		.s_idx_tvalid(idx_vld), .s_idx_tready(idx_rdy), .s_idx_tdata(idx_dat),

		.axis_dma_tvalid, .axis_dma_tready, .axis_dma_tdata,
		.axis_dwc_tvalid, .axis_dwc_tready, .axis_dwc_tdata,

		.m_axis_tvalid(m_axis_output_tvalid), .m_axis_tready(m_axis_output_tready), .m_axis_tdata,

		.base_address(HAS_BASE_ADDRESS? base_address : '0)
	);
	assign	m_axis_output_tdata = m_axis_tdata[OWSIMD*WEIGHT_WIDTH-1:0];

`default_nettype wire
endmodule : fetch_weights_axi
