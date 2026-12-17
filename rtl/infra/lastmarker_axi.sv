/******************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	AXI Stream TLAST marker: insert or strip TLAST on a data stream.
 * @author	Thomas B. Preußer <tpreusse@amd.com>
 *****************************************************************************/
module lastmarker_axi #(
	bit  DIRECTION_OUT,	// 1: insert TLAST (output marker), 0: strip TLAST (input marker)
	int unsigned  NUM_ITERS = 1,
	int unsigned  DATA_WIDTH,

	localparam int unsigned  AXI_DATA_WIDTH = (DATA_WIDTH+7)/8 * 8
)(
	//- Global Control ------------------
	input	logic  ap_clk,
	input	logic  ap_rst_n,

	//- AXI Stream - Input --------------
	output	logic  s_axis_tready,
	input	logic  s_axis_tvalid,
	input	logic [AXI_DATA_WIDTH-1:0]  s_axis_tdata,
	input	logic  s_axis_tlast,	// consumed only when !DIRECTION_OUT

	//- AXI Stream - Output -------------
	input	logic  m_axis_tready,
	output	logic  m_axis_tvalid,
	output	logic [AXI_DATA_WIDTH-1:0]  m_axis_tdata,
	output	logic  m_axis_tlast
);
`default_nettype none

	//- Data path: straight through -----
	assign	m_axis_tdata  = s_axis_tdata;
	assign	m_axis_tvalid = s_axis_tvalid;
	assign	s_axis_tready = m_axis_tready;

	//=== TLAST generation ==============
	if     (!DIRECTION_OUT)  assign  m_axis_tlast = 'x;
	else if(NUM_ITERS == 1)  assign  m_axis_tlast = 1;
	else begin : genCntLast
		logic signed [$clog2(NUM_ITERS-1):0]  Cnt = NUM_ITERS - 2; // N-2, ..., 0, -1 (last)
		uwire  last = Cnt[$left(Cnt)];
		uwire  beat = s_axis_tvalid & m_axis_tready;
		always_ff @(posedge ap_clk) begin
			if(!ap_rst_n)  Cnt <= NUM_ITERS - 2;
			else if(beat)  Cnt <= Cnt + (last? NUM_ITERS-1 : -1);
		end
		assign	m_axis_tlast = last;
	end : genCntLast

`default_nettype wire
endmodule : lastmarker_axi
