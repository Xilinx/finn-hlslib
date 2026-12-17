/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of loop_control (MLO loop shell).
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Port renaming, reset conversion and the base-address selection of
 *	FINN's loop_control_wrapper: HAS_BASE_ADDRESS replaces its
 *	`HAS_BASE_ADDRESS define. Without it, the base_address input is
 *	ignored and loop_control sees a zero base address.
 *	FINN interfaces: m_axi_intermediate_frame, m_axis_core_in,
 *	m_axis_core_in_fw_idx, s_axis_core_out, s_axis_core_out_fw_idx by the
 *	same names; in0_V -> s_axis_input, out0_V -> m_axis_output;
 *	base_address is a side-band input (FINN ap_none). The wrapper's
 *	INPUT_ELEMS is FM_ELEMS; its unused N_MAX_LAYERS is gone.
 ***************************************************************************/

module loop_control_axi #(
	int unsigned  FM_ELEMS,	// number of elements in the global input/output frames
	int unsigned  N_LAYERS,
	int unsigned  ELEM_BITS,
	int unsigned  ILEN_BITS,	// core input stream width
	int unsigned  OLEN_BITS,	// core output stream width

	int unsigned  IDX_BITS  = 16,
	int unsigned  ADDR_BITS = 64,
	int unsigned  DATA_BITS,
	int unsigned  LEN_BITS  = 32,
	int unsigned  N_OUTSTANDING_DMAS,

	bit [ADDR_BITS-1:0]  ADDRESS_OFFSET = 0,	// added to the base address
	bit  HAS_BASE_ADDRESS = 0	// use the base_address input, else a zero base
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Intermediate Frames in External Memory
	output	logic [ADDR_BITS-1:0]  m_axi_intermediate_frame_ARADDR,
	output	logic [1:0]  m_axi_intermediate_frame_ARBURST,
	output	logic [3:0]  m_axi_intermediate_frame_ARCACHE,
	output	logic [1:0]  m_axi_intermediate_frame_ARID,
	output	logic [7:0]  m_axi_intermediate_frame_ARLEN,
	output	logic  m_axi_intermediate_frame_ARLOCK,
	output	logic [2:0]  m_axi_intermediate_frame_ARPROT,
	output	logic [2:0]  m_axi_intermediate_frame_ARSIZE,
	input	logic  m_axi_intermediate_frame_ARREADY,
	output	logic  m_axi_intermediate_frame_ARVALID,
	output	logic [ADDR_BITS-1:0]  m_axi_intermediate_frame_AWADDR,
	output	logic [1:0]  m_axi_intermediate_frame_AWBURST,
	output	logic [3:0]  m_axi_intermediate_frame_AWCACHE,
	output	logic [1:0]  m_axi_intermediate_frame_AWID,
	output	logic [7:0]  m_axi_intermediate_frame_AWLEN,
	output	logic  m_axi_intermediate_frame_AWLOCK,
	output	logic [2:0]  m_axi_intermediate_frame_AWPROT,
	output	logic [2:0]  m_axi_intermediate_frame_AWSIZE,
	input	logic  m_axi_intermediate_frame_AWREADY,
	output	logic  m_axi_intermediate_frame_AWVALID,
	input	logic [DATA_BITS-1:0]  m_axi_intermediate_frame_RDATA,
	input	logic [1:0]  m_axi_intermediate_frame_RID,
	input	logic  m_axi_intermediate_frame_RLAST,
	input	logic [1:0]  m_axi_intermediate_frame_RRESP,
	output	logic  m_axi_intermediate_frame_RREADY,
	input	logic  m_axi_intermediate_frame_RVALID,
	output	logic [DATA_BITS-1:0]  m_axi_intermediate_frame_WDATA,
	output	logic  m_axi_intermediate_frame_WLAST,
	output	logic [DATA_BITS/8-1:0]  m_axi_intermediate_frame_WSTRB,
	input	logic  m_axi_intermediate_frame_WREADY,
	output	logic  m_axi_intermediate_frame_WVALID,
	input	logic [1:0]  m_axi_intermediate_frame_BID,
	input	logic [1:0]  m_axi_intermediate_frame_BRESP,
	output	logic  m_axi_intermediate_frame_BREADY,
	input	logic  m_axi_intermediate_frame_BVALID,

	// Core Input and its Layer Index
	output	logic [ILEN_BITS-1:0]  m_axis_core_in_tdata,
	output	logic  m_axis_core_in_tvalid,
	input	logic  m_axis_core_in_tready,

	output	logic [IDX_BITS-1:0]  m_axis_core_in_fw_idx_tdata,
	output	logic  m_axis_core_in_fw_idx_tvalid,
	input	logic  m_axis_core_in_fw_idx_tready,

	// Core Output and its Layer Index
	input	logic [OLEN_BITS-1:0]  s_axis_core_out_tdata,
	input	logic  s_axis_core_out_tvalid,
	output	logic  s_axis_core_out_tready,

	input	logic [IDX_BITS-1:0]  s_axis_core_out_fw_idx_tdata,
	input	logic  s_axis_core_out_fw_idx_tvalid,
	output	logic  s_axis_core_out_fw_idx_tready,

	// Activations: Global Input and Output
	input	logic [ILEN_BITS-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	output	logic [OLEN_BITS-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready,

	// Side-band: base address of the intermediate frames (HAS_BASE_ADDRESS)
	input	logic [ADDR_BITS-1:0]  base_address
);
`default_nettype none

	loop_control #(
		.N_LAYERS(N_LAYERS), .FM_ELEMS(FM_ELEMS),
		.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS), .N_OUTSTANDING_DMAS(N_OUTSTANDING_DMAS),
		.LEN_BITS(LEN_BITS), .IDX_BITS(IDX_BITS), .ELEM_BITS(ELEM_BITS),
		.ILEN_BITS(ILEN_BITS), .OLEN_BITS(OLEN_BITS),
		.ADDRESS_OFFSET(ADDRESS_OFFSET)
	) core (
		.aclk(ap_clk), .aresetn(ap_rst_n),

		.m_axi_intermediate_frame_araddr(m_axi_intermediate_frame_ARADDR),
		.m_axi_intermediate_frame_arburst(m_axi_intermediate_frame_ARBURST),
		.m_axi_intermediate_frame_arcache(m_axi_intermediate_frame_ARCACHE),
		.m_axi_intermediate_frame_arid(m_axi_intermediate_frame_ARID),
		.m_axi_intermediate_frame_arlen(m_axi_intermediate_frame_ARLEN),
		.m_axi_intermediate_frame_arlock(m_axi_intermediate_frame_ARLOCK),
		.m_axi_intermediate_frame_arprot(m_axi_intermediate_frame_ARPROT),
		.m_axi_intermediate_frame_arsize(m_axi_intermediate_frame_ARSIZE),
		.m_axi_intermediate_frame_arready(m_axi_intermediate_frame_ARREADY),
		.m_axi_intermediate_frame_arvalid(m_axi_intermediate_frame_ARVALID),
		.m_axi_intermediate_frame_awaddr(m_axi_intermediate_frame_AWADDR),
		.m_axi_intermediate_frame_awburst(m_axi_intermediate_frame_AWBURST),
		.m_axi_intermediate_frame_awcache(m_axi_intermediate_frame_AWCACHE),
		.m_axi_intermediate_frame_awid(m_axi_intermediate_frame_AWID),
		.m_axi_intermediate_frame_awlen(m_axi_intermediate_frame_AWLEN),
		.m_axi_intermediate_frame_awlock(m_axi_intermediate_frame_AWLOCK),
		.m_axi_intermediate_frame_awprot(m_axi_intermediate_frame_AWPROT),
		.m_axi_intermediate_frame_awsize(m_axi_intermediate_frame_AWSIZE),
		.m_axi_intermediate_frame_awready(m_axi_intermediate_frame_AWREADY),
		.m_axi_intermediate_frame_awvalid(m_axi_intermediate_frame_AWVALID),
		.m_axi_intermediate_frame_rdata(m_axi_intermediate_frame_RDATA),
		.m_axi_intermediate_frame_rid(m_axi_intermediate_frame_RID),
		.m_axi_intermediate_frame_rlast(m_axi_intermediate_frame_RLAST),
		.m_axi_intermediate_frame_rresp(m_axi_intermediate_frame_RRESP),
		.m_axi_intermediate_frame_rready(m_axi_intermediate_frame_RREADY),
		.m_axi_intermediate_frame_rvalid(m_axi_intermediate_frame_RVALID),
		.m_axi_intermediate_frame_wdata(m_axi_intermediate_frame_WDATA),
		.m_axi_intermediate_frame_wlast(m_axi_intermediate_frame_WLAST),
		.m_axi_intermediate_frame_wstrb(m_axi_intermediate_frame_WSTRB),
		.m_axi_intermediate_frame_wready(m_axi_intermediate_frame_WREADY),
		.m_axi_intermediate_frame_wvalid(m_axi_intermediate_frame_WVALID),
		.m_axi_intermediate_frame_bid(m_axi_intermediate_frame_BID),
		.m_axi_intermediate_frame_bresp(m_axi_intermediate_frame_BRESP),
		.m_axi_intermediate_frame_bready(m_axi_intermediate_frame_BREADY),
		.m_axi_intermediate_frame_bvalid(m_axi_intermediate_frame_BVALID),

		.m_axis_core_tdata(m_axis_core_in_tdata), .m_axis_core_tvalid(m_axis_core_in_tvalid), .m_axis_core_tready(m_axis_core_in_tready),
		.s_axis_core_tdata(s_axis_core_out_tdata), .s_axis_core_tvalid(s_axis_core_out_tvalid), .s_axis_core_tready(s_axis_core_out_tready),
		.m_idx_tdata(m_axis_core_in_fw_idx_tdata), .m_idx_tvalid(m_axis_core_in_fw_idx_tvalid), .m_idx_tready(m_axis_core_in_fw_idx_tready),
		.s_idx_tdata(s_axis_core_out_fw_idx_tdata), .s_idx_tvalid(s_axis_core_out_fw_idx_tvalid), .s_idx_tready(s_axis_core_out_fw_idx_tready),

		.s_axis_fs_tdata(s_axis_input_tdata), .s_axis_fs_tvalid(s_axis_input_tvalid), .s_axis_fs_tready(s_axis_input_tready),
		.m_axis_se_tdata(m_axis_output_tdata), .m_axis_se_tvalid(m_axis_output_tvalid), .m_axis_se_tready(m_axis_output_tready),

		.base_address(HAS_BASE_ADDRESS? base_address : '0)
	);

`default_nettype wire
endmodule : loop_control_axi
