/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Lockstep testbench of loop_control_axi against loop_control.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Configuration: 2 layers over frames of 8 elements; HAS_BASE_ADDRESS selects
 *	the base address the core sees (the top's input or zero).
 *	Drives both with the same random stimulus (AXI-compliant: payloads hold
 *	while valid waits for ready) and random back-pressure and compares all
 *	outputs cycle by cycle.
 ***************************************************************************/

module loop_control_axi_tb #(
	bit  HAS_BASE_ADDRESS = 1,
	bit  HIGH_OFFSET = 0,
	logic [63:0]  ADDRESS_OFFSET = HIGH_OFFSET? 64'h1_0000_1000 : 64'h1000
);
	localparam int unsigned  ILEN_BITS = 16;
	localparam int unsigned  OLEN_BITS = 16;
	localparam int unsigned  IDX_BITS = 16;
	localparam int unsigned  ADDR_BITS = 64;
	localparam int unsigned  DATA_BITS = 256;
	localparam int unsigned  CYCLES = 20000;
	localparam int unsigned  MIN_BEATS = 100;

	initial begin
		if(HIGH_OFFSET) begin
			assert(ADDRESS_OFFSET == 64'h1_0000_1000) else
				$fatal(1, "High-offset case must use the full 64-bit address.");
		end
	end

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(8) @(posedge clk);
		rst <= 0;
	end

	// Stimulus and Outputs
	logic  m_axis_core_in_tready;
	uwire  ref_m_axis_core_in_tvalid, dut_m_axis_core_in_tvalid;
	uwire [ILEN_BITS-1:0]  ref_m_axis_core_in_tdata, dut_m_axis_core_in_tdata;
	logic  m_axis_core_in_fw_idx_tready;
	uwire  ref_m_axis_core_in_fw_idx_tvalid, dut_m_axis_core_in_fw_idx_tvalid;
	uwire [IDX_BITS-1:0]  ref_m_axis_core_in_fw_idx_tdata, dut_m_axis_core_in_fw_idx_tdata;
	logic  s_axis_core_out_tvalid;
	uwire  ref_s_axis_core_out_tready, dut_s_axis_core_out_tready;
	logic [OLEN_BITS-1:0]  s_axis_core_out_tdata;
	logic  s_axis_core_out_fw_idx_tvalid;
	uwire  ref_s_axis_core_out_fw_idx_tready, dut_s_axis_core_out_fw_idx_tready;
	logic [IDX_BITS-1:0]  s_axis_core_out_fw_idx_tdata;
	logic  s_axis_input_tvalid;
	uwire  ref_s_axis_input_tready, dut_s_axis_input_tready;
	logic [ILEN_BITS-1:0]  s_axis_input_tdata;
	logic  m_axis_output_tready;
	uwire  ref_m_axis_output_tvalid, dut_m_axis_output_tvalid;
	uwire [OLEN_BITS-1:0]  ref_m_axis_output_tdata, dut_m_axis_output_tdata;
	logic [ADDR_BITS-1:0]  base_address;
	uwire [ADDR_BITS-1:0]  ref_m_axi_intermediate_frame_ARADDR, dut_m_axi_intermediate_frame_ARADDR;
	uwire [1:0]  ref_m_axi_intermediate_frame_ARBURST, dut_m_axi_intermediate_frame_ARBURST;
	uwire [3:0]  ref_m_axi_intermediate_frame_ARCACHE, dut_m_axi_intermediate_frame_ARCACHE;
	uwire [1:0]  ref_m_axi_intermediate_frame_ARID, dut_m_axi_intermediate_frame_ARID;
	uwire [7:0]  ref_m_axi_intermediate_frame_ARLEN, dut_m_axi_intermediate_frame_ARLEN;
	uwire  ref_m_axi_intermediate_frame_ARLOCK, dut_m_axi_intermediate_frame_ARLOCK;
	uwire [2:0]  ref_m_axi_intermediate_frame_ARPROT, dut_m_axi_intermediate_frame_ARPROT;
	uwire [2:0]  ref_m_axi_intermediate_frame_ARSIZE, dut_m_axi_intermediate_frame_ARSIZE;
	uwire  ref_m_axi_intermediate_frame_ARREADY, dut_m_axi_intermediate_frame_ARREADY;
	uwire  ref_m_axi_intermediate_frame_ARVALID, dut_m_axi_intermediate_frame_ARVALID;
	uwire [ADDR_BITS-1:0]  ref_m_axi_intermediate_frame_AWADDR, dut_m_axi_intermediate_frame_AWADDR;
	uwire [1:0]  ref_m_axi_intermediate_frame_AWBURST, dut_m_axi_intermediate_frame_AWBURST;
	uwire [3:0]  ref_m_axi_intermediate_frame_AWCACHE, dut_m_axi_intermediate_frame_AWCACHE;
	uwire [1:0]  ref_m_axi_intermediate_frame_AWID, dut_m_axi_intermediate_frame_AWID;
	uwire [7:0]  ref_m_axi_intermediate_frame_AWLEN, dut_m_axi_intermediate_frame_AWLEN;
	uwire  ref_m_axi_intermediate_frame_AWLOCK, dut_m_axi_intermediate_frame_AWLOCK;
	uwire [2:0]  ref_m_axi_intermediate_frame_AWPROT, dut_m_axi_intermediate_frame_AWPROT;
	uwire [2:0]  ref_m_axi_intermediate_frame_AWSIZE, dut_m_axi_intermediate_frame_AWSIZE;
	uwire  ref_m_axi_intermediate_frame_AWREADY, dut_m_axi_intermediate_frame_AWREADY;
	uwire  ref_m_axi_intermediate_frame_AWVALID, dut_m_axi_intermediate_frame_AWVALID;
	uwire [DATA_BITS-1:0]  ref_m_axi_intermediate_frame_RDATA, dut_m_axi_intermediate_frame_RDATA;
	uwire [1:0]  ref_m_axi_intermediate_frame_RID, dut_m_axi_intermediate_frame_RID;
	uwire  ref_m_axi_intermediate_frame_RLAST, dut_m_axi_intermediate_frame_RLAST;
	uwire [1:0]  ref_m_axi_intermediate_frame_RRESP, dut_m_axi_intermediate_frame_RRESP;
	uwire  ref_m_axi_intermediate_frame_RREADY, dut_m_axi_intermediate_frame_RREADY;
	uwire  ref_m_axi_intermediate_frame_RVALID, dut_m_axi_intermediate_frame_RVALID;
	uwire [DATA_BITS-1:0]  ref_m_axi_intermediate_frame_WDATA, dut_m_axi_intermediate_frame_WDATA;
	uwire  ref_m_axi_intermediate_frame_WLAST, dut_m_axi_intermediate_frame_WLAST;
	uwire [DATA_BITS/8-1:0]  ref_m_axi_intermediate_frame_WSTRB, dut_m_axi_intermediate_frame_WSTRB;
	uwire  ref_m_axi_intermediate_frame_WREADY, dut_m_axi_intermediate_frame_WREADY;
	uwire  ref_m_axi_intermediate_frame_WVALID, dut_m_axi_intermediate_frame_WVALID;
	uwire [1:0]  ref_m_axi_intermediate_frame_BID, dut_m_axi_intermediate_frame_BID;
	uwire [1:0]  ref_m_axi_intermediate_frame_BRESP, dut_m_axi_intermediate_frame_BRESP;
	uwire  ref_m_axi_intermediate_frame_BREADY, dut_m_axi_intermediate_frame_BREADY;
	uwire  ref_m_axi_intermediate_frame_BVALID, dut_m_axi_intermediate_frame_BVALID;
	logic [4:0]  MmRnd;

	// Reference: the core
	loop_control #(.FM_ELEMS(8), .N_LAYERS(2), .ELEM_BITS(8), .ILEN_BITS(ILEN_BITS), .OLEN_BITS(OLEN_BITS), .IDX_BITS(IDX_BITS), .ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS), .LEN_BITS(32), .N_OUTSTANDING_DMAS(4), .ADDRESS_OFFSET(ADDRESS_OFFSET)) golden (
		.aclk(clk), .aresetn(!rst),
		.m_axis_core_tvalid(ref_m_axis_core_in_tvalid), .m_axis_core_tready(m_axis_core_in_tready),
		.m_axis_core_tdata(ref_m_axis_core_in_tdata),
		.m_idx_tvalid(ref_m_axis_core_in_fw_idx_tvalid), .m_idx_tready(m_axis_core_in_fw_idx_tready),
		.m_idx_tdata(ref_m_axis_core_in_fw_idx_tdata),
		.s_axis_core_tvalid(s_axis_core_out_tvalid), .s_axis_core_tready(ref_s_axis_core_out_tready),
		.s_axis_core_tdata(s_axis_core_out_tdata),
		.s_idx_tvalid(s_axis_core_out_fw_idx_tvalid), .s_idx_tready(ref_s_axis_core_out_fw_idx_tready),
		.s_idx_tdata(s_axis_core_out_fw_idx_tdata),
		.s_axis_fs_tvalid(s_axis_input_tvalid), .s_axis_fs_tready(ref_s_axis_input_tready),
		.s_axis_fs_tdata(s_axis_input_tdata),
		.m_axis_se_tvalid(ref_m_axis_output_tvalid), .m_axis_se_tready(m_axis_output_tready),
		.m_axis_se_tdata(ref_m_axis_output_tdata),
		.base_address(HAS_BASE_ADDRESS? base_address : '0),
		.m_axi_intermediate_frame_araddr(ref_m_axi_intermediate_frame_ARADDR),
		.m_axi_intermediate_frame_arburst(ref_m_axi_intermediate_frame_ARBURST),
		.m_axi_intermediate_frame_arcache(ref_m_axi_intermediate_frame_ARCACHE),
		.m_axi_intermediate_frame_arid(ref_m_axi_intermediate_frame_ARID),
		.m_axi_intermediate_frame_arlen(ref_m_axi_intermediate_frame_ARLEN),
		.m_axi_intermediate_frame_arlock(ref_m_axi_intermediate_frame_ARLOCK),
		.m_axi_intermediate_frame_arprot(ref_m_axi_intermediate_frame_ARPROT),
		.m_axi_intermediate_frame_arsize(ref_m_axi_intermediate_frame_ARSIZE),
		.m_axi_intermediate_frame_arready(ref_m_axi_intermediate_frame_ARREADY),
		.m_axi_intermediate_frame_arvalid(ref_m_axi_intermediate_frame_ARVALID),
		.m_axi_intermediate_frame_awaddr(ref_m_axi_intermediate_frame_AWADDR),
		.m_axi_intermediate_frame_awburst(ref_m_axi_intermediate_frame_AWBURST),
		.m_axi_intermediate_frame_awcache(ref_m_axi_intermediate_frame_AWCACHE),
		.m_axi_intermediate_frame_awid(ref_m_axi_intermediate_frame_AWID),
		.m_axi_intermediate_frame_awlen(ref_m_axi_intermediate_frame_AWLEN),
		.m_axi_intermediate_frame_awlock(ref_m_axi_intermediate_frame_AWLOCK),
		.m_axi_intermediate_frame_awprot(ref_m_axi_intermediate_frame_AWPROT),
		.m_axi_intermediate_frame_awsize(ref_m_axi_intermediate_frame_AWSIZE),
		.m_axi_intermediate_frame_awready(ref_m_axi_intermediate_frame_AWREADY),
		.m_axi_intermediate_frame_awvalid(ref_m_axi_intermediate_frame_AWVALID),
		.m_axi_intermediate_frame_rdata(ref_m_axi_intermediate_frame_RDATA),
		.m_axi_intermediate_frame_rid(ref_m_axi_intermediate_frame_RID),
		.m_axi_intermediate_frame_rlast(ref_m_axi_intermediate_frame_RLAST),
		.m_axi_intermediate_frame_rresp(ref_m_axi_intermediate_frame_RRESP),
		.m_axi_intermediate_frame_rready(ref_m_axi_intermediate_frame_RREADY),
		.m_axi_intermediate_frame_rvalid(ref_m_axi_intermediate_frame_RVALID),
		.m_axi_intermediate_frame_wdata(ref_m_axi_intermediate_frame_WDATA),
		.m_axi_intermediate_frame_wlast(ref_m_axi_intermediate_frame_WLAST),
		.m_axi_intermediate_frame_wstrb(ref_m_axi_intermediate_frame_WSTRB),
		.m_axi_intermediate_frame_wready(ref_m_axi_intermediate_frame_WREADY),
		.m_axi_intermediate_frame_wvalid(ref_m_axi_intermediate_frame_WVALID),
		.m_axi_intermediate_frame_bid(ref_m_axi_intermediate_frame_BID),
		.m_axi_intermediate_frame_bresp(ref_m_axi_intermediate_frame_BRESP),
		.m_axi_intermediate_frame_bready(ref_m_axi_intermediate_frame_BREADY),
		.m_axi_intermediate_frame_bvalid(ref_m_axi_intermediate_frame_BVALID)
	);

	// DUT: the canonical top
	loop_control_axi #(.FM_ELEMS(8), .N_LAYERS(2), .ELEM_BITS(8), .ILEN_BITS(ILEN_BITS), .OLEN_BITS(OLEN_BITS), .IDX_BITS(IDX_BITS), .ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS), .LEN_BITS(32), .N_OUTSTANDING_DMAS(4), .ADDRESS_OFFSET(ADDRESS_OFFSET), .HAS_BASE_ADDRESS(HAS_BASE_ADDRESS)) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.m_axis_core_in_tvalid(dut_m_axis_core_in_tvalid), .m_axis_core_in_tready,
		.m_axis_core_in_tdata(dut_m_axis_core_in_tdata),
		.m_axis_core_in_fw_idx_tvalid(dut_m_axis_core_in_fw_idx_tvalid), .m_axis_core_in_fw_idx_tready,
		.m_axis_core_in_fw_idx_tdata(dut_m_axis_core_in_fw_idx_tdata),
		.s_axis_core_out_tvalid, .s_axis_core_out_tready(dut_s_axis_core_out_tready),
		.s_axis_core_out_tdata,
		.s_axis_core_out_fw_idx_tvalid, .s_axis_core_out_fw_idx_tready(dut_s_axis_core_out_fw_idx_tready),
		.s_axis_core_out_fw_idx_tdata,
		.s_axis_input_tvalid, .s_axis_input_tready(dut_s_axis_input_tready),
		.s_axis_input_tdata,
		.m_axis_output_tvalid(dut_m_axis_output_tvalid), .m_axis_output_tready,
		.m_axis_output_tdata(dut_m_axis_output_tdata),
		.base_address,
		.m_axi_intermediate_frame_ARADDR(dut_m_axi_intermediate_frame_ARADDR),
		.m_axi_intermediate_frame_ARBURST(dut_m_axi_intermediate_frame_ARBURST),
		.m_axi_intermediate_frame_ARCACHE(dut_m_axi_intermediate_frame_ARCACHE),
		.m_axi_intermediate_frame_ARID(dut_m_axi_intermediate_frame_ARID),
		.m_axi_intermediate_frame_ARLEN(dut_m_axi_intermediate_frame_ARLEN),
		.m_axi_intermediate_frame_ARLOCK(dut_m_axi_intermediate_frame_ARLOCK),
		.m_axi_intermediate_frame_ARPROT(dut_m_axi_intermediate_frame_ARPROT),
		.m_axi_intermediate_frame_ARSIZE(dut_m_axi_intermediate_frame_ARSIZE),
		.m_axi_intermediate_frame_ARREADY(dut_m_axi_intermediate_frame_ARREADY),
		.m_axi_intermediate_frame_ARVALID(dut_m_axi_intermediate_frame_ARVALID),
		.m_axi_intermediate_frame_AWADDR(dut_m_axi_intermediate_frame_AWADDR),
		.m_axi_intermediate_frame_AWBURST(dut_m_axi_intermediate_frame_AWBURST),
		.m_axi_intermediate_frame_AWCACHE(dut_m_axi_intermediate_frame_AWCACHE),
		.m_axi_intermediate_frame_AWID(dut_m_axi_intermediate_frame_AWID),
		.m_axi_intermediate_frame_AWLEN(dut_m_axi_intermediate_frame_AWLEN),
		.m_axi_intermediate_frame_AWLOCK(dut_m_axi_intermediate_frame_AWLOCK),
		.m_axi_intermediate_frame_AWPROT(dut_m_axi_intermediate_frame_AWPROT),
		.m_axi_intermediate_frame_AWSIZE(dut_m_axi_intermediate_frame_AWSIZE),
		.m_axi_intermediate_frame_AWREADY(dut_m_axi_intermediate_frame_AWREADY),
		.m_axi_intermediate_frame_AWVALID(dut_m_axi_intermediate_frame_AWVALID),
		.m_axi_intermediate_frame_RDATA(dut_m_axi_intermediate_frame_RDATA),
		.m_axi_intermediate_frame_RID(dut_m_axi_intermediate_frame_RID),
		.m_axi_intermediate_frame_RLAST(dut_m_axi_intermediate_frame_RLAST),
		.m_axi_intermediate_frame_RRESP(dut_m_axi_intermediate_frame_RRESP),
		.m_axi_intermediate_frame_RREADY(dut_m_axi_intermediate_frame_RREADY),
		.m_axi_intermediate_frame_RVALID(dut_m_axi_intermediate_frame_RVALID),
		.m_axi_intermediate_frame_WDATA(dut_m_axi_intermediate_frame_WDATA),
		.m_axi_intermediate_frame_WLAST(dut_m_axi_intermediate_frame_WLAST),
		.m_axi_intermediate_frame_WSTRB(dut_m_axi_intermediate_frame_WSTRB),
		.m_axi_intermediate_frame_WREADY(dut_m_axi_intermediate_frame_WREADY),
		.m_axi_intermediate_frame_WVALID(dut_m_axi_intermediate_frame_WVALID),
		.m_axi_intermediate_frame_BID(dut_m_axi_intermediate_frame_BID),
		.m_axi_intermediate_frame_BRESP(dut_m_axi_intermediate_frame_BRESP),
		.m_axi_intermediate_frame_BREADY(dut_m_axi_intermediate_frame_BREADY),
		.m_axi_intermediate_frame_BVALID(dut_m_axi_intermediate_frame_BVALID)
	);

	// Memory of the core
	axi_mm_sim #(.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS)) mem_ref (
		.clk, .rst, .rnd(MmRnd),
		.araddr(ref_m_axi_intermediate_frame_ARADDR), .arid(ref_m_axi_intermediate_frame_ARID), .arlen(ref_m_axi_intermediate_frame_ARLEN), .arready(ref_m_axi_intermediate_frame_ARREADY), .arvalid(ref_m_axi_intermediate_frame_ARVALID), .awaddr(ref_m_axi_intermediate_frame_AWADDR), .awid(ref_m_axi_intermediate_frame_AWID), .awlen(ref_m_axi_intermediate_frame_AWLEN), .awready(ref_m_axi_intermediate_frame_AWREADY), .awvalid(ref_m_axi_intermediate_frame_AWVALID), .rdata(ref_m_axi_intermediate_frame_RDATA), .rid(ref_m_axi_intermediate_frame_RID), .rlast(ref_m_axi_intermediate_frame_RLAST), .rresp(ref_m_axi_intermediate_frame_RRESP), .rready(ref_m_axi_intermediate_frame_RREADY), .rvalid(ref_m_axi_intermediate_frame_RVALID), .wdata(ref_m_axi_intermediate_frame_WDATA), .wlast(ref_m_axi_intermediate_frame_WLAST), .wstrb(ref_m_axi_intermediate_frame_WSTRB), .wready(ref_m_axi_intermediate_frame_WREADY), .wvalid(ref_m_axi_intermediate_frame_WVALID), .bid(ref_m_axi_intermediate_frame_BID), .bresp(ref_m_axi_intermediate_frame_BRESP), .bready(ref_m_axi_intermediate_frame_BREADY), .bvalid(ref_m_axi_intermediate_frame_BVALID)
	);

	// Memory of the top
	axi_mm_sim #(.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS)) mem_dut (
		.clk, .rst, .rnd(MmRnd),
		.araddr(dut_m_axi_intermediate_frame_ARADDR), .arid(dut_m_axi_intermediate_frame_ARID), .arlen(dut_m_axi_intermediate_frame_ARLEN), .arready(dut_m_axi_intermediate_frame_ARREADY), .arvalid(dut_m_axi_intermediate_frame_ARVALID), .awaddr(dut_m_axi_intermediate_frame_AWADDR), .awid(dut_m_axi_intermediate_frame_AWID), .awlen(dut_m_axi_intermediate_frame_AWLEN), .awready(dut_m_axi_intermediate_frame_AWREADY), .awvalid(dut_m_axi_intermediate_frame_AWVALID), .rdata(dut_m_axi_intermediate_frame_RDATA), .rid(dut_m_axi_intermediate_frame_RID), .rlast(dut_m_axi_intermediate_frame_RLAST), .rresp(dut_m_axi_intermediate_frame_RRESP), .rready(dut_m_axi_intermediate_frame_RREADY), .rvalid(dut_m_axi_intermediate_frame_RVALID), .wdata(dut_m_axi_intermediate_frame_WDATA), .wlast(dut_m_axi_intermediate_frame_WLAST), .wstrb(dut_m_axi_intermediate_frame_WSTRB), .wready(dut_m_axi_intermediate_frame_WREADY), .wvalid(dut_m_axi_intermediate_frame_WVALID), .bid(dut_m_axi_intermediate_frame_BID), .bresp(dut_m_axi_intermediate_frame_BRESP), .bready(dut_m_axi_intermediate_frame_BREADY), .bvalid(dut_m_axi_intermediate_frame_BVALID)
	);

	// Random Stimulus and Back-Pressure
	always_ff @(posedge clk) begin
		if(rst)  m_axis_core_in_tready <= 0;
		else  m_axis_core_in_tready <= ($urandom()%4 < 3);
		if(rst)  m_axis_core_in_fw_idx_tready <= 0;
		else  m_axis_core_in_fw_idx_tready <= ($urandom()%4 < 3);
		// s_axis_core_out
		if(rst)  s_axis_core_out_tvalid <= 0;
		else if(!s_axis_core_out_tvalid || dut_s_axis_core_out_tready) begin
			s_axis_core_out_tvalid <= ($urandom()%4 < 3);
			foreach(s_axis_core_out_tdata[j])  s_axis_core_out_tdata[j] <= $urandom()%2;
		end
		// s_axis_core_out_fw_idx
		if(rst)  s_axis_core_out_fw_idx_tvalid <= 0;
		else if(!s_axis_core_out_fw_idx_tvalid || dut_s_axis_core_out_fw_idx_tready) begin
			s_axis_core_out_fw_idx_tvalid <= ($urandom()%4 < 3);
			s_axis_core_out_fw_idx_tdata <= $urandom()%2;
		end
		// s_axis_input
		if(rst)  s_axis_input_tvalid <= 0;
		else if(!s_axis_input_tvalid || dut_s_axis_input_tready) begin
			s_axis_input_tvalid <= ($urandom()%4 < 3);
			foreach(s_axis_input_tdata[j])  s_axis_input_tdata[j] <= $urandom()%2;
		end
		if(rst)  m_axis_output_tready <= 0;
		else  m_axis_output_tready <= ($urandom()%4 < 3);
		if(rst) begin
			if(HIGH_OFFSET)  base_address <= 64'h2_ffff_f800;
			else  foreach(base_address[j])  base_address[j] <= $urandom()%2;
		end
		foreach(MmRnd[j])  MmRnd[j] <= ($urandom()%4 != 0);
	end

	// Lockstep Comparison
	uwire [$bits({ref_m_axis_core_in_tvalid, ref_m_axis_core_in_tdata, ref_m_axis_core_in_fw_idx_tvalid, ref_m_axis_core_in_fw_idx_tdata, ref_s_axis_core_out_tready, ref_s_axis_core_out_fw_idx_tready, ref_s_axis_input_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata, ref_m_axi_intermediate_frame_ARADDR, ref_m_axi_intermediate_frame_ARBURST, ref_m_axi_intermediate_frame_ARCACHE, ref_m_axi_intermediate_frame_ARID, ref_m_axi_intermediate_frame_ARLEN, ref_m_axi_intermediate_frame_ARLOCK, ref_m_axi_intermediate_frame_ARPROT, ref_m_axi_intermediate_frame_ARSIZE, ref_m_axi_intermediate_frame_ARVALID, ref_m_axi_intermediate_frame_AWADDR, ref_m_axi_intermediate_frame_AWBURST, ref_m_axi_intermediate_frame_AWCACHE, ref_m_axi_intermediate_frame_AWID, ref_m_axi_intermediate_frame_AWLEN, ref_m_axi_intermediate_frame_AWLOCK, ref_m_axi_intermediate_frame_AWPROT, ref_m_axi_intermediate_frame_AWSIZE, ref_m_axi_intermediate_frame_AWVALID, ref_m_axi_intermediate_frame_RREADY, ref_m_axi_intermediate_frame_WDATA, ref_m_axi_intermediate_frame_WLAST, ref_m_axi_intermediate_frame_WSTRB, ref_m_axi_intermediate_frame_WVALID, ref_m_axi_intermediate_frame_BREADY})-1:0]  ref_out = {ref_m_axis_core_in_tvalid, ref_m_axis_core_in_tdata, ref_m_axis_core_in_fw_idx_tvalid, ref_m_axis_core_in_fw_idx_tdata, ref_s_axis_core_out_tready, ref_s_axis_core_out_fw_idx_tready, ref_s_axis_input_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata, ref_m_axi_intermediate_frame_ARADDR, ref_m_axi_intermediate_frame_ARBURST, ref_m_axi_intermediate_frame_ARCACHE, ref_m_axi_intermediate_frame_ARID, ref_m_axi_intermediate_frame_ARLEN, ref_m_axi_intermediate_frame_ARLOCK, ref_m_axi_intermediate_frame_ARPROT, ref_m_axi_intermediate_frame_ARSIZE, ref_m_axi_intermediate_frame_ARVALID, ref_m_axi_intermediate_frame_AWADDR, ref_m_axi_intermediate_frame_AWBURST, ref_m_axi_intermediate_frame_AWCACHE, ref_m_axi_intermediate_frame_AWID, ref_m_axi_intermediate_frame_AWLEN, ref_m_axi_intermediate_frame_AWLOCK, ref_m_axi_intermediate_frame_AWPROT, ref_m_axi_intermediate_frame_AWSIZE, ref_m_axi_intermediate_frame_AWVALID, ref_m_axi_intermediate_frame_RREADY, ref_m_axi_intermediate_frame_WDATA, ref_m_axi_intermediate_frame_WLAST, ref_m_axi_intermediate_frame_WSTRB, ref_m_axi_intermediate_frame_WVALID, ref_m_axi_intermediate_frame_BREADY};
	uwire [$bits(ref_out)-1:0]  dut_out = {dut_m_axis_core_in_tvalid, dut_m_axis_core_in_tdata, dut_m_axis_core_in_fw_idx_tvalid, dut_m_axis_core_in_fw_idx_tdata, dut_s_axis_core_out_tready, dut_s_axis_core_out_fw_idx_tready, dut_s_axis_input_tready, dut_m_axis_output_tvalid, dut_m_axis_output_tdata, dut_m_axi_intermediate_frame_ARADDR, dut_m_axi_intermediate_frame_ARBURST, dut_m_axi_intermediate_frame_ARCACHE, dut_m_axi_intermediate_frame_ARID, dut_m_axi_intermediate_frame_ARLEN, dut_m_axi_intermediate_frame_ARLOCK, dut_m_axi_intermediate_frame_ARPROT, dut_m_axi_intermediate_frame_ARSIZE, dut_m_axi_intermediate_frame_ARVALID, dut_m_axi_intermediate_frame_AWADDR, dut_m_axi_intermediate_frame_AWBURST, dut_m_axi_intermediate_frame_AWCACHE, dut_m_axi_intermediate_frame_AWID, dut_m_axi_intermediate_frame_AWLEN, dut_m_axi_intermediate_frame_AWLOCK, dut_m_axi_intermediate_frame_AWPROT, dut_m_axi_intermediate_frame_AWSIZE, dut_m_axi_intermediate_frame_AWVALID, dut_m_axi_intermediate_frame_RREADY, dut_m_axi_intermediate_frame_WDATA, dut_m_axi_intermediate_frame_WLAST, dut_m_axi_intermediate_frame_WSTRB, dut_m_axi_intermediate_frame_WVALID, dut_m_axi_intermediate_frame_BREADY};
	int unsigned  Errors = 0;
	int unsigned  Beats = 0;
	int unsigned  Reads = 0;
	int unsigned  Writes = 0;
	int unsigned  ComparedCycles = 0;
	int unsigned  AddressChecks = 0;
	always_ff @(posedge clk) begin
		if(!rst) begin
			ComparedCycles <= ComparedCycles + 1;
			// Eight 8-bit elements occupy one 32-byte DMA beat. Four slots
			// rotate in order; this oracle uses only accepted bus transactions.
			begin
				automatic logic [ADDR_BITS-1:0]  base = HAS_BASE_ADDRESS? base_address : '0;
				if(dut_m_axi_intermediate_frame_ARVALID && dut_m_axi_intermediate_frame_ARREADY) begin
					assert(dut.m_axi_intermediate_frame_ARADDR === base + ADDRESS_OFFSET + 64'(32*(Reads%4))) else
						$fatal(1, "Read address #%0d is %0h instead of %0h.", Reads, dut.m_axi_intermediate_frame_ARADDR, base + ADDRESS_OFFSET + 64'(32*(Reads%4)));
				end
				if(dut_m_axi_intermediate_frame_AWVALID && dut_m_axi_intermediate_frame_AWREADY) begin
					assert(dut.m_axi_intermediate_frame_AWADDR === base + ADDRESS_OFFSET + 64'(32*(Writes%4))) else
						$fatal(1, "Write address #%0d is %0h instead of %0h.", Writes, dut.m_axi_intermediate_frame_AWADDR, base + ADDRESS_OFFSET + 64'(32*(Writes%4)));
				end
				AddressChecks <= AddressChecks + int'(dut_m_axi_intermediate_frame_ARVALID && dut_m_axi_intermediate_frame_ARREADY) + int'(dut_m_axi_intermediate_frame_AWVALID && dut_m_axi_intermediate_frame_AWREADY);
			end
			if(ref_out !== dut_out) begin
				if(Errors < 10)  $error("Mismatch: core %0h, top %0h", ref_out, dut_out);
				Errors <= Errors + 1;
			end
			Beats <= Beats + int'(dut_m_axis_core_in_tvalid && m_axis_core_in_tready) + int'(dut_m_axis_core_in_fw_idx_tvalid && m_axis_core_in_fw_idx_tready) + int'(dut_m_axis_output_tvalid && m_axis_output_tready);
			Reads <= Reads + int'(dut_m_axi_intermediate_frame_ARVALID && dut_m_axi_intermediate_frame_ARREADY);
			Writes <= Writes + int'(dut_m_axi_intermediate_frame_AWVALID && dut_m_axi_intermediate_frame_AWREADY);
		end
	end

	initial begin
		@(negedge rst);
		repeat(CYCLES) @(posedge clk);
		@(negedge clk);
		if((Errors == 0) && (Beats >= MIN_BEATS) && (Reads > 0) && (Writes > 0) && (ComparedCycles == CYCLES) && (AddressChecks == Reads + Writes))  $display("RESULT PASS top=loop_control_axi_tb stage=sim has_base=%0d base=%0h high_offset=%0d offset=%0h cycles=%0d beats=%0d reads=%0d writes=%0d address_checks=%0d", HAS_BASE_ADDRESS, base_address, HIGH_OFFSET, ADDRESS_OFFSET, ComparedCycles, Beats, Reads, Writes, AddressChecks);
		else  $display("RESULT FAIL errors=%0d beats=%0d reads=%0d writes=%0d", Errors, Beats, Reads, Writes);
		$finish;
	end

endmodule : loop_control_axi_tb
