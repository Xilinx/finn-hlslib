/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Lockstep testbench of input_gen_axi against input_gen.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Nest: the transposition of a 4x3x2 feature map (InnerShuffle).
 *	Drives both with the same random stimulus (AXI-compliant: payloads hold
 *	while valid waits for ready) and random back-pressure and compares all
 *	outputs cycle by cycle.
 ***************************************************************************/

module input_gen_axi_tb;
	localparam int unsigned  DATA_WIDTH = 8;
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
	logic [DATA_WIDTH-1:0]  s_axis_input_tdata;
	logic  m_axis_output_tready;
	uwire  ref_m_axis_output_tvalid, dut_m_axis_output_tvalid;
	uwire [DATA_WIDTH-1:0]  ref_m_axis_output_tdata, dut_m_axis_output_tdata;

	// Reference: the core
	input_gen #(.DATA_WIDTH(DATA_WIDTH), .FM_SIZE(24), .D(3), .DIMS('{4, 3, 2}), .COEFS('{1, 8, 4})) golden (
		.clk, .rst,
		.ivld(s_axis_input_tvalid), .irdy(ref_s_axis_input_tready),
		.idat(s_axis_input_tdata),
		.ovld(ref_m_axis_output_tvalid), .ordy(m_axis_output_tready),
		.odat(ref_m_axis_output_tdata),
		.olst(),
		.odone()
	);

	// DUT: the canonical top
	input_gen_axi #(.DATA_WIDTH(DATA_WIDTH), .FM_SIZE(24), .D(3), .DIMS('{4, 3, 2}), .COEFS('{1, 8, 4})) dut (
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
			foreach(s_axis_input_tdata[j])  s_axis_input_tdata[j] <= $urandom()%2;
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

endmodule : input_gen_axi_tb
