/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Lockstep testbench of stream_tap_axi against stream_tap.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Configuration: 9-bit stream, tap repetition 3.
 *	Drives both with the same random stimulus (AXI-compliant: payloads hold
 *	while valid waits for ready) and random back-pressure and compares all
 *	outputs cycle by cycle.
 ***************************************************************************/

module stream_tap_axi_tb #(
	int unsigned  TAP_WIDTH = 9,
	bit  DEFAULT_TAP_WIDTH = 0
);
	localparam int unsigned  DATA_WIDTH = 9;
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
	logic  m_axis_tap_tready;
	uwire  ref_m_axis_tap_tvalid, dut_m_axis_tap_tvalid;
	uwire [DATA_WIDTH-1:0]  ref_m_axis_tap_tdata;
	uwire [TAP_WIDTH-1:0]  dut_m_axis_tap_tdata;
	uwire [TAP_WIDTH-1:0]  ref_tap_extended = TAP_WIDTH'(ref_m_axis_tap_tdata);

	// Reference: the core
	stream_tap #(.DATA_WIDTH(DATA_WIDTH), .TAP_REP(3)) golden (
		.clk, .rst,
		.ivld(s_axis_input_tvalid), .irdy(ref_s_axis_input_tready),
		.idat(s_axis_input_tdata),
		.ovld(ref_m_axis_output_tvalid), .ordy(m_axis_output_tready),
		.odat(ref_m_axis_output_tdata),
		.tvld(ref_m_axis_tap_tvalid), .trdy(m_axis_tap_tready),
		.tdat(ref_m_axis_tap_tdata)
	);

	// DUT: also check the default width with positional repetition 3.
	if(DEFAULT_TAP_WIDTH) begin : genDefault
		stream_tap_axi #(DATA_WIDTH, 3) dut (
			.ap_clk(clk), .ap_rst_n(!rst),
			.s_axis_input_tvalid, .s_axis_input_tready(dut_s_axis_input_tready),
			.s_axis_input_tdata,
			.m_axis_output_tvalid(dut_m_axis_output_tvalid), .m_axis_output_tready,
			.m_axis_output_tdata(dut_m_axis_output_tdata),
			.m_axis_tap_tvalid(dut_m_axis_tap_tvalid), .m_axis_tap_tready,
			.m_axis_tap_tdata(dut_m_axis_tap_tdata)
		);
		initial begin
			assert($bits(dut.m_axis_tap_tdata) == TAP_WIDTH) else
				$fatal(1, "Tap formal width is %0d instead of %0d.", $bits(dut.m_axis_tap_tdata), TAP_WIDTH);
			$display("WIDTH PASS top=stream_tap_axi_tb stage=sim tap_width=%0d default_width=%0d repeat=3 formal_bits=%0d", TAP_WIDTH, DEFAULT_TAP_WIDTH, $bits(dut.m_axis_tap_tdata));
		end

	end
	else begin : genWidth
		stream_tap_axi #(.DATA_WIDTH(DATA_WIDTH), .TAP_REP(3), .TAP_WIDTH(TAP_WIDTH)) dut (
			.ap_clk(clk), .ap_rst_n(!rst),
			.s_axis_input_tvalid, .s_axis_input_tready(dut_s_axis_input_tready),
			.s_axis_input_tdata,
			.m_axis_output_tvalid(dut_m_axis_output_tvalid), .m_axis_output_tready,
			.m_axis_output_tdata(dut_m_axis_output_tdata),
			.m_axis_tap_tvalid(dut_m_axis_tap_tvalid), .m_axis_tap_tready,
			.m_axis_tap_tdata(dut_m_axis_tap_tdata)
		);
		initial begin
			assert($bits(dut.m_axis_tap_tdata) == TAP_WIDTH) else
				$fatal(1, "Tap formal width is %0d instead of %0d.", $bits(dut.m_axis_tap_tdata), TAP_WIDTH);
			$display("WIDTH PASS top=stream_tap_axi_tb stage=sim tap_width=%0d default_width=%0d repeat=3 formal_bits=%0d", TAP_WIDTH, DEFAULT_TAP_WIDTH, $bits(dut.m_axis_tap_tdata));
		end

	end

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
		if(rst)  m_axis_tap_tready <= 0;
		else  m_axis_tap_tready <= ($urandom()%4 < 3);
	end

	// Lockstep Comparison
	uwire [$bits({ref_s_axis_input_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata, ref_m_axis_tap_tvalid, ref_tap_extended})-1:0]  ref_out = {ref_s_axis_input_tready, ref_m_axis_output_tvalid, ref_m_axis_output_tdata, ref_m_axis_tap_tvalid, ref_tap_extended};
	uwire [$bits(ref_out)-1:0]  dut_out = {dut_s_axis_input_tready, dut_m_axis_output_tvalid, dut_m_axis_output_tdata, dut_m_axis_tap_tvalid, dut_m_axis_tap_tdata};
	int unsigned  Errors = 0;
	int unsigned  Beats = 0;
	int unsigned  ComparedCycles = 0;
	int unsigned  OutputBeats = 0;
	int unsigned  TapBeats = 0;
	always_ff @(posedge clk) begin
		if(!rst) begin
			ComparedCycles <= ComparedCycles + 1;
			OutputBeats <= OutputBeats + int'(dut_m_axis_output_tvalid && m_axis_output_tready);
			TapBeats <= TapBeats + int'(dut_m_axis_tap_tvalid && m_axis_tap_tready);
			if(ref_out !== dut_out) begin
				if(Errors < 10)  $error("Mismatch: core %0h, top %0h", ref_out, dut_out);
				Errors <= Errors + 1;
			end
			Beats <= Beats + int'(dut_m_axis_output_tvalid && m_axis_output_tready) + int'(dut_m_axis_tap_tvalid && m_axis_tap_tready);
		end
	end

	initial begin
		@(negedge rst);
		repeat(CYCLES) @(posedge clk);
		@(negedge clk);
		if((Errors == 0) && (Beats >= MIN_BEATS) && (ComparedCycles == CYCLES) && (OutputBeats > 0) && (TapBeats > 0))  $display("RESULT PASS top=stream_tap_axi_tb stage=sim tap_width=%0d default_width=%0d repeat=3 cycles=%0d output_beats=%0d tap_beats=%0d", TAP_WIDTH, DEFAULT_TAP_WIDTH, ComparedCycles, OutputBeats, TapBeats);
		else  $display("RESULT FAIL errors=%0d beats=%0d", Errors, Beats);
		$finish;
	end

endmodule : stream_tap_axi_tb
