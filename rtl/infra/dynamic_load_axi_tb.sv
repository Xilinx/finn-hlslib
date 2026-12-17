/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench of dynamic_load_axi.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Streams MATRICES random MH x MW weight matrices in dynamic_load's input
 *	order (synapse fold, SIMD lane, neuron fold; PE weights per beat) with
 *	random bubbles and back-pressure. Expects each matrix N_REPS times as
 *	PE x SIMD tiles (neuron fold outer, synapse fold inner), each tile split
 *	into beats of WSIMD weights from the least significant end.
 ***************************************************************************/

module dynamic_load_axi_tb #(
	int unsigned  PE = 2,
	int unsigned  SIMD = 3,
	int unsigned  MW = 6,
	int unsigned  MH = 4,
	int unsigned  WEIGHT_WIDTH = 4,
	int unsigned  N_REPS = 3,
	int unsigned  WSIMD = PE*SIMD
);

	localparam int unsigned  MATRICES = 4;
	localparam int unsigned  SF = MW/SIMD;
	localparam int unsigned  NF = MH/PE;
	localparam int unsigned  SPLIT = PE*SIMD/WSIMD;	// output beats per tile

	typedef logic [WEIGHT_WIDTH-1:0]  w_t;
	typedef logic [PE-1:0][WEIGHT_WIDTH-1:0]  ibeat_t;
	typedef logic [PE*SIMD-1:0][WEIGHT_WIDTH-1:0]  tile_t;
	typedef logic [WSIMD-1:0][WEIGHT_WIDTH-1:0]  obeat_t;

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;

	// DUT
	ibeat_t  idat;
	logic  ivld;
	uwire  irdy;
	uwire obeat_t  odat;
	uwire  ovld;
	logic  ordy;
	dynamic_load_axi #(
		.PE(PE), .SIMD(SIMD), .MW(MW), .MH(MH),
		.WEIGHT_WIDTH(WEIGHT_WIDTH), .N_REPS(N_REPS), .WSIMD(WSIMD)
	) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.s_axis_input_tdata(idat), .s_axis_input_tvalid(ivld), .s_axis_input_tready(irdy),
		.m_axis_output_tdata(odat), .m_axis_output_tvalid(ovld), .m_axis_output_tready(ordy)
	);

	// Stimuli and Expectation
	ibeat_t  IQ[$];
	obeat_t  OQ[$];
	initial begin
		for(int unsigned  m = 0; m < MATRICES; m++) begin
			automatic w_t  w[MH][MW];
			foreach(w[r, c])  w[r][c] = $urandom();

			for(int unsigned  sf = 0; sf < SF; sf++) begin
				for(int unsigned  s = 0; s < SIMD; s++) begin
					for(int unsigned  nf = 0; nf < NF; nf++) begin
						automatic ibeat_t  b;
						for(int unsigned  p = 0; p < PE; p++)  b[p] = w[nf*PE + p][sf*SIMD + s];
						IQ.push_back(b);
					end
				end
			end

			repeat(N_REPS) begin
				for(int unsigned  nf = 0; nf < NF; nf++) begin
					for(int unsigned  sf = 0; sf < SF; sf++) begin
						automatic tile_t  t;
						for(int unsigned  p = 0; p < PE; p++) begin
							for(int unsigned  k = 0; k < SIMD; k++)  t[p*SIMD + k] = w[nf*PE + p][sf*SIMD + k];
						end
						for(int unsigned  j = 0; j < SPLIT; j++)  OQ.push_back(t[j*WSIMD +: WSIMD]);
					end
				end
			end
		end
	end

	// Input
	initial begin
		ivld = 0;
		idat = 'x;
		repeat(8) @(posedge clk);
		rst <= 0;
		@(posedge clk);
		while(IQ.size() > 0) begin
			ivld <= ($urandom()%4 != 0);
			idat <= IQ[0];
			@(posedge clk iff !ivld || irdy);
			if(ivld)  void'(IQ.pop_front());
		end
		ivld <= 0;
		idat <= 'x;
	end

	// Output
	int unsigned  Errors = 0;
	int unsigned  Outputs = 0;
	always_ff @(posedge clk) begin
		if(rst)  ordy <= 0;
		else begin
			ordy <= ($urandom()%4 != 0);
			if(ovld && ordy) begin
				if(OQ.size() == 0) begin
					$error("Spurious output %0x.", odat);
					Errors <= Errors + 1;
				end
				else begin
					automatic obeat_t  exp = OQ.pop_front();
					if(odat !== exp) begin
						$error("Output #%0d: %0x instead of %0x.", Outputs, odat, exp);
						Errors <= Errors + 1;
					end
				end
				Outputs <= Outputs + 1;
			end
		end
	end

	initial begin
		@(negedge rst);
		fork
			wait(OQ.size() == 0);
			repeat(MATRICES * (MH*MW*(N_REPS+1) + 100) * 8) @(posedge clk);
		join_any
		repeat(20) @(posedge clk);
		if((Errors == 0) && (OQ.size() == 0))  $display("RESULT PASS outputs=%0d", Outputs);
		else  $display("RESULT FAIL errors=%0d missing=%0d", Errors, OQ.size());
		$finish;
	end

endmodule : dynamic_load_axi_tb
