/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Lockstep testbench of axilite_stream_axi against axilite_stream.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Configuration: 6-bit AXI-Lite addresses onto 4-bit word addresses of 20-bit values.
 *	Drives both with the same random stimulus (AXI-compliant: payloads hold
 *	while valid waits for ready) and random back-pressure and compares all
 *	outputs cycle by cycle.
 ***************************************************************************/

module axilite_stream_axi_tb;
	localparam int unsigned  ADDR_WIDTH = 6;
	localparam int unsigned  REQ_WIDTH = 32;
	localparam int unsigned  RSP_WIDTH = 24;
	localparam int unsigned  CYCLES = 20000;
	localparam int unsigned  MIN_BEATS = 50;

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(8) @(posedge clk);
		rst <= 0;
	end

	// Stimulus and Outputs
	logic  s_axilite_AWVALID;
	uwire  ref_s_axilite_AWREADY, dut_s_axilite_AWREADY;
	logic [ADDR_WIDTH-1:0]  s_axilite_AWADDR;
	logic [3-1:0]  s_axilite_AWPROT;
	logic  s_axilite_WVALID;
	uwire  ref_s_axilite_WREADY, dut_s_axilite_WREADY;
	logic [32-1:0]  s_axilite_WDATA;
	logic [32/8-1:0]  s_axilite_WSTRB;
	logic  s_axilite_BREADY;
	uwire  ref_s_axilite_BVALID, dut_s_axilite_BVALID;
	uwire [2-1:0]  ref_s_axilite_BRESP, dut_s_axilite_BRESP;
	logic  s_axilite_ARVALID;
	uwire  ref_s_axilite_ARREADY, dut_s_axilite_ARREADY;
	logic [ADDR_WIDTH-1:0]  s_axilite_ARADDR;
	logic [3-1:0]  s_axilite_ARPROT;
	logic  s_axilite_RREADY;
	uwire  ref_s_axilite_RVALID, dut_s_axilite_RVALID;
	uwire [32-1:0]  ref_s_axilite_RDATA, dut_s_axilite_RDATA;
	uwire [2-1:0]  ref_s_axilite_RRESP, dut_s_axilite_RRESP;
	logic  m_axis_req_tready;
	uwire  ref_m_axis_req_tvalid, dut_m_axis_req_tvalid;
	uwire [REQ_WIDTH-1:0]  ref_m_axis_req_tdata, dut_m_axis_req_tdata;
	logic  s_axis_rsp_tvalid;
	uwire  ref_s_axis_rsp_tready, dut_s_axis_rsp_tready;
	logic [RSP_WIDTH-1:0]  s_axis_rsp_tdata;

	// Reference: the core
	axilite_stream #(.ADDR_WIDTH(ADDR_WIDTH), .IP_DATA_WIDTH(20), .IP_ADDR_WIDTH(4)) golden (
		.aclk(clk), .aresetn(!rst),
		.s_axilite_AWVALID(s_axilite_AWVALID), .s_axilite_AWREADY(ref_s_axilite_AWREADY),
		.s_axilite_AWADDR(s_axilite_AWADDR),
		.s_axilite_AWPROT(s_axilite_AWPROT),
		.s_axilite_WVALID(s_axilite_WVALID), .s_axilite_WREADY(ref_s_axilite_WREADY),
		.s_axilite_WDATA(s_axilite_WDATA),
		.s_axilite_WSTRB(s_axilite_WSTRB),
		.s_axilite_BVALID(ref_s_axilite_BVALID), .s_axilite_BREADY(s_axilite_BREADY),
		.s_axilite_BRESP(ref_s_axilite_BRESP),
		.s_axilite_ARVALID(s_axilite_ARVALID), .s_axilite_ARREADY(ref_s_axilite_ARREADY),
		.s_axilite_ARADDR(s_axilite_ARADDR),
		.s_axilite_ARPROT(s_axilite_ARPROT),
		.s_axilite_RVALID(ref_s_axilite_RVALID), .s_axilite_RREADY(s_axilite_RREADY),
		.s_axilite_RDATA(ref_s_axilite_RDATA),
		.s_axilite_RRESP(ref_s_axilite_RRESP),
		.m_axis_req_tvalid(ref_m_axis_req_tvalid), .m_axis_req_tready(m_axis_req_tready),
		.m_axis_req_tdata(ref_m_axis_req_tdata),
		.s_axis_rsp_tvalid(s_axis_rsp_tvalid), .s_axis_rsp_tready(ref_s_axis_rsp_tready),
		.s_axis_rsp_tdata(s_axis_rsp_tdata)
	);

	// DUT: the canonical top
	axilite_stream_axi #(.ADDR_WIDTH(ADDR_WIDTH), .IP_DATA_WIDTH(20), .IP_ADDR_WIDTH(4)) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.s_axilite_AWVALID, .s_axilite_AWREADY(dut_s_axilite_AWREADY),
		.s_axilite_AWADDR,
		.s_axilite_AWPROT,
		.s_axilite_WVALID, .s_axilite_WREADY(dut_s_axilite_WREADY),
		.s_axilite_WDATA,
		.s_axilite_WSTRB,
		.s_axilite_BVALID(dut_s_axilite_BVALID), .s_axilite_BREADY,
		.s_axilite_BRESP(dut_s_axilite_BRESP),
		.s_axilite_ARVALID, .s_axilite_ARREADY(dut_s_axilite_ARREADY),
		.s_axilite_ARADDR,
		.s_axilite_ARPROT,
		.s_axilite_RVALID(dut_s_axilite_RVALID), .s_axilite_RREADY,
		.s_axilite_RDATA(dut_s_axilite_RDATA),
		.s_axilite_RRESP(dut_s_axilite_RRESP),
		.m_axis_req_tvalid(dut_m_axis_req_tvalid), .m_axis_req_tready,
		.m_axis_req_tdata(dut_m_axis_req_tdata),
		.s_axis_rsp_tvalid, .s_axis_rsp_tready(dut_s_axis_rsp_tready),
		.s_axis_rsp_tdata
	);

	// Random Stimulus and Back-Pressure
	always_ff @(posedge clk) begin
		// s_axilite
		if(rst)  s_axilite_AWVALID <= 0;
		else if(!s_axilite_AWVALID || dut_s_axilite_AWREADY) begin
			s_axilite_AWVALID <= ($urandom()%4 < 1);
			foreach(s_axilite_AWADDR[j])  s_axilite_AWADDR[j] <= $urandom()%2;
			foreach(s_axilite_AWPROT[j])  s_axilite_AWPROT[j] <= $urandom()%2;
		end
		// s_axilite
		if(rst)  s_axilite_WVALID <= 0;
		else if(!s_axilite_WVALID || dut_s_axilite_WREADY) begin
			s_axilite_WVALID <= ($urandom()%4 < 1);
			foreach(s_axilite_WDATA[j])  s_axilite_WDATA[j] <= $urandom()%2;
			foreach(s_axilite_WSTRB[j])  s_axilite_WSTRB[j] <= $urandom()%2;
		end
		if(rst)  s_axilite_BREADY <= 0;
		else  s_axilite_BREADY <= ($urandom()%4 < 3);
		// s_axilite
		if(rst)  s_axilite_ARVALID <= 0;
		else if(!s_axilite_ARVALID || dut_s_axilite_ARREADY) begin
			s_axilite_ARVALID <= ($urandom()%4 < 1);
			foreach(s_axilite_ARADDR[j])  s_axilite_ARADDR[j] <= $urandom()%2;
			foreach(s_axilite_ARPROT[j])  s_axilite_ARPROT[j] <= $urandom()%2;
		end
		if(rst)  s_axilite_RREADY <= 0;
		else  s_axilite_RREADY <= ($urandom()%4 < 3);
		if(rst)  m_axis_req_tready <= 0;
		else  m_axis_req_tready <= ($urandom()%4 < 3);
		// s_axis_rsp
		if(rst)  s_axis_rsp_tvalid <= 0;
		else if(!s_axis_rsp_tvalid || dut_s_axis_rsp_tready) begin
			s_axis_rsp_tvalid <= ($urandom()%4 < 1);
			foreach(s_axis_rsp_tdata[j])  s_axis_rsp_tdata[j] <= $urandom()%2;
		end
	end

	// Lockstep Comparison
	uwire [$bits({ref_s_axilite_AWREADY, ref_s_axilite_WREADY, ref_s_axilite_BVALID, ref_s_axilite_BRESP, ref_s_axilite_ARREADY, ref_s_axilite_RVALID, ref_s_axilite_RDATA, ref_s_axilite_RRESP, ref_m_axis_req_tvalid, ref_m_axis_req_tdata, ref_s_axis_rsp_tready})-1:0]  ref_out = {ref_s_axilite_AWREADY, ref_s_axilite_WREADY, ref_s_axilite_BVALID, ref_s_axilite_BRESP, ref_s_axilite_ARREADY, ref_s_axilite_RVALID, ref_s_axilite_RDATA, ref_s_axilite_RRESP, ref_m_axis_req_tvalid, ref_m_axis_req_tdata, ref_s_axis_rsp_tready};
	uwire [$bits(ref_out)-1:0]  dut_out = {dut_s_axilite_AWREADY, dut_s_axilite_WREADY, dut_s_axilite_BVALID, dut_s_axilite_BRESP, dut_s_axilite_ARREADY, dut_s_axilite_RVALID, dut_s_axilite_RDATA, dut_s_axilite_RRESP, dut_m_axis_req_tvalid, dut_m_axis_req_tdata, dut_s_axis_rsp_tready};
	int unsigned  Errors = 0;
	int unsigned  Beats = 0;
	always_ff @(posedge clk) begin
		if(!rst) begin
			if(ref_out !== dut_out) begin
				if(Errors < 10)  $error("Mismatch: core %0h, top %0h", ref_out, dut_out);
				Errors <= Errors + 1;
			end
			Beats <= Beats + int'(dut_s_axilite_BVALID && s_axilite_BREADY) + int'(dut_s_axilite_RVALID && s_axilite_RREADY) + int'(dut_m_axis_req_tvalid && m_axis_req_tready);
		end
	end

	initial begin
		@(negedge rst);
		repeat(CYCLES) @(posedge clk);
		if((Errors == 0) && (Beats >= MIN_BEATS))  $display("RESULT PASS beats=%0d", Beats);
		else  $display("RESULT FAIL errors=%0d beats=%0d", Errors, Beats);
		$finish;
	end

endmodule : axilite_stream_axi_tb
