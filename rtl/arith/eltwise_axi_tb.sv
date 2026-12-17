/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Lockstep testbench of eltwise_axi against eltwise.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Operation: FP32 a - b, b broadcast by a replay nest (PE = 2).
 *	Drives both with the same random stimulus (AXI-compliant: payloads hold
 *	while valid waits for ready) and random back-pressure and compares all
 *	outputs cycle by cycle.
 ***************************************************************************/

module eltwise_axi_tb;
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
	logic  s_axis_in0_tvalid;
	uwire  ref_s_axis_in0_tready, dut_s_axis_in0_tready;
	logic [PE*32-1:0]  s_axis_in0_tdata;
	logic  s_axis_in1_tvalid;
	uwire  ref_s_axis_in1_tready, dut_s_axis_in1_tready;
	logic [PE*32-1:0]  s_axis_in1_tdata;
	logic  m_axis_output_tready;
	uwire  ref_m_axis_output_tvalid, dut_m_axis_output_tvalid;
	uwire [PE*32-1:0]  ref_m_axis_output_tdata, dut_m_axis_output_tdata;

	// Reference: the core
	eltwise #(.OP("SUB"), .PE(PE), .B_SCALE(0.5), .A_FLOAT(1), .B_FLOAT(1), .B_REP_D(2), .B_REP_DIMS({32'd3, 32'd2}), .B_REP_COEFS({32'd0, 32'd1})) golden (
		.clk, .rst,
		.avld(s_axis_in0_tvalid), .ardy(ref_s_axis_in0_tready),
		.adat(s_axis_in0_tdata),
		.bvld(s_axis_in1_tvalid), .brdy(ref_s_axis_in1_tready),
		.bdat(s_axis_in1_tdata),
		.ovld(ref_m_axis_output_tvalid), .ordy(m_axis_output_tready),
		.odat(ref_m_axis_output_tdata)
	);

	// DUT: the canonical top
	eltwise_axi #(.OP("SUB"), .PE(PE), .B_SCALE(0.5), .A_FLOAT(1), .B_FLOAT(1), .B_REP_D(2), .B_REP_DIMS({32'd3, 32'd2}), .B_REP_COEFS({32'd0, 32'd1})) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.s_axis_in0_tvalid, .s_axis_in0_tready(dut_s_axis_in0_tready),
		.s_axis_in0_tdata,
		.s_axis_in1_tvalid, .s_axis_in1_tready(dut_s_axis_in1_tready),
		.s_axis_in1_tdata,
		.m_axis_output_tvalid(dut_m_axis_output_tvalid), .m_axis_output_tready,
		.m_axis_output_tdata(dut_m_axis_output_tdata)
	);

	// Random Stimulus and Back-Pressure
	always_ff @(posedge clk) begin
		// s_axis_in0
		if(rst)  s_axis_in0_tvalid <= 0;
		else if(!s_axis_in0_tvalid || dut_s_axis_in0_tready) begin
			s_axis_in0_tvalid <= ($urandom()%4 < 3);
			for(int unsigned  j = 0; j < $bits(s_axis_in0_tdata)/32; j++)  s_axis_in0_tdata[32*j +: 32] <= $shortrealtobits((8.0)*($urandom()/4294967295.0 - 0.5));
		end
		// s_axis_in1
		if(rst)  s_axis_in1_tvalid <= 0;
		else if(!s_axis_in1_tvalid || dut_s_axis_in1_tready) begin
			s_axis_in1_tvalid <= ($urandom()%4 < 3);
			for(int unsigned  j = 0; j < $bits(s_axis_in1_tdata)/32; j++)  s_axis_in1_tdata[32*j +: 32] <= $shortrealtobits((8.0)*($urandom()/4294967295.0 - 0.5));
		end
		if(rst)  m_axis_output_tready <= 0;
		else  m_axis_output_tready <= ($urandom()%4 < 3);
	end

	// Lockstep Comparison
	uwire [$bits({ref_s_axis_in0_tready, ref_s_axis_in1_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata})-1:0]  ref_out = {ref_s_axis_in0_tready, ref_s_axis_in1_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata};
	uwire [$bits(ref_out)-1:0]  dut_out = {dut_s_axis_in0_tready, dut_s_axis_in1_tready, dut_m_axis_output_tvalid, dut_m_axis_output_tdata};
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

endmodule : eltwise_axi_tb
