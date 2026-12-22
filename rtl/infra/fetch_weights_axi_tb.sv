/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench of fetch_weights_axi against a simulated external memory.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Fills N_LAYERS random weight matrices of MH*MW elements into the memory
 *	in fetch_weights' layout (DATA_BITS/WEIGHT_WIDTH whole elements per bus
 *	word, layers at multiples of the word-aligned layer size from the base
 *	address plus ADDRESS_OFFSET). The base is base_address with
 *	HAS_BASE_ADDRESS and zero otherwise, while base_address is driven with
 *	a different value. With EN_MLO, a sequence of layer indices is sent;
 *	without it, layer 0 is fetched over and over.
 *	Expects every fetched layer N_REPS times as consecutive groups of OWSIMD
 *	elements, and one done pulse per DMA transfer (with EN_MLO).
 ***************************************************************************/

module fetch_weights_axi_tb #(
	int unsigned  PE = 2,
	int unsigned  SIMD = 4,
	int unsigned  MW = 8,
	int unsigned  MH = 6,
	int unsigned  TH = 1,
	int unsigned  WSIMD = PE*SIMD,
	int unsigned  N_REPS = 2,
	int unsigned  WEIGHT_WIDTH = 4,
	int unsigned  DATA_BITS = 64,
	bit  EN_MLO = 1,
	bit  HAS_BASE_ADDRESS = 1,
	bit  HIGH_OFFSET = 0,
	logic [63:0]  ADDRESS_OFFSET = HIGH_OFFSET? 64'h1_0000_1000 : 64'h340
);

	localparam int unsigned  N_LAYERS = 4;
	localparam int unsigned  ADDR_BITS = 64;
	localparam int unsigned  IDX_BITS = 16;
	localparam logic [ADDR_BITS-1:0]  BASE_ADDRESS = HIGH_OFFSET? 64'h2_ffff_f800 : 64'h2_0000;
	localparam int unsigned  IDX_SEQ[6] = '{ 2, 0, 3, 3, 1, 0 };
	localparam int unsigned  FETCHES = EN_MLO? $size(IDX_SEQ) : 3;	// layers checked

	localparam int unsigned  OWSIMD = (TH > 1)? WSIMD : PE*SIMD;
	localparam int unsigned  BYTES = DATA_BITS/8;
	localparam int unsigned  DMA_PE = DATA_BITS/WEIGHT_WIDTH;
	localparam int unsigned  WORD_BEATS = (MH*MW + DMA_PE - 1)/DMA_PE;
	localparam int unsigned  DMAS = (TH > 1)? N_REPS : 1;	// DMA transfers per layer index

	typedef logic [WEIGHT_WIDTH-1:0]  w_t;
	typedef logic [OWSIMD-1:0][WEIGHT_WIDTH-1:0]  obeat_t;

	initial begin
		if(HIGH_OFFSET) begin
			assert(ADDRESS_OFFSET == 64'h1_0000_1000) else
				$fatal(1, "High-offset case must use the full 64-bit address.");
		end
	end

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;

	// AXI-MM between DUT and memory
	uwire [ADDR_BITS-1:0]  araddr, awaddr;
	uwire [7:0]  arlen, awlen;
	uwire [1:0]  arid, awid, arburst, awburst, rid, bid, rresp, bresp;
	uwire [3:0]  arcache, awcache;
	uwire [2:0]  arprot, awprot, arsize, awsize;
	uwire  arlock, awlock;
	uwire  arvalid, arready, awvalid, awready, rvalid, rready, rlast, wvalid, wready, wlast, bvalid, bready;
	uwire [DATA_BITS-1:0]  rdata, wdata;
	uwire [DATA_BITS/8-1:0]  wstrb;
	logic [4:0]  MmRnd;
	always_ff @(posedge clk)  foreach(MmRnd[i])  MmRnd[i] <= ($urandom()%4 != 0);

	axi_mm_sim #(.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS)) mem (
		.clk, .rst, .rnd(MmRnd),
		.araddr, .arlen, .arid, .arvalid, .arready,
		.rdata, .rid, .rlast, .rresp, .rvalid, .rready,
		.awaddr, .awlen, .awid, .awvalid, .awready,
		.wdata, .wstrb, .wlast, .wvalid, .wready,
		.bid, .bresp, .bvalid, .bready
	);

	// DUT
	logic [IDX_BITS-1:0]  idx;
	logic  idx_vld;
	uwire  idx_rdy;
	uwire obeat_t  odat;
	uwire  ovld;
	logic  ordy;
	uwire  done;
	fetch_weights_axi #(
		.MW(MW), .MH(MH), .PE(PE), .SIMD(SIMD), .TH(TH), .WSIMD(WSIMD),
		.N_REPS(N_REPS), .WEIGHT_WIDTH(WEIGHT_WIDTH), .N_LAYERS(N_LAYERS),
		.ADDR_BITS(ADDR_BITS), .DATA_BITS(DATA_BITS), .IDX_BITS(IDX_BITS),
		.ADDRESS_OFFSET(ADDRESS_OFFSET), .EN_MLO(EN_MLO), .HAS_BASE_ADDRESS(HAS_BASE_ADDRESS)
	) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.m_axi_weights_ARADDR(araddr), .m_axi_weights_ARBURST(arburst), .m_axi_weights_ARCACHE(arcache),
		.m_axi_weights_ARID(arid), .m_axi_weights_ARLEN(arlen), .m_axi_weights_ARLOCK(arlock),
		.m_axi_weights_ARPROT(arprot), .m_axi_weights_ARSIZE(arsize),
		.m_axi_weights_ARREADY(arready), .m_axi_weights_ARVALID(arvalid),
		.m_axi_weights_AWADDR(awaddr), .m_axi_weights_AWBURST(awburst), .m_axi_weights_AWCACHE(awcache),
		.m_axi_weights_AWID(awid), .m_axi_weights_AWLEN(awlen), .m_axi_weights_AWLOCK(awlock),
		.m_axi_weights_AWPROT(awprot), .m_axi_weights_AWSIZE(awsize),
		.m_axi_weights_AWREADY(awready), .m_axi_weights_AWVALID(awvalid),
		.m_axi_weights_RDATA(rdata), .m_axi_weights_RID(rid), .m_axi_weights_RLAST(rlast),
		.m_axi_weights_RRESP(rresp), .m_axi_weights_RREADY(rready), .m_axi_weights_RVALID(rvalid),
		.m_axi_weights_WDATA(wdata), .m_axi_weights_WLAST(wlast), .m_axi_weights_WSTRB(wstrb),
		.m_axi_weights_WREADY(wready), .m_axi_weights_WVALID(wvalid),
		.m_axi_weights_BID(bid), .m_axi_weights_BRESP(bresp), .m_axi_weights_BREADY(bready),
		.m_axi_weights_BVALID(bvalid),
		.s_axis_idx_tdata(idx), .s_axis_idx_tvalid(idx_vld), .s_axis_idx_tready(idx_rdy),
		.m_axis_output_tdata(odat), .m_axis_output_tvalid(ovld), .m_axis_output_tready(ordy),
		.base_address(BASE_ADDRESS), .done
	);

	// Memory Image and Expectation
	w_t  W[N_LAYERS][MH*MW];
	obeat_t  OQ[$];
	initial begin
		automatic longint unsigned  base = ((HAS_BASE_ADDRESS? BASE_ADDRESS : 0) + ADDRESS_OFFSET)/BYTES;
		foreach(W[l, e])  W[l][e] = $urandom();
		for(int unsigned  l = 0; l < N_LAYERS; l++) begin
			for(int unsigned  b = 0; b < WORD_BEATS; b++) begin
				automatic logic [DATA_BITS-1:0]  word = '0;
				for(int unsigned  i = 0; i < DMA_PE; i++) begin
					automatic int unsigned  e = b*DMA_PE + i;
					if(e < MH*MW)  word[i*WEIGHT_WIDTH +: WEIGHT_WIDTH] = W[l][e];
				end
				mem.Mem[base + l*WORD_BEATS + b] = word;
			end
		end

		for(int unsigned  f = 0; f < FETCHES; f++) begin
			automatic int unsigned  l = EN_MLO? IDX_SEQ[f] : 0;
			repeat(N_REPS) begin
				for(int unsigned  e = 0; e < MH*MW; e += OWSIMD) begin
					automatic obeat_t  o;
					for(int unsigned  i = 0; i < OWSIMD; i++)  o[i] = W[l][e+i];
					OQ.push_back(o);
				end
			end
		end
	end

	// Layer Indices
	initial begin
		idx_vld = 0;
		idx = 'x;
		repeat(8) @(posedge clk);
		rst <= 0;
		@(posedge clk);
		if(EN_MLO) begin
			foreach(IDX_SEQ[i]) begin
				repeat($urandom()%20) @(posedge clk);
				idx_vld <= 1;
				idx <= IDX_SEQ[i];
				@(posedge clk iff idx_rdy);
				idx_vld <= 0;
				idx <= 'x;
			end
		end
		else begin
			// ignored without EN_MLO
			idx_vld <= 1;
			idx <= N_LAYERS-1;
		end
	end

	// Output
	int unsigned  Errors = 0;
	int unsigned  Outputs = 0;
	int unsigned  ComparedOutputs = 0;
	int unsigned  Dones = 0;
	always_ff @(posedge clk) begin
		if(rst)  ordy <= 0;
		else begin
			ordy <= ($urandom()%4 != 0);
			if(done)  Dones <= Dones + 1;
			if(ovld && ordy) begin
				if(OQ.size() > 0) begin
					automatic obeat_t  exp = OQ.pop_front();
					ComparedOutputs <= ComparedOutputs + 1;
					if(odat !== exp) begin
						if(Errors < 10)  $error("Output #%0d: %0x instead of %0x.", Outputs, odat, exp);
						Errors <= Errors + 1;
					end
				end
				else if(EN_MLO) begin
					$error("Spurious output %0x.", odat);
					Errors <= Errors + 1;
				end
				Outputs <= Outputs + 1;
			end
		end
	end

	initial begin
		automatic int unsigned  errs = 0;
		@(negedge rst);
		fork
			wait(OQ.size() == 0);
			repeat(FETCHES * N_REPS * (MH*MW + 200) * 20) @(posedge clk);
		join_any
		repeat(200) @(posedge clk);
		@(negedge clk);
		if(EN_MLO && (Dones != FETCHES*DMAS)) begin
			$error("%0d done pulses for %0d DMA transfers.", Dones, FETCHES*DMAS);
			errs++;
		end
		if(!EN_MLO && idx_rdy) begin
			$error("Index stream ready without EN_MLO.");
			errs++;
		end
		if((Errors + errs == 0) && (OQ.size() == 0) && (ComparedOutputs == FETCHES*N_REPS*(MH*MW/OWSIMD)))  $display("RESULT PASS top=fetch_weights_axi_tb stage=sim th=%0d pe=%0d simd=%0d mw=%0d mh=%0d wsimd=%0d n_reps=%0d weight_width=%0d data_bits=%0d mlo=%0d has_base=%0d high_offset=%0d offset=%0h compared_beats=%0d compared_elements=%0d outputs=%0d dones=%0d", TH, PE, SIMD, MW, MH, WSIMD, N_REPS, WEIGHT_WIDTH, DATA_BITS, EN_MLO, HAS_BASE_ADDRESS, HIGH_OFFSET, ADDRESS_OFFSET, ComparedOutputs, ComparedOutputs*OWSIMD, Outputs, Dones);
		else  $display("RESULT FAIL errors=%0d missing=%0d", Errors + errs, OQ.size());
		$finish;
	end

endmodule : fetch_weights_axi_tb
