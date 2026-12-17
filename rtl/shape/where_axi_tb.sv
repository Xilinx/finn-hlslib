/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Lockstep testbench of where_axi against where.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Shapes: output 2x3x4 from a condition 2x1x4, x 1x3x4 and y 2x3x1 (PE = 2).
 *	Drives both with the same random stimulus (AXI-compliant: payloads hold
 *	while valid waits for ready) and random back-pressure and compares all
 *	outputs cycle by cycle.
 ***************************************************************************/

module where_axi_tb;
	localparam int unsigned  DATA_WIDTH = 8;
	localparam int unsigned  PE = 2;
	localparam int unsigned  CYCLES = 20000;
	localparam int unsigned  MIN_BEATS = 100;

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(8) @(posedge clk);
		rst <= 0;
	end

	// Stimulus and Outputs
	logic  s_axis_cond_tvalid;
	uwire  ref_s_axis_cond_tready, dut_s_axis_cond_tready;
	logic [PE-1:0]  s_axis_cond_tdata;
	logic  s_axis_x_tvalid;
	uwire  ref_s_axis_x_tready, dut_s_axis_x_tready;
	logic [PE*DATA_WIDTH-1:0]  s_axis_x_tdata;
	logic  s_axis_y_tvalid;
	uwire  ref_s_axis_y_tready, dut_s_axis_y_tready;
	logic [DATA_WIDTH-1:0]  s_axis_y_tdata;
	logic  m_axis_output_tready;
	uwire  ref_m_axis_output_tvalid, dut_m_axis_output_tvalid;
	uwire [PE*DATA_WIDTH-1:0]  ref_m_axis_output_tdata, dut_m_axis_output_tdata;

	// Reference: the core
	where #(.DATA_WIDTH(DATA_WIDTH), .PE(PE), .NDIMS(3), .OUT_SHAPE('{2, 3, 4}), .COND_SHAPE('{2, 1, 4}), .X_SHAPE('{1, 3, 4}), .Y_SHAPE('{2, 3, 1})) golden (
		.clk, .rst,
		.cvld(s_axis_cond_tvalid), .crdy(ref_s_axis_cond_tready),
		.cdat(s_axis_cond_tdata),
		.xvld(s_axis_x_tvalid), .xrdy(ref_s_axis_x_tready),
		.xdat(s_axis_x_tdata),
		.yvld(s_axis_y_tvalid), .yrdy(ref_s_axis_y_tready),
		.ydat(s_axis_y_tdata),
		.ovld(ref_m_axis_output_tvalid), .ordy(m_axis_output_tready),
		.odat(ref_m_axis_output_tdata)
	);

	// DUT: the canonical top
	where_axi #(.DATA_WIDTH(DATA_WIDTH), .PE(PE), .NDIMS(3), .OUT_SHAPE('{2, 3, 4}), .COND_SHAPE('{2, 1, 4}), .X_SHAPE('{1, 3, 4}), .Y_SHAPE('{2, 3, 1})) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.s_axis_cond_tvalid, .s_axis_cond_tready(dut_s_axis_cond_tready),
		.s_axis_cond_tdata,
		.s_axis_x_tvalid, .s_axis_x_tready(dut_s_axis_x_tready),
		.s_axis_x_tdata,
		.s_axis_y_tvalid, .s_axis_y_tready(dut_s_axis_y_tready),
		.s_axis_y_tdata,
		.m_axis_output_tvalid(dut_m_axis_output_tvalid), .m_axis_output_tready,
		.m_axis_output_tdata(dut_m_axis_output_tdata)
	);

	// Random Stimulus and Back-Pressure
	always_ff @(posedge clk) begin
		// s_axis_cond
		if(rst)  s_axis_cond_tvalid <= 0;
		else if(!s_axis_cond_tvalid || dut_s_axis_cond_tready) begin
			s_axis_cond_tvalid <= ($urandom()%4 < 3);
			foreach(s_axis_cond_tdata[j])  s_axis_cond_tdata[j] <= $urandom()%2;
		end
		// s_axis_x
		if(rst)  s_axis_x_tvalid <= 0;
		else if(!s_axis_x_tvalid || dut_s_axis_x_tready) begin
			s_axis_x_tvalid <= ($urandom()%4 < 3);
			foreach(s_axis_x_tdata[j])  s_axis_x_tdata[j] <= $urandom()%2;
		end
		// s_axis_y
		if(rst)  s_axis_y_tvalid <= 0;
		else if(!s_axis_y_tvalid || dut_s_axis_y_tready) begin
			s_axis_y_tvalid <= ($urandom()%4 < 3);
			foreach(s_axis_y_tdata[j])  s_axis_y_tdata[j] <= $urandom()%2;
		end
		if(rst)  m_axis_output_tready <= 0;
		else  m_axis_output_tready <= ($urandom()%4 < 3);
	end

	// Lockstep Comparison
	uwire [$bits({ref_s_axis_cond_tready, ref_s_axis_x_tready, ref_s_axis_y_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata})-1:0]  ref_out = {ref_s_axis_cond_tready, ref_s_axis_x_tready, ref_s_axis_y_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata};
	uwire [$bits(ref_out)-1:0]  dut_out = {dut_s_axis_cond_tready, dut_s_axis_x_tready, dut_s_axis_y_tready, dut_m_axis_output_tvalid, dut_m_axis_output_tdata};
	int unsigned  Errors = 0;
	int unsigned  Beats = 0;
	always_ff @(posedge clk) begin
		if(!rst) begin
			if(ref_out !== dut_out) begin
				if(Errors < 10)  $error("Mismatch: core %0h, top %0h", ref_out, dut_out);
				Errors <= Errors + 1;
			end
			Beats <= Beats + int'(dut_m_axis_output_tvalid && m_axis_output_tready);
		end
	end

	initial begin
		@(negedge rst);
		repeat(CYCLES) @(posedge clk);
		if((Errors == 0) && (Beats >= MIN_BEATS))  $display("RESULT PASS beats=%0d", Beats);
		else  $display("RESULT FAIL errors=%0d beats=%0d", Errors, Beats);
		$finish;
	end

endmodule : where_axi_tb
