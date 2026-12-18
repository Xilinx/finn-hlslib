/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench for the dot-product cores' lane sums.
 * @author	Thomas Keller <github@tafk.dev>
 * @details
 *  Stationary weights whose values are narrow within their type bound each
 *  output's sum to a range. ACCU_WIDTH holds that range and, on the
 *  lane-sliced core, is at least the product width. Non-negative ranges
 *  may be read unsigned. Frames reach every output's extremes, also split
 *  across the SIMD elements in opposite directions,
 *  and add random and all-zero activations. Every output is compared with
 *  the exact sum.
 *
 *  As dotp_axi drives them, the cores run on zero beats from the start:
 *  rst does not clear the compressor trees, enabled cycles do. An output
 *  with an unknown bit is a mismatch. Every case runs to its end and
 *  reports its compared outputs and mismatches; the lane-sliced cases also
 *  report the core's lane offsets, its widest low and high parts and the
 *  widths of its shared sum wires. Prints a final RESULT line.
 ***************************************************************************/

module dotp_accu_tb;
`default_nettype none

	// Weight styles: values narrow within the weight type
	typedef enum int unsigned {
		MIXED,	// in [-3, 3], density falling with the output index: outputs of different reach
		SPARSE,	// a single +1 or -1 per output: its range is one activation's
		NONNEG,	// in {0, 1, 2}
		ONES,	// all 1: the widest sums of the activations
		ZERO	// all 0: ACCU_WIDTH 1
	} style_e;

	typedef struct {
		bit  int8;	// core: 0 dotp, 1 dotp_8sx9_dsp58 (activation broadcasting)
		int unsigned  version;
		int unsigned  pe;
		int unsigned  simd;
		int unsigned  nf;	// beats per frame
		int unsigned  weight_width;
		int unsigned  activation_width;
		bit  signed_activations;
		bit  narrow_weights;
		bit  tree;	// reduction, 0: compressor, 1: adder tree
		style_e  style;
		bit  unsigned_read;	// ACCU_WIDTH is the unsigned width, p read unsigned
	} cfg_t;
	localparam int unsigned  TEST_COUNT = 13;
	localparam cfg_t  TESTS[TEST_COUNT] = '{
		'{ 0, 1,  3, 4,    3, 8,  8, 0, 0, 0, MIXED,  0 },	// 2 lanes, 2 pipes (last partial)
		'{ 0, 1,  7, 5,    2, 4,  8, 0, 0, 1, SPARSE, 0 },	// 2 lanes, 4 pipes
		'{ 0, 1,  6, 4,    1, 6,  8, 0, 0, 0, NONNEG, 1 },
		'{ 0, 2,  5, 3,    4, 8,  6, 1, 1, 0, SPARSE, 0 },
		'{ 0, 2,  2, 8,    2, 6,  6, 0, 0, 1, NONNEG, 1 },
		'{ 0, 2,  4, 2,    2, 4,  4, 0, 1, 0, ZERO,   0 },
		'{ 0, 2,  2, 1, 2100, 2, 17, 0, 1, 0, ONES,   0 },	// top lane clipped by P below ACCU_WIDTH
		'{ 0, 2,  2, 2, 1100, 2, 17, 0, 1, 1, ONES,   1 },	// the same, read unsigned
		'{ 0, 3,  3, 2,    2, 6,  8, 0, 1, 0, MIXED,  0 },
		'{ 0, 3,  2, 6,    3, 8,  8, 0, 0, 1, NONNEG, 1 },
		'{ 0, 3, 10, 5,    3, 3,  3, 0, 1, 1, SPARSE, 0 },	// 5 lanes, 2 pipes
		'{ 1, 3,  2, 3,    3, 8,  8, 1, 0, 0, MIXED,  0 },
		'{ 1, 3,  3, 9,    2, 8,  8, 0, 0, 0, NONNEG, 1 }
	};

	//-----------------------------------------------------------------------
	// Stationary weights and the ranges they bound
	function automatic int weight(input cfg_t  cfg, input int unsigned  pe, input int unsigned  k);
		automatic int  wmax = 2**(cfg.weight_width-1) - 1;
		unique case(cfg.style)
		MIXED: begin
			automatic int  m = wmax < 3? wmax : 3;
			if(k % (pe+1) != 0)  return  0;
			return  ((k/(pe+1) + pe) % 2? -1 : 1) * (1 + (k+pe) % m);
		end
		SPARSE:  return  k != pe % (cfg.nf*cfg.simd)? 0 : pe % 2? -1 : 1;
		NONNEG: begin
			automatic int  m = wmax < 2? wmax : 2;
			return  (k+pe) % (m+1);
		end
		ONES:  return  1;
		ZERO:  return  0;
		endcase
	endfunction : weight

	function automatic longint act_lo(input cfg_t  cfg);
		return  cfg.signed_activations? -(longint'(1) << (cfg.activation_width-1)) : 0;
	endfunction : act_lo
	function automatic longint act_hi(input cfg_t  cfg);
		return  (longint'(1) << (cfg.activation_width - cfg.signed_activations)) - 1;
	endfunction : act_hi

	// Smallest ACCU_WIDTH holding every output's range [lo, hi]
	function automatic int unsigned accu_width(input cfg_t  cfg);
		automatic longint  lo = 0;
		automatic longint  hi = 0;
		automatic int unsigned  res = 1;
		for(int unsigned  pe = 0; pe < cfg.pe; pe++) begin
			automatic longint  l = 0;
			automatic longint  h = 0;
			for(int unsigned  k = 0; k < cfg.nf*cfg.simd; k++) begin
				automatic longint  w = weight(cfg, pe, k);
				automatic longint  x = w * act_lo(cfg);
				automatic longint  y = w * act_hi(cfg);
				l += x < y? x : y;
				h += x < y? y : x;
			end
			if(l < lo)  lo = l;
			if(h > hi)  hi = h;
		end
		if(cfg.unsigned_read) begin
			if(lo < 0) begin
				$error("Unsigned reading of a range with negative values.");
				$finish;
			end
			while(hi > (longint'(1) << res) - 1)  res++;
		end
		else begin
			while((lo < -(longint'(1) << (res-1))) || (hi > (longint'(1) << (res-1)) - 1))  res++;
		end
		return  res;
	endfunction : accu_width

	//-----------------------------------------------------------------------
	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		$display("dotp_accu_tb: simulation begin cases=%0d", TEST_COUNT);
		repeat(16) @(posedge clk);
		rst <= 0;
	end

	int unsigned  Errors = 0;
	int unsigned  TotalCompared = 0;
	bit [TEST_COUNT-1:0]  done = '0;
	always_comb begin
		if(&done) begin
			if(Errors == 0)  $display("RESULT PASS compared_elements=%0d", TotalCompared);
			else             $display("RESULT FAIL errors=%0d compared_elements=%0d", Errors, TotalCompared);
			$finish;
		end
	end

	//-----------------------------------------------------------------------
	// Parallel Test Instantiation
	for(genvar  t = 0; t < TEST_COUNT; t++) begin : genTests
		localparam cfg_t  CFG = TESTS[t];
		localparam int unsigned  PE   = CFG.pe;
		localparam int unsigned  SIMD = CFG.simd;
		localparam int unsigned  K    = CFG.nf * SIMD;
		localparam int unsigned  RANGE_WIDTH = accu_width(CFG);
		localparam int unsigned  FLOOR = CFG.weight_width + CFG.activation_width - CFG.signed_activations;
		localparam int unsigned  ACCU_WIDTH = !CFG.int8 && RANGE_WIDTH < FLOOR? FLOOR : RANGE_WIDTH;
		localparam int unsigned  FRAMES = 4*PE + 9;	// per output: max, min, two splits; 8 random; 1 zero
		typedef logic signed [CFG.weight_width    -1:0]  weight_t;
		typedef logic        [CFG.activation_width-1:0]  activation_t;

		// DUT
		logic  en;
		logic  last;
		logic  zero;
		weight_t [PE-1:0][SIMD-1:0]  w;
		activation_t     [SIMD-1:0]  a;
		uwire  vld;
		uwire [PE-1:0][ACCU_WIDTH-1:0]  p;
		if(!CFG.int8) begin : genDotp
			dotp #(
				.VERSION(CFG.version),
				.LANES(PE), .SIMD(SIMD),
				.X_WIDTH         (CFG.weight_width),
				.Y_WIDTH         (CFG.activation_width),
				.ACCU_WIDTH      (ACCU_WIDTH),
				.Y_SIGNED(CFG.signed_activations),
				.X_NARROW        (CFG.narrow_weights),
				.COMPRESSOR(!CFG.tree)
			) dut (
				.clk, .rst, .en,
				.last, .zero, .x(w), .y(a),
				.vld, .p
			);
			initial begin
				assert($bits(dut.x) == PE*SIMD*CFG.weight_width &&
				       $bits(dut.y) == SIMD*CFG.activation_width &&
				       $bits(dut.p) == PE*ACCU_WIDTH) else begin
					$error("Test #%0d: Unexpected formal port widths on dotp.", t);
					$display("RESULT FAIL");
					$stop;
				end
				$display("Test #%0d: dotp formal bits x=%0d y=%0d p=%0d", t, $bits(dut.x), $bits(dut.y), $bits(dut.p));
				$display("Test #%0d: dotp lane offsets %p, widest lane parts LO_WIDTH_MAX=%0d HI_WIDTH_MAX=%0d, shared sum wires lo4=%0d hi4=%0d bits",
					t, dut.OFFSETS, dut.LO_WIDTH_MAX, dut.HI_WIDTH_MAX, $bits(dut.genPipes[0].lo4[0]), $bits(dut.genPipes[0].hi4[0]));
			end
		end : genDotp
		else begin : genInt8
			uwire weight_t [PE*SIMD-1:0]  wf;
			for(genvar  pe = 0; pe < PE; pe++) begin
				for(genvar  s = 0; s < SIMD; s++)  assign  wf[SIMD*pe + s] = w[pe][s];
			end
			dotp_8sx9_dsp58 #(
				.ACTIVATION_BROADCASTING(1),
				.PE(PE), .SIMD(SIMD),
				.ACTIVATION_WIDTH(CFG.activation_width),
				.WEIGHT_WIDTH    (CFG.weight_width),
				.ACCU_WIDTH      (ACCU_WIDTH),
				.SIGNED_ACTIVATIONS(CFG.signed_activations)
			) dut (
				.clk, .rst, .en,
				.last, .zero, .w(wf), .a,
				.vld, .p
			);
			initial begin
				assert($bits(dut.w) == PE*SIMD*CFG.weight_width &&
				       $bits(dut.a) == SIMD*CFG.activation_width &&
				       $bits(dut.p) == PE*ACCU_WIDTH) else begin
					$error("Test #%0d: Unexpected formal port widths on dotp_8sx9_dsp58.", t);
					$display("RESULT FAIL");
					$stop;
				end
				$display("Test #%0d: dotp_8sx9_dsp58 formal bits w=%0d a=%0d p=%0d", t, $bits(dut.w), $bits(dut.a), $bits(dut.p));
			end
		end : genInt8

		longint  Q[$];	// expected outputs, PE per frame
		int unsigned  Checks = 0;	// frames
		int unsigned  Compared = 0;	// scalar outputs
		int unsigned  Mismatches = 0;	// unknown or wrong outputs
		int unsigned  Unknowns = 0;

		// Input Feed
		initial begin
			$display("Test #%0d: top=dotp_accu_tb core=%0s VERSION=%0d PE=%0d SIMD=%0d NF=%0d",
				t, CFG.int8? "dotp_8sx9_dsp58" : "dotp", CFG.version, PE, SIMD, CFG.nf);
			$display("Test #%0d: WEIGHT_WIDTH=%0d ACTIVATION_WIDTH=%0d SIGNED_ACTIVATIONS=%0d NARROW_WEIGHTS=%0d tree=%0d style=%0d unsigned_read=%0d",
				t, CFG.weight_width, CFG.activation_width, CFG.signed_activations, CFG.narrow_weights, CFG.tree, CFG.style, CFG.unsigned_read);
			$display("Test #%0d: ACCU_WIDTH=%0d read %0s (WEIGHT_WIDTH + ACTIVATION_WIDTH - SIGNED_ACTIVATIONS = %0d)",
				t, ACCU_WIDTH, CFG.unsigned_read? "unsigned" : "signed", FLOOR);
			// Zero beats through reset and the DSP startup recovery
			en = 1;
			last = 0;
			zero = 1;
			w = 'x;
			a = 'x;
			@(posedge clk iff !rst);
			repeat(24) @(posedge clk);

			for(int unsigned  f = 0; f < FRAMES; f++) begin
				automatic longint  x[K];

				// Activations: toward an output's maximum (up) or minimum, in all or in
				// alternate SIMD elements (split), random, or zero
				if(f < 4*PE) begin
					automatic int unsigned  tp = f / 4;
					automatic bit  up    = f % 2 == 0;
					automatic bit  split = f % 4 >= 2;
					foreach(x[k]) begin
						automatic int  ww = weight(CFG, tp, k);
						automatic bit  hi = (ww > 0) == (up != (split && (k % SIMD) % 2 == 1));
						x[k] = ww == 0? 0 : hi? act_hi(CFG) : act_lo(CFG);
					end
				end
				else if(f < FRAMES-1) begin
					foreach(x[k])  x[k] = act_lo(CFG) + longint'($urandom() % (act_hi(CFG) - act_lo(CFG) + 1));
				end
				else  foreach(x[k])  x[k] = 0;

				for(int unsigned  pe = 0; pe < PE; pe++) begin
					automatic longint  s = 0;
					foreach(x[k])  s += weight(CFG, pe, k) * x[k];
					Q.push_back(s);
				end

				for(int unsigned  b = 0; b < CFG.nf; b++) begin
					// Gaps: a stalled cycle (dotp only; dotp_axi drives the INT8 core with en = 1)
					// or a zero beat that must add nothing
					while(1) begin
						automatic int unsigned  r = $urandom() % 16;
						if((r == 0) && !CFG.int8) begin
							en <= 0;
							last <= 'x;
							zero <= 'x;
							w <= 'x;
							a <= 'x;
						end
						else if(r == 1) begin
							en <= 1;
							last <= 0;
							zero <= 1;
							w <= 'x;
							a <= 'x;
						end
						else  break;
						@(posedge clk);
					end
					en <= 1;
					last <= b == CFG.nf-1;
					zero <= 0;
					for(int unsigned  pe = 0; pe < PE; pe++) begin
						for(int unsigned  s = 0; s < SIMD; s++)  w[pe][s] <= weight(CFG, pe, b*SIMD + s);
					end
					for(int unsigned  s = 0; s < SIMD; s++)  a[s] <= x[b*SIMD + s];
					@(posedge clk);
				end
			end
			en <= 1;
			last <= 0;
			zero <= 1;
			w <= 'x;
			a <= 'x;
			repeat(64) @(posedge clk);

			assert(Q.size == 0) else begin
				$error("Test #%0d: Missing %0d outputs.", t, Q.size/PE);
				Errors++;
			end
			assert(Checks == FRAMES && Compared == PE*FRAMES) else begin
				$error("Test #%0d: Compared %0d scalar elements in %0d frames instead of %0d in %0d.", t, Compared, Checks, PE*FRAMES, FRAMES);
				Errors++;
			end
			$display("Test #%0d: compared_elements=%0d expected_elements=%0d frames=%0d mismatches=%0d unknown=%0d",
				t, Compared, PE*FRAMES, Checks, Mismatches, Unknowns);
			TotalCompared += Compared;
			done[t] = 1;
		end

		// Output Checker
		always @(posedge clk iff !rst) begin
			if(en && vld) begin
				if(Q.size < PE) begin
					$error("Test #%0d: Spurious output: %0p.", t, p);
					Errors++;
				end
				else begin
					for(int unsigned  pe = 0; pe < PE; pe++) begin
						automatic longint  exp = Q.pop_front();
						automatic longint  got;
						Compared++;
						// The two-state cast below would read unknown bits as zeros.
						if($isunknown(p[pe])) begin
							$error("Test #%0d: Output #%0d of frame #%0d is unknown (%b) instead of %0d.", t, pe, Checks, p[pe], exp);
							Unknowns++;
							Mismatches++;
							Errors++;
						end
						else begin
							got = CFG.unsigned_read? longint'($unsigned(p[pe])) : longint'($signed(p[pe]));
							assert(got == exp) else begin
								$error("Test #%0d: Output #%0d of frame #%0d is %0d instead of %0d.", t, pe, Checks, got, exp);
								Mismatches++;
								Errors++;
							end
						end
					end
					Checks <= Checks + 1;
				end
			end
		end

	end : genTests

`default_nettype wire
endmodule : dotp_accu_tb
