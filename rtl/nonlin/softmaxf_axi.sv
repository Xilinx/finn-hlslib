/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of softmaxf with optional integer input.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	The composition of FINN's softmax wrapper: with FP32_PASSTHROUGH, the
 *	input lanes are FP32 already (WIDTH = 32); otherwise each of the SIMD
 *	input lanes is an integer of WIDTH bits (signed by SIGNED), converted
 *	to FP32 by int_to_fp32 ahead of softmaxf.
 *	FINN interfaces: in0_V -> s_axis_input, out0_V -> m_axis_output.
 ***************************************************************************/

module softmaxf_axi #(
	int unsigned  N,	// softmax length
	int unsigned  SIMD,	// lanes per beat
	int unsigned  NR_ITERS = 2,	// Newton-Raphson iterations of the reciprocal
	bit  FP32_PASSTHROUGH = 1,	// FP32 input, else integer lanes
	int unsigned  WIDTH = 32,	// input lane width
	bit  SIGNED = 1	// signedness of integer input lanes
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream
	input	logic [SIMD*WIDTH-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Output Stream: FP32 lanes
	output	logic [SIMD*32-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	//=== Input Conversion ==================================================
	uwire [SIMD-1:0][31:0]  idat;
	if(FP32_PASSTHROUGH) begin : genPassthrough
		assign	idat = s_axis_input_tdata;
	end : genPassthrough
	else begin : genIntConv
		for(genvar  i = 0; i < SIMD; i++) begin : genLane
			int_to_fp32 #(.WIDTH(WIDTH), .SIGNED(SIGNED)) conv (
				.ival(s_axis_input_tdata[i*WIDTH +: WIDTH]),
				.fval(idat[i])
			);
		end : genLane
	end : genIntConv

	//=== Softmax ===========================================================
	softmaxf #(.N(N), .SIMD(SIMD), .NR_ITERS(NR_ITERS), .TI_WIDTH(32)) core (
		.clk(ap_clk), .rst(!ap_rst_n),
		.idat, .ivld(s_axis_input_tvalid), .irdy(s_axis_input_tready),
		.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .ordy(m_axis_output_tready)
	);

`default_nettype wire
endmodule : softmaxf_axi
