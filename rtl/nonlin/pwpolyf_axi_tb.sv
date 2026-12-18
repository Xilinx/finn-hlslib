/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Lockstep testbench of pwpolyf_axi against pwpolyf.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Function: GELU on PE = 2 lanes, K=3, degree 2 (the table from the
 *	generated package pwpolyf_axi_tb_pkg).
 *	Drives both with the same random stimulus (AXI-compliant: payloads hold
 *	while valid waits for ready) and random back-pressure and compares all
 *	outputs cycle by cycle.
 ***************************************************************************/

module pwpolyf_axi_tb;
	localparam int unsigned  PE = 2;
	localparam int unsigned  K = 3;
	localparam int unsigned  DEGREE = 2;
	localparam logic [31:0]  COEFFS[1 + 2*5*2**K][DEGREE+1] = pwpolyf_axi_tb_pkg::GELU_K3_D2;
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
	logic  s_axis_input_tvalid;
	uwire  ref_s_axis_input_tready, dut_s_axis_input_tready;
	logic [PE*32-1:0]  s_axis_input_tdata;
	logic  m_axis_output_tready;
	uwire  ref_m_axis_output_tvalid, dut_m_axis_output_tvalid;
	uwire [PE*32-1:0]  ref_m_axis_output_tdata, dut_m_axis_output_tdata;

	// Reference: the core
	pwpolyf #(.PE(PE), .FUNC("gelu"), .K(K), .DEGREE(DEGREE), .COEFFS(COEFFS)) golden (
		.clk, .rst,
		.xvld(s_axis_input_tvalid), .xrdy(ref_s_axis_input_tready),
		.xdat(s_axis_input_tdata),
		.yvld(ref_m_axis_output_tvalid), .yrdy(m_axis_output_tready),
		.ydat(ref_m_axis_output_tdata)
	);

	// DUT: the canonical top
	pwpolyf_axi #(.PE(PE), .FUNC("gelu"), .K(K), .DEGREE(DEGREE), .COEFFS(COEFFS)) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.s_axis_input_tvalid, .s_axis_input_tready(dut_s_axis_input_tready),
		.s_axis_input_tdata,
		.m_axis_output_tvalid(dut_m_axis_output_tvalid), .m_axis_output_tready,
		.m_axis_output_tdata(dut_m_axis_output_tdata)
	);

	// Random Stimulus and Back-Pressure
	always_ff @(posedge clk) begin
		// s_axis_input
		if(rst)  s_axis_input_tvalid <= 0;
		else if(!s_axis_input_tvalid || dut_s_axis_input_tready) begin
			s_axis_input_tvalid <= ($urandom()%4 < 3);
			for(int unsigned  j = 0; j < $bits(s_axis_input_tdata)/32; j++)  s_axis_input_tdata[32*j +: 32] <= $shortrealtobits((20.0)*($urandom()/4294967295.0 - 0.5));
		end
		if(rst)  m_axis_output_tready <= 0;
		else  m_axis_output_tready <= ($urandom()%4 < 3);
	end

	// Lockstep Comparison
	uwire [$bits({ref_s_axis_input_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata})-1:0]  ref_out = {ref_s_axis_input_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata};
	uwire [$bits(ref_out)-1:0]  dut_out = {dut_s_axis_input_tready, dut_m_axis_output_tvalid, dut_m_axis_output_tdata};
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

endmodule : pwpolyf_axi_tb
