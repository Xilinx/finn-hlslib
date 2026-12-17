/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Canonical AXI top of dynamic_load: weights streamed in at run
 *	time for DotProd (mem_mode dynamic).
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	The composition of FINN's dynamic_load_wrapper: dynamic_load always
 *	assembles and replays whole PE*SIMD weight tiles. An untiled core
 *	(WSIMD = PE*SIMD) takes one tile per beat; a tiled one takes a tile in
 *	(PE*SIMD)/WSIMD beats of WSIMD weights, split off by a dwc_axi.
 *
 *	The streams carry PE and WSIMD weights without the wrapper's byte
 *	padding.
 *	FINN interfaces: s_axis_0 -> s_axis_input, m_axis_0 -> m_axis_output.
 ***************************************************************************/

module dynamic_load_axi #(
	int unsigned  PE,
	int unsigned  SIMD,
	int unsigned  MW,
	int unsigned  MH,
	int unsigned  WEIGHT_WIDTH,
	int unsigned  N_REPS,
	int unsigned  WSIMD = PE*SIMD,	// weights per output beat
	parameter  RAM_STYLE = "distributed"
)(
	// Global Control
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	// Input Stream: PE weights per beat
	input	logic [PE*WEIGHT_WIDTH-1:0]  s_axis_input_tdata,
	input	logic  s_axis_input_tvalid,
	output	logic  s_axis_input_tready,

	// Output Stream: WSIMD weights per beat
	output	logic [WSIMD*WEIGHT_WIDTH-1:0]  m_axis_output_tdata,
	output	logic  m_axis_output_tvalid,
	input	logic  m_axis_output_tready
);
`default_nettype none

	localparam int unsigned  TILE_WIDTH = PE*SIMD*WEIGHT_WIDTH;
	localparam int unsigned  TILE_WIDTH_BA = (TILE_WIDTH+7)/8 * 8;
	localparam int unsigned  OUTPUT_WIDTH = WSIMD*WEIGHT_WIDTH;
	localparam int unsigned  OUTPUT_WIDTH_BA = (OUTPUT_WIDTH+7)/8 * 8;

	//=== Tile Assembly =====================================================
	uwire  tile_vld;
	uwire  tile_rdy;
	uwire [TILE_WIDTH-1:0]  tile_dat;
	dynamic_load #(
		.PE(PE), .SIMD(SIMD), .MW(MW), .MH(MH),
		.WEIGHT_WIDTH(WEIGHT_WIDTH), .N_REPS(N_REPS), .RAM_STYLE(RAM_STYLE)
	) inst (
		.ap_clk, .ap_rst_n,
		.ivld(s_axis_input_tvalid), .irdy(s_axis_input_tready), .idat(s_axis_input_tdata),
		.ovld(tile_vld), .ordy(tile_rdy), .odat(tile_dat)
	);

	//=== Tile Split ========================================================
	if(WSIMD == PE*SIMD) begin : genWhole
		assign	m_axis_output_tvalid = tile_vld;
		assign	tile_rdy = m_axis_output_tready;
		assign	m_axis_output_tdata = tile_dat;
	end : genWhole
	else begin : genSplit
		uwire [TILE_WIDTH_BA-1:0]  tile_dat_ba = tile_dat;
		uwire [OUTPUT_WIDTH_BA-1:0]  odat_ba;
		dwc_axi #(.IBITS(TILE_WIDTH), .OBITS(OUTPUT_WIDTH)) inst_dwc (
			.ap_clk, .ap_rst_n,
			.s_axis_tready(tile_rdy), .s_axis_tvalid(tile_vld), .s_axis_tdata(tile_dat_ba),
			.m_axis_tready(m_axis_output_tready), .m_axis_tvalid(m_axis_output_tvalid), .m_axis_tdata(odat_ba)
		);
		assign	m_axis_output_tdata = odat_ba[OUTPUT_WIDTH-1:0];
	end : genSplit

`default_nettype wire
endmodule : dynamic_load_axi
