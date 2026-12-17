/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of fifo, or of fifo_gauge in simulation.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	The selection of FINN's fifo template: GAUGE replaces its
 *	`ifdef FINN_SIMULATION. GAUGE = 0 builds a fifo of DEPTH entries in
 *	RAM_STYLE; GAUGE = 1, for simulation only, the unbounded fifo_gauge
 *	with its logging parameters, which tracks the occupancy for FIFO
 *	sizing.
 *
 *	The FIFO stores the payload of DATA_WIDTH bits only. (Leaving constant
 *	byte padding to Vivado's trimming breaks URAM-backed FIFOs in Vivado
 *	2025.1/2025.2: the URAM read pipeline absorption is planned for the
 *	untrimmed width, and the trimmed netlist delivers data ahead of valid.)
 *
 *	The fill counts are side-band outputs (FINN ap_none) of COUNT_WIDTH
 *	bits, wide enough for fifo_gauge's 32-bit counters; the narrower
 *	counters of fifo are zero-extended.
 *	FINN interfaces: in0_V -> s_axis_input, out0_V -> m_axis_output.
 ***************************************************************************/

module fifo_axi #(
	int unsigned  DEPTH,
	int unsigned  DATA_WIDTH,
	parameter  RAM_STYLE = "auto",

	bit  GAUGE = 0,	// fifo_gauge (simulation) instead of fifo
	parameter  DATA_LOGFILE = "",	// fifo_gauge's logging controls
	int unsigned  LOG_VERBOSE = 0,
	int unsigned  LOG_FLUSH_CYCLES = 10000,

	int unsigned  COUNT_WIDTH = 32
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream
	input	logic [DATA_WIDTH-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Output Stream
	output	logic [DATA_WIDTH-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready,

	// Side-band: current and maximum fill count
	output	logic [COUNT_WIDTH-1:0]  count,
	output	logic [COUNT_WIDTH-1:0]  maxcount
);
`default_nettype none

	if(GAUGE) begin : genGauge
		int unsigned  cnt;
		int unsigned  maxcnt;
		fifo_gauge #(
			.WIDTH(DATA_WIDTH),
			.DATA_LOGFILE(DATA_LOGFILE), .LOG_VERBOSE(LOG_VERBOSE), .LOG_FLUSH_CYCLES(LOG_FLUSH_CYCLES)
		) fifo (
			.clk(ap_clk), .rst(!ap_rst_n),
			.idat(s_axis_input_tdata), .ivld(s_axis_input_tvalid), .irdy(s_axis_input_tready),
			.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .ordy(m_axis_output_tready),
			.count(cnt), .maxcount(maxcnt)
		);
		assign	count = cnt;
		assign	maxcount = maxcnt;
	end : genGauge
	else begin : genFifo
		uwire [$clog2(DEPTH+1):0]  cnt;
		uwire [$clog2(DEPTH+1):0]  maxcnt;
		fifo #(.DEPTH(DEPTH), .DATA_WIDTH(DATA_WIDTH), .RAM_STYLE(RAM_STYLE)) fifo (
			.clk(ap_clk), .rst(!ap_rst_n),
			.idat(s_axis_input_tdata), .ivld(s_axis_input_tvalid), .irdy(s_axis_input_tready),
			.odat(m_axis_output_tdata), .ovld(m_axis_output_tvalid), .ordy(m_axis_output_tready),
			.count(cnt), .maxcount(maxcnt)
		);
		assign	count = cnt;
		assign	maxcount = maxcnt;
	end : genFifo

`default_nettype wire
endmodule : fifo_axi
