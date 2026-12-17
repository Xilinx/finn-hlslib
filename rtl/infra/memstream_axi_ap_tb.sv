/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Lockstep testbench of memstream_axi_ap against memstream_axi.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Configuration: 2 sets of 16 words of 20 bits, written at random over AXI-Lite.
 *	Drives both with the same random stimulus (AXI-compliant: payloads hold
 *	while valid waits for ready) and random back-pressure and compares all
 *	outputs cycle by cycle.
 ***************************************************************************/

module memstream_axi_ap_tb;
	localparam int unsigned  AXILITE_ADDR_WIDTH = 7;
	localparam int unsigned  CYCLES = 20000;
	localparam int unsigned  MIN_BEATS = 100;

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  clk2x = 1;
	always #2.5ns clk2x = !clk2x;
	logic  rst = 1;
	initial begin
		repeat(8) @(posedge clk);
		rst <= 0;
	end

	// Stimulus and Outputs
	logic  s_axilite_AWVALID;
	uwire  ref_s_axilite_AWREADY, dut_s_axilite_AWREADY;
	logic [AXILITE_ADDR_WIDTH-1:0]  s_axilite_AWADDR;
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
	logic [AXILITE_ADDR_WIDTH-1:0]  s_axilite_ARADDR;
	logic [3-1:0]  s_axilite_ARPROT;
	logic  s_axilite_RREADY;
	uwire  ref_s_axilite_RVALID, dut_s_axilite_RVALID;
	uwire [32-1:0]  ref_s_axilite_RDATA, dut_s_axilite_RDATA;
	uwire [2-1:0]  ref_s_axilite_RRESP, dut_s_axilite_RRESP;
	logic  s_axis_set_tvalid;
	uwire  ref_s_axis_set_tready, dut_s_axis_set_tready;
	logic [8-1:0]  s_axis_set_tdata;
	logic  m_axis_output_tready;
	uwire  ref_m_axis_output_tvalid, dut_m_axis_output_tvalid;
	uwire [24-1:0]  ref_m_axis_output_tdata, dut_m_axis_output_tdata;

	// Reference: the core
	memstream_axi #(.SETS(2), .DEPTH(16), .WIDTH(20)) golden (
		.clk, .clk2x, .rst,
		.awvalid(s_axilite_AWVALID), .awready(ref_s_axilite_AWREADY),
		.awaddr(s_axilite_AWADDR),
		.awprot(s_axilite_AWPROT),
		.wvalid(s_axilite_WVALID), .wready(ref_s_axilite_WREADY),
		.wdata(s_axilite_WDATA),
		.wstrb(s_axilite_WSTRB),
		.bvalid(ref_s_axilite_BVALID), .bready(s_axilite_BREADY),
		.bresp(ref_s_axilite_BRESP),
		.arvalid(s_axilite_ARVALID), .arready(ref_s_axilite_ARREADY),
		.araddr(s_axilite_ARADDR),
		.arprot(s_axilite_ARPROT),
		.rvalid(ref_s_axilite_RVALID), .rready(s_axilite_RREADY),
		.rdata(ref_s_axilite_RDATA),
		.rresp(ref_s_axilite_RRESP),
		.s_axis_0_tvalid(s_axis_set_tvalid), .s_axis_0_tready(ref_s_axis_set_tready),
		.s_axis_0_tdata(s_axis_set_tdata),
		.m_axis_0_tvalid(ref_m_axis_output_tvalid), .m_axis_0_tready(m_axis_output_tready),
		.m_axis_0_tdata(ref_m_axis_output_tdata)
	);

	// DUT: the canonical top
	memstream_axi_ap #(.SETS(2), .DEPTH(16), .WIDTH(20)) dut (
		.ap_clk(clk), .ap_clk2x(clk2x), .ap_rst_n(!rst),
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
		.s_axis_set_tvalid, .s_axis_set_tready(dut_s_axis_set_tready),
		.s_axis_set_tdata,
		.m_axis_output_tvalid(dut_m_axis_output_tvalid), .m_axis_output_tready,
		.m_axis_output_tdata(dut_m_axis_output_tdata)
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
		// s_axis_set
		if(rst)  s_axis_set_tvalid <= 0;
		else if(!s_axis_set_tvalid || dut_s_axis_set_tready) begin
			s_axis_set_tvalid <= ($urandom()%4 < 3);
			foreach(s_axis_set_tdata[j])  s_axis_set_tdata[j] <= $urandom()%2;
		end
		if(rst)  m_axis_output_tready <= 0;
		else  m_axis_output_tready <= ($urandom()%4 < 3);
	end

	// Lockstep Comparison
	uwire [$bits({ref_s_axilite_AWREADY, ref_s_axilite_WREADY, ref_s_axilite_BVALID, ref_s_axilite_BRESP, ref_s_axilite_ARREADY, ref_s_axilite_RVALID, ref_s_axilite_RDATA, ref_s_axilite_RRESP, ref_s_axis_set_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata})-1:0]  ref_out = {ref_s_axilite_AWREADY, ref_s_axilite_WREADY, ref_s_axilite_BVALID, ref_s_axilite_BRESP, ref_s_axilite_ARREADY, ref_s_axilite_RVALID, ref_s_axilite_RDATA, ref_s_axilite_RRESP, ref_s_axis_set_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata};
	uwire [$bits(ref_out)-1:0]  dut_out = {dut_s_axilite_AWREADY, dut_s_axilite_WREADY, dut_s_axilite_BVALID, dut_s_axilite_BRESP, dut_s_axilite_ARREADY, dut_s_axilite_RVALID, dut_s_axilite_RDATA, dut_s_axilite_RRESP, dut_s_axis_set_tready, dut_m_axis_output_tvalid, dut_m_axis_output_tdata};
	int unsigned  Errors = 0;
	int unsigned  Beats = 0;
	always_ff @(posedge clk) begin
		if(!rst) begin
			if(ref_out !== dut_out) begin
				if(Errors < 10)  $error("Mismatch: core %0h, top %0h", ref_out, dut_out);
				Errors <= Errors + 1;
			end
			Beats <= Beats + int'(dut_s_axilite_BVALID && s_axilite_BREADY) + int'(dut_s_axilite_RVALID && s_axilite_RREADY) + int'(dut_m_axis_output_tvalid && m_axis_output_tready);
		end
	end

	initial begin
		@(negedge rst);
		repeat(CYCLES) @(posedge clk);
		if((Errors == 0) && (Beats >= MIN_BEATS))  $display("RESULT PASS beats=%0d", Beats);
		else  $display("RESULT FAIL errors=%0d beats=%0d", Errors, Beats);
		$finish;
	end

endmodule : memstream_axi_ap_tb
