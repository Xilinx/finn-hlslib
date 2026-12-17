/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	AXI4 memory slave for simulation (testbenches only).
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Serves INCR bursts of whole bus words from the sparse memory Mem, which
 *	a testbench may fill hierarchically. Words never written read as
 *	init_word(word address). Reads and writes are served in order, one
 *	burst at a time per direction. The handshakes are paced by the
 *	externally supplied random bits rnd (bit 0: arready, 1: rvalid,
 *	2: awready, 3: wready, 4: bvalid), so that two instances fed alike
 *	behave alike.
 ***************************************************************************/

module axi_mm_sim #(
	int unsigned  ADDR_BITS = 64,
	int unsigned  DATA_BITS = 256,
	int unsigned  ID_BITS = 2
)(
	input	logic  clk,
	input	logic  rst,
	input	logic [4:0]  rnd,

	// Read Address
	input	logic [ADDR_BITS-1:0]  araddr,
	input	logic [7:0]  arlen,
	input	logic [ID_BITS-1:0]  arid,
	input	logic  arvalid,
	output	logic  arready,

	// Read Data
	output	logic [DATA_BITS-1:0]  rdata,
	output	logic [ID_BITS-1:0]  rid,
	output	logic  rlast,
	output	logic [1:0]  rresp,
	output	logic  rvalid,
	input	logic  rready,

	// Write Address
	input	logic [ADDR_BITS-1:0]  awaddr,
	input	logic [7:0]  awlen,
	input	logic [ID_BITS-1:0]  awid,
	input	logic  awvalid,
	output	logic  awready,

	// Write Data
	input	logic [DATA_BITS-1:0]  wdata,
	input	logic [DATA_BITS/8-1:0]  wstrb,
	input	logic  wlast,
	input	logic  wvalid,
	output	logic  wready,

	// Write Response
	output	logic [ID_BITS-1:0]  bid,
	output	logic [1:0]  bresp,
	output	logic  bvalid,
	input	logic  bready
);
`default_nettype none

	localparam int unsigned  BYTES = DATA_BITS/8;
	typedef logic [DATA_BITS-1:0]  word_t;
	typedef struct {
		longint unsigned  word;	// first word address
		int unsigned  len;	// beats - 1
		logic [ID_BITS-1:0]  id;
	} burst_t;

	word_t  Mem[longint unsigned];

	function automatic word_t init_word(longint unsigned  a);
		automatic word_t  w;
		for(int unsigned  i = 0; i < DATA_BITS; i += 32)  w[i +: 32] = 32'(a * 32'h9e3779b1 + i);
		return  w;
	endfunction : init_word

	function automatic word_t read_word(longint unsigned  a);
		return  Mem.exists(a)? Mem[a] : init_word(a);
	endfunction : read_word

	//=== Reads =============================================================
	burst_t  ArQ[$];
	int unsigned  RBeat = 0;
	assign	arready = !rst && rnd[0];
	assign	rresp = 0;
	always_ff @(posedge clk) begin
		if(rst) begin
			ArQ.delete();
			RBeat = 0;
			rvalid <= 0;
			rdata <= 'x;
			rid <= 'x;
			rlast <= 'x;
		end
		else begin
			automatic bit  issue = !rvalid || rready;
			if(rvalid && rready) begin
				if(rlast) begin
					void'(ArQ.pop_front());
					RBeat = 0;
				end
				else  RBeat = RBeat + 1;
			end
			if(arvalid && arready)  ArQ.push_back('{ word: araddr/BYTES, len: arlen, id: arid });
			if(issue) begin
				rvalid <= 0;
				if((ArQ.size() > 0) && rnd[1]) begin
					rvalid <= 1;
					rdata <= read_word(ArQ[0].word + RBeat);
					rid <= ArQ[0].id;
					rlast <= RBeat == ArQ[0].len;
				end
			end
		end
	end

	//=== Writes ============================================================
	burst_t  AwQ[$];
	logic [ID_BITS-1:0]  BQ[$];
	int unsigned  WBeat = 0;
	int unsigned  AwPending = 0;	// bursts with outstanding write data
	assign	awready = !rst && rnd[2];
	assign	wready = !rst && rnd[3] && (AwPending > 0);
	assign	bresp = 0;
	always_ff @(posedge clk) begin
		if(rst) begin
			AwQ.delete();
			BQ.delete();
			AwPending <= 0;
			WBeat = 0;
			bvalid <= 0;
			bid <= 'x;
		end
		else begin
			if(awvalid && awready)  AwQ.push_back('{ word: awaddr/BYTES, len: awlen, id: awid });
			if(wvalid && wready) begin
				automatic longint unsigned  a = AwQ[0].word + WBeat;
				automatic word_t  w = read_word(a);
				for(int unsigned  i = 0; i < BYTES; i++)  if(wstrb[i])  w[8*i +: 8] = wdata[8*i +: 8];
				Mem[a] = w;
				if(WBeat == AwQ[0].len) begin
					BQ.push_back(AwQ[0].id);
					void'(AwQ.pop_front());
					WBeat = 0;
				end
				else  WBeat = WBeat + 1;
			end
			AwPending <= AwQ.size();
			if(!bvalid || bready) begin
				bvalid <= 0;
				if((BQ.size() > 0) && rnd[4]) begin
					bvalid <= 1;
					bid <= BQ.pop_front();
				end
			end
		end
	end

`default_nettype wire
endmodule : axi_mm_sim
