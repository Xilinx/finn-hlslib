/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 ****************************************************************************
 * @brief	Self-checking testbench of colbuf_window.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  Runs every configuration over back-to-back frames whose elements carry
 *  their index, once with random input gaps and random output backpressure
 *  and once at full rate. Each output beat must carry element
 *  (g*KH + kh)*SIMD + s = element s of the column (oh*SH + kh,
 *  ow*SW + j*G + g) of its frame, beats in the order (oh, ow, nf, j); odat
 *  and ovld must hold while ordy is low, and no beat may be missing or
 *  extra. The full-rate run takes each beat R cycles after it appears (a
 *  consumer splitting each sub-beat into R beats of its own), reports the
 *  cycles of its last frame (CYCLES), in steady state, and checks them
 *  against those of FINN's model (generic CYCLES), recorded in the CFG
 *  table: Window(H, W, 1, KH, KW, SH, SW, 1, 1, 1, G, NF, split=R,
 *  colbuf=True).cycles() of finn/util/window.py with D entries per column
 *  buffer (colbuf_depth; 0: the default depth).
 *****************************************************************************/

module colbuf_window_check #(
	int unsigned  SIMD,
	int unsigned  H,
	int unsigned  W,
	int unsigned  KH,
	int unsigned  KW,
	int unsigned  SH,
	int unsigned  SW,
	int unsigned  G,
	int unsigned  NF,
	int unsigned  D,	// column buffer depth, 0: the default
	int unsigned  R,	// full rate: cycles per output beat
	int unsigned  CYCLES,	// expected cycles per frame at full rate
	bit  RANDOM = 1,	// 0: no input gaps nor backpressure, report the cycles
	int unsigned  FRAMES = 3,
	int unsigned  SEED = 1
)(
	input	logic  clk,
	input	logic  rst,
	output	logic  done,
	output	logic [31:0]  errors,
	output	logic [31:0]  beats
);

	localparam int unsigned  ELEM_WIDTH = 24;
	localparam int unsigned  IN_WIDTH  = SIMD * ELEM_WIDTH;
	localparam int unsigned  OUT_WIDTH = G * KH * IN_WIDTH;
	localparam int unsigned  S  = KW / G;
	localparam int unsigned  OH = (H - KH)/SH + 1;
	localparam int unsigned  OW = (W - KW)/SW + 1;
	localparam int unsigned  BEATS = OH * OW * NF * S;	// per frame
	localparam int unsigned  DEPTH = D? D : S + (SW+G-1)/G;

	logic [IN_WIDTH-1:0]  idat = 'x;
	logic  ivld = 0;
	uwire  irdy;
	uwire [OUT_WIDTH-1:0]  odat;
	uwire  ovld;
	logic  ordy = 0;

	colbuf_window #(
		.SIMD(SIMD), .ELEM_WIDTH(ELEM_WIDTH), .H(H), .W(W),
		.KH(KH), .KW(KW), .SH(SH), .SW(SW), .G(G), .NF(NF), .D(DEPTH)
	) dut (
		.clk, .rst,
		.idat, .ivld, .irdy,
		.odat, .ovld, .ordy
	);

	function automatic logic [ELEM_WIDTH-1:0] elem(int unsigned  f, int unsigned  h, int unsigned  w, int unsigned  s);
		return  ((f*H + h)*W + w)*SIMD + s + 1;
	endfunction : elem

	// Input feed
	initial begin
		automatic int unsigned  seed = SEED;
		@(posedge clk iff !rst);
		for(int unsigned  f = 0; f < FRAMES; f++) begin
			for(int unsigned  h = 0; h < H; h++) begin
				for(int unsigned  w = 0; w < W; w++) begin
					automatic logic [IN_WIDTH-1:0]  d;
					if(RANDOM) begin
						while($urandom(seed) % 3 == 0) begin
							seed++;
							@(posedge clk);
						end
						seed++;
					end
					for(int unsigned  s = 0; s < SIMD; s++)  d[s*ELEM_WIDTH +: ELEM_WIDTH] = elem(f, h, w, s);
					idat <= d;
					ivld <= 1;
					@(posedge clk iff irdy);
					ivld <= 0;
					idat <= 'x;
				end
			end
		end
	end

	// Output check
	int unsigned  Errors = 0;
	int unsigned  Cnt = 0;
	int unsigned  Cycle = 0;
	int unsigned  FirstAt[FRAMES];
	always_ff @(posedge clk)  Cycle <= Cycle + 1;
	logic  Done = 0;
	assign	done = Done;
	assign	errors = Errors;
	assign	beats = Cnt;

	initial begin
		automatic int unsigned  seed = SEED + 7919;
		@(posedge clk iff !rst);
		for(int unsigned  f = 0; f < FRAMES; f++) begin
			for(int unsigned  oh = 0; oh < OH; oh++) begin
				for(int unsigned  ow = 0; ow < OW; ow++) begin
					for(int unsigned  n = 0; n < NF; n++) begin
						for(int unsigned  j = 0; j < S; j++) begin
							automatic logic [OUT_WIDTH-1:0]  exp;
							for(int unsigned  g = 0; g < G; g++) begin
								for(int unsigned  kh = 0; kh < KH; kh++) begin
									for(int unsigned  s = 0; s < SIMD; s++) begin
										exp[((g*KH + kh)*SIMD + s)*ELEM_WIDTH +: ELEM_WIDTH] =
											elem(f, oh*SH + kh, ow*SW + j*G + g, s);
									end
								end
							end
							if(RANDOM) begin
								// hold a valid beat for a random while, which must not change it
								ordy <= 0;
								@(posedge clk iff ovld);
								while($urandom(seed) % 2) begin
									automatic logic [OUT_WIDTH-1:0]  held = odat;
									seed++;
									@(posedge clk);
									if(!ovld || (odat !== held)) begin
										if(Errors < 5)  $error("%m: output changed while stalled");
										Errors++;
									end
								end
								seed++;
								ordy <= 1;
								@(posedge clk iff ovld);
							end
							else begin
								// take each beat R cycles after it appears, as a
								// width split into R slices does
								if(R > 1) begin
									ordy <= 0;
									@(posedge clk iff ovld);
									repeat(R-2) @(posedge clk);
								end
								ordy <= 1;
								@(posedge clk iff ovld);
							end
							if((oh == 0) && (ow == 0) && (n == 0) && (j == 0))  FirstAt[f] = Cycle;
							if(odat !== exp) begin
								if(Errors < 5)  $error("%m: beat f%0d oh%0d ow%0d n%0d j%0d is %h, expected %h", f, oh, ow, n, j, odat, exp);
								Errors++;
							end
							Cnt++;
						end
					end
				end
			end
		end
		ordy <= 0;
		repeat(8) @(posedge clk);
		if(ovld) begin
			$error("%m: extra output beat");
			Errors++;
		end
		if(!RANDOM) begin
			// the last frame, in steady state as the model
			automatic int unsigned  per_frame = FirstAt[FRAMES-1] - FirstAt[FRAMES-2];
			$display("CYCLES H=%0d W=%0d KH=%0d KW=%0d SH=%0d SW=%0d G=%0d NF=%0d D=%0d R=%0d per_frame=%0d beats=%0d",
				H, W, KH, KW, SH, SW, G, NF, DEPTH, R, per_frame, BEATS);
			if(per_frame != CYCLES) begin
				$error("%m: %0d cycles per frame, the model expects %0d", per_frame, CYCLES);
				Errors++;
			end
		end
		Done <= 1;
	end

endmodule : colbuf_window_check


module colbuf_window_tb;

	localparam int unsigned  N_CFG = 23;
	// H, W, KH, KW, SH, SW, G, NF, SIMD, D (0: default), R, and the cycles
	// per frame at full rate of FINN's model: Window(H, W, 1, KH, KW, SH, SW,
	// 1, 1, 1, G, NF, split=R, colbuf=True).cycles() of finn/util/window.py
	// with colbuf_depth = D
	typedef int unsigned  cfg_t[12];
	localparam cfg_t  CFG[N_CFG] = '{
		'{  5,   6, 3,  3, 1,  1, 3, 1, 2,  0, 1,    30 },	// S = 1
		'{  6,  12, 3,  6, 1,  2, 3, 4, 2,  0, 1,   152 },	// cnv L1: CF = 2, S = 2, G does not divide SW
		'{  5,  20, 3, 12, 1,  4, 1, 5, 2,  0, 1,   540 },	// cnv L4: CF = 4, G = 1
		'{  5,  24, 3, 24, 1,  8, 3, 3, 1,  0, 1,   138 },	// INT8: CF = 8, S = 8
		'{  3,  48, 3, 48, 1, 16, 1, 2, 1,  0, 1,   144 },	// gtsrb L5: CF = 16, a single window per row
		'{  4,  36, 3, 24, 1,  8, 3, 2, 1,  0, 1,   154 },	// several windows per row, rotation
		'{  7,  15, 3,  9, 2,  3, 3, 2, 1,  0, 1,   111 },	// SH = 2, SW = G: no rotation
		'{  9,  14, 2,  4, 2,  2, 4, 1, 1,  0, 1,   126 },	// KH = 2, SH = 2, trailing row
		'{  3,  17, 1,  6, 1,  2, 2, 3, 1,  0, 1,   177 },	// KH = 1 (1D), trailing columns
		'{  6,  10, 3,  6, 3,  4, 2, 1, 3,  0, 1,    60 },	// SH = KH, SW = 4: windows without overlap
		'{  4,   9, 4,  9, 1,  3, 1, 2, 1,  0, 1,    36 },	// KH = H, G = 1, S = 9
		'{  5,  16, 3,  8, 1,  2, 4, 3, 2,  0, 1,   122 },	// G = 4, D = S + 1
		// CNV W2A2 at SIMD = 36, compute-bound: wider columns of E channels
		// split into R dot-product beats, deeper buffers to run ahead of the
		// band starts and frame ends
		'{ 32,  32, 3,  3, 1,  1, 3,   8, 3, 11, 1,  7200 },	// cnv L0: E = C = 3, D = S + W/G
		'{ 30, 120, 3, 12, 1,  4, 3,   1, 1,  0, 4, 12755 },	// cnv L1: E = 16, CF = 4, R = 4
		'{ 30, 120, 3, 12, 1,  4, 3,   1, 1, 32, 4, 12544 },	// ... D = 32
		'{ 14, 112, 3, 24, 1,  8, 3,   4, 1, 32, 2,  9216 },	// cnv L2: E = 8, CF = 8, R = 2, D = 32
		'{ 12, 192, 3, 48, 1, 16, 3,   4, 1, 32, 2, 12800 },	// cnv L3: E = 8, CF = 16, R = 2, D = 32
		'{  3,  96, 3, 96, 1, 32, 3, 128, 1, 64, 2,  8192 },	// cnv L5: E = 8, CF = 32, R = 2, D = 64
		'{  5,  12, 3,  6, 1,  2, 3, 3, 2,  6, 2,   144 },	// D = S + W/G: the input a band ahead
		'{  5,  12, 3,  6, 1,  2, 3, 3, 2, 14, 2,   144 },	// ... three bands ahead
		'{  7,  13, 3,  6, 2,  3, 2, 2, 1, 10, 3,   162 },	// ... SH = 2, rotation
		'{  9,   7, 2,  4, 1,  1, 2, 3, 1, 13, 3,   576 },	// ... G does not divide W
		'{  4,   6, 3,  6, 1,  6, 3, 2, 1,  0, 1,    24 }	// W = KW = SW: the default depth a band ahead
	};

	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;

	uwire [2*N_CFG-1:0]  done;
	uwire [31:0]  errors[2*N_CFG];
	uwire [31:0]  beats[2*N_CFG];
	for(genvar  i = 0; i < N_CFG; i++) begin : genCfg
		for(genvar  rnd = 0; rnd < 2; rnd++) begin : genRun
			colbuf_window_check #(
				.H(CFG[i][0]), .W(CFG[i][1]), .KH(CFG[i][2]), .KW(CFG[i][3]),
				.SH(CFG[i][4]), .SW(CFG[i][5]), .G(CFG[i][6]), .NF(CFG[i][7]), .SIMD(CFG[i][8]),
				.D(CFG[i][9]), .R(CFG[i][10]), .CYCLES(CFG[i][11]),
				.RANDOM(rnd), .SEED(1 + 2*i + rnd)
			) check (.clk, .rst, .done(done[2*i+rnd]), .errors(errors[2*i+rnd]), .beats(beats[2*i+rnd]));
		end : genRun
	end : genCfg

	initial begin
		automatic int unsigned  err = 0;
		automatic int unsigned  cnt = 0;
		repeat(4) @(posedge clk);
		rst <= 0;
		fork
			wait(&done);
			begin
				#20ms;
				$error("Timeout: done = %b", done);
			end
		join_any
		for(int unsigned  i = 0; i < 2*N_CFG; i++) begin
			err += errors[i];
			cnt += beats[i];
		end
		if((err == 0) && (&done))  $display("RESULT PASS checks=%0d", cnt);
		else  $display("RESULT FAIL errors=%0d", err);
		$finish;
	end

endmodule : colbuf_window_tb
