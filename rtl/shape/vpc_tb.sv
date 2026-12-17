/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Thomas Keller <github@tafk.dev>
 * @brief	Testbench for vpc.
 ***************************************************************************/

module vpc_tb;
`default_nettype none

	typedef struct {
		int unsigned  w;
		int unsigned  n;
		int unsigned  pi;
		int unsigned  po;
		bit  pad_zeros;
		bit  relax;
		bit  throttled;
	} cfg_t;
	localparam int unsigned  ROUNDS = 61;

	localparam int unsigned  TEST_COUNT = 36;
	localparam cfg_t  TESTS[TEST_COUNT] = '{
		//      W    N   PI   PO  PAD  RELAX  THROTTLED
		// genWire: PI0 == PO0 == 1
		'{      8,  12,   4,   4,  1,  0,  0 },	// GCD=4, PI0=1, PO0=1
		'{      5,   1,   1,   1,  1,  0,  1 },	// trivial: N=1

		// genSer: PO0 == 1, N0 <= PI0
		'{      4,   6,   6,   2,  1,  0,  0 },	// GCD=2, PI0=3, PO0=1, N0=3, N0==PI0
		'{      6,   3,   6,   2,  1,  1,  1 },	// GCD=2, PI0=3, PO0=1, N0=2, N0<PI0, RELAX
		'{      8,   2,   5,   1,  1,  0,  1 },	// GCD=1, PI0=5, PO0=1, N0=2, N0<PI0, FULL
		'{      5,   1,   3,   1,  1,  1,  0 },	// GCD=1, PI0=3, PO0=1, N0=1, RELAX
		'{      8,   2,   5,   1,  0,  0,  1 },	// PAD_ZEROS=0, FULL

		// genDes: PI0 == 1, N0 <= PO0
		'{      8,  20,   5,  20,  1,  1,  0 },	// GCD=5, PI0=1, PO0=4, N0=4, N0==PO0, RELAX
		'{      8,  20,   5,  20,  1,  0,  1 },	// GCD=5, PI0=1, PO0=4, N0=4, N0==PO0, FULL
		'{      8,   3,   1,   4,  1,  0,  0 },	// GCD=1, PI0=1, PO0=4, N0=3, N0<PO0, FULL
		'{      6,   2,   1,   5,  1,  1,  1 },	// GCD=1, PI0=1, PO0=5, N0=2, N0<PO0, RELAX
		'{      8,   3,   1,   4,  0,  0,  1 },	// PAD_ZEROS=0, N0<PO0

		// genSer via N0 reduction: PO0==1, NN>PI0 but NN%PI0==0 → N0=PI0
		'{      7,  24,  12,   4,  1,  1,  1 },	// GCD=4, PI0=3, PO0=1, NN=6→N0=3, RELAX
		'{      8,  16,   8,   4,  1,  0,  1 },	// GCD=4, PI0=2, PO0=1, NN=4→N0=2, FULL

		// genDes via N0 reduction: PI0==1, NN>PO0 but NN%PO0==0 → N0=PO0
		'{      6,   8,   1,   4,  1,  0,  0 },	// GCD=1, PI0=1, PO0=4, NN=8→N0=4, FULL
		'{      8,  16,   2,   8,  1,  1,  1 },	// GCD=2, PI0=1, PO0=4, NN=8→N0=4, RELAX
		'{      8,  16,   2,   8,  0,  0,  1 },	// GCD=2, PI0=1, PO0=4, NN=8→N0=4, PAD=0

		// genGeneric: all remaining (including cases where N0 reduction does not apply)
		'{      9,  10,   2,   4,  1,  0,  1 },	// PI0=1, PO0=2, N0=5>PO0, TRN
		'{     11,   7,   3,   5,  1,  0,  0 },	// PI0=3, PO0=5, TRN
		'{      7,  11,   5,   3,  1,  1,  1 },	// PI0=5, PO0=3, TRN, RELAX
		'{      6,   8,   1,   7,  1,  0,  1 },	// PI0=1, PO0=7, OLAST=1, TRN
		'{      5,   6,   3,   2,  1,  0,  1 },	// PI0=3, PO0=2, SIMPLE, OLAST=PO
		'{      8,   5,   2,   3,  1,  0,  1 },	// PI0=2, PO0=3, SIMPLE, OLAST=2
		'{      8,   5,   2,   3,  0,  0,  1 },	// PAD_ZEROS=0, SIMPLE
		'{      6,  60,   6,  10,  1,  0,  1 },	// PI0=3, PO0=5, NN=30→N0=15, reduced SIMPLE
		'{      8,   5,   2,   3,  1,  1,  1 },	// PI0=2, PO0=3, SIMPLE, RELAX

		// Non-integer width ratios without throttling.
		// These check data, padding and counts in genGeneric;
		// timing measurements below produce warnings only.
		'{      1,  96,  24,  32,  1,  0,  0 },	// PI0=3, PO0=4  (24→32 from regression report)
		'{      1,  96,  32,  24,  1,  0,  0 },	// PI0=4, PO0=3  (32→24 narrowing counterpart)
		'{      1,  24,   8,  12,  1,  0,  0 },	// PI0=2, PO0=3  (8→12 from report)
		'{      1, 143,  13,  11,  1,  0,  0 },	// PI0=13, PO0=11 (coprime from report)
		'{      8,   5,   2,   3,  1,  0,  0 },	// PI0=2, PO0=3, SIMPLE, non-throttled

		// Padded last beat hidden by the normalized vector length.
		'{      8,   5,   2,   2,  1,  0,  1 },	// wire-through, GCD=2
		'{      8,  11,   2,   4,  1,  0,  1 },	// deserialization, GCD=2
		'{      7,  11,   6,   2,  1,  0,  1 },	// serialization, GCD=2
		'{      8,  23,   4,   6,  1,  0,  1 },	// generic, GCD=2
		'{      6,   3,   6,   2,  1,  0,  1 }	// full-rate serializer, padded tail
	};

	//-----------------------------------------------------------------------
	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(8) @(posedge clk);
		rst <= 0;
	end

	bit [TEST_COUNT-1:0]  done = '0;
	uwire  stall_done;
	vpc_stall_test stall_test (.clk, .rst, .done(stall_done));
	always_comb begin
		if((&done) && stall_done) begin
			$display("RESULT PASS");
			$finish;
		end
	end

	initial begin
		#1ms;
		$display("RESULT FAIL");
		$fatal(1, "Timed out waiting for all vector conversions.");
	end

	//-----------------------------------------------------------------------
	// Parallel Test Instantiation
	for(genvar  t = 0; t < TEST_COUNT; t++) begin : genTests
		localparam cfg_t  CFG = TESTS[t];
		localparam int unsigned  W  = CFG.w;
		localparam int unsigned  N  = CFG.n;
		localparam int unsigned  PI = CFG.pi;
		localparam int unsigned  PO = CFG.po;
		localparam int unsigned  NI = (N + PI - 1) / PI;
		localparam int unsigned  NO = (N + PO - 1) / PO;

		typedef logic [W-1:0]  elem_t;

		// DUT
		logic  ivld;
		elem_t [PI-1:0]  idat;
		uwire  irdy;
		uwire  ovld;
		logic  ordy;
		uwire elem_t [PO-1:0]  odat;

		vpc #(
			.W(W), .N(N), .PI(PI), .PO(PO),
			.PAD_ZEROS(CFG.pad_zeros),
			.RELAX_THROUGHPUT(CFG.relax)
		) dut (
			.clk, .rst,
			.idat, .ivld, .irdy,
			.odat, .ovld, .ordy
		);

		// Deterministic test pattern.
		function automatic elem_t pattern(input int unsigned  vec, input int unsigned  elem);
			return elem_t'((t+1)*32'h9e37 + vec*32'h45d9 + elem*32'h1021 + (vec ^ elem));
		endfunction

		typedef elem_t [PO-1:0]  odat_t;
		typedef logic [PO-1:0]   chk_t;
		typedef struct {
			odat_t  dat;
			chk_t   chk;
		} exp_t;

		exp_t  ExpQ[$];
		int unsigned  TxCnt = 0;
		int unsigned  RxCnt = 0;
		int unsigned  DataChecks = 0;
		int unsigned  PaddingChecks = 0;
		int unsigned  HeldChecks = 0;

		task automatic report_checks();
			$display("CHECK RECEIPT top=vpc_tb config=unnamed stage=sim case=%0d data_elements=%0d padding_elements=%0d output_beats=%0d held_checks=%0d",
				t, DataChecks, PaddingChecks, RxCnt, HeldChecks);
		endtask : report_checks

		initial begin
			assert(($bits(dut.idat) == PI*W) && ($bits(dut.odat) == PO*W)) else begin
				$display("RESULT FAIL");
				$fatal(1, "[%0d] DUT port widths do not match the configured lane widths.", t);
			end
		end

		// Input Feed
		initial begin
			ivld = 0;
			idat = 'x;

			$display("CHECK START top=vpc_tb scope=%m config=unnamed stage=sim case=%0d W=%0d N=%0d PI=%0d PO=%0d NI=%0d NO=%0d pad=%0d relax=%0d throttled=%0d idat_bits=%0d odat_bits=%0d",
				t, W, N, PI, PO, NI, NO, CFG.pad_zeros, CFG.relax, CFG.throttled, $bits(dut.idat), $bits(dut.odat));
			@(posedge clk iff !rst);

			for(int unsigned  vec = 0; vec < ROUNDS; vec++) begin
				automatic elem_t  Vec[N];
				for(int unsigned  i = 0; i < N; i++)  Vec[i] = pattern(vec, i);

				// Build expected output beats.
				for(int unsigned  ob = 0; ob < NO; ob++) begin
					automatic exp_t  exp;
					exp.dat = 'x;
					exp.chk = '0;
					for(int unsigned  p = 0; p < PO; p++) begin
						automatic int unsigned  idx = ob*PO + p;
						if(idx < N) begin
							exp.dat[p] = Vec[idx];
							exp.chk[p] = 1;
						end
					end
					ExpQ.push_back(exp);
				end

				// Drive input beats.
				for(int unsigned  ib = 0; ib < NI; ib++) begin
					while(CFG.throttled && ($urandom()%7 == 0)) begin
						ivld <= 0;
						idat <= 'x;
						@(posedge clk);
					end

					for(int unsigned  p = 0; p < PI; p++) begin
						automatic int unsigned  idx = ib*PI + p;
						idat[p] <= (idx < N)? Vec[idx] : elem_t'('x);
					end
					ivld <= 1;

					do @(posedge clk); while(!irdy);
					TxCnt++;

					ivld <= 0;
					idat <= 'x;
				end
			end

			ivld <= 0;
			idat <= 'x;
		end

		// Output Checker
		always_ff @(posedge clk) begin
			if(rst) begin
				ordy <= 0;
				RxCnt <= 0;
				DataChecks = 0;
				PaddingChecks = 0;
			end
			else begin
				ordy <= !CFG.throttled || ($urandom()%5 != 0);

				if(ovld && ordy) begin
					automatic exp_t  exp;

					assert(ExpQ.size() > 0) else begin
						$display("RESULT FAIL");
						report_checks();
						$error("[%0d] Spurious output without queued reference.", t);
						$stop;
					end

					exp = ExpQ.pop_front();
					for(int unsigned  p = 0; p < PO; p++) begin
						if(exp.chk[p]) begin
							DataChecks++;
							assert(odat[p] === exp.dat[p]) else begin
								$display("RESULT FAIL");
								report_checks();
								$error("[%0d] Mismatch at beat=%0d lane=%0d: got %0h instead of %0h.", t, RxCnt, p, odat[p], exp.dat[p]);
								$stop;
							end
						end
						else if(CFG.pad_zeros) begin
							PaddingChecks++;
							assert(odat[p] === '0) else begin
								$display("RESULT FAIL");
								report_checks();
								$error("[%0d] Padding at beat=%0d lane=%0d: got %0h instead of 0.", t, RxCnt, p, odat[p]);
								$stop;
							end
						end
					end
					RxCnt <= RxCnt + 1;
				end
			end
		end

		// A stalled output beat must hold its data, padding included.
		logic   Held = 0;
		odat_t  HeldDat = 'x;
		always_ff @(posedge clk) begin
			if(rst) begin
				Held <= 0;
				HeldChecks = 0;
			end
			else begin
				if(Held) begin
					HeldChecks++;
					assert(ovld && (odat === HeldDat)) else begin
						$display("RESULT FAIL");
						report_checks();
						$error("[%0d] Output changed under backpressure: %0h -> %0h.", t, HeldDat, odat);
						$stop;
					end
				end
				Held    <= ovld && !ordy;
				HeldDat <= odat;
			end
		end

		// Timing diagnostics (skip first quarter as warm-up)
		localparam int unsigned  WARMUP = ROUNDS/4;
		int unsigned  RateT0   = 0;
		int unsigned  RateTxT0 = 0;
		int unsigned  RateT1   = 0;
		int unsigned  RateTxT1  = 0;

		int unsigned  CycCnt = 0;
		always_ff @(posedge clk) begin
			if(!rst)  CycCnt <= CycCnt + 1;
		end

		always_ff @(posedge clk) begin
			if(!rst && ovld && ordy) begin
				if(RxCnt == WARMUP*NO) begin
					RateT0   <= CycCnt;
					RateTxT0 <= TxCnt;
				end
				if(RxCnt == ROUNDS*NO - 1) begin
					RateT1  <= CycCnt;
					RateTxT1 <= TxCnt;
				end
			end
		end

		// Completion detection
		initial begin
			@(posedge clk iff !rst);
			wait(RxCnt == ROUNDS*NO);
			assert(ExpQ.size() == 0) else begin
				$display("RESULT FAIL");
				$error("[%0d] %0d expected beats remain.", t, ExpQ.size());
				$stop;
			end

			assert((DataChecks == ROUNDS*N) &&
				(PaddingChecks == (CFG.pad_zeros? ROUNDS*(NO*PO-N) : 0))) else begin
				$display("RESULT FAIL");
				report_checks();
				$fatal(1, "[%0d] Incorrect number of compared vector elements.", t);
			end
			assert(!CFG.throttled || (HeldChecks > 0)) else begin
				$display("RESULT FAIL");
				report_checks();
				$fatal(1, "[%0d] No held-output comparison in a throttled case.", t);
			end
			report_checks();

			// Report timing; the rate condition below warns only.
			begin
				automatic int unsigned  meas_ibeats = RateTxT1 - RateTxT0;
				automatic int unsigned  meas_obeats = (ROUNDS - WARMUP)*NO;
				automatic int unsigned  meas_cycles = RateT1 - RateT0 + 1;
				automatic real  cpi = real'(meas_cycles) / meas_ibeats;
				automatic real  cpo = real'(meas_cycles) / meas_obeats;
				$display("[%0d] PASS: %0d vectors, %0d output beats.  Rate: %.3f cyc/ibeat, %.3f cyc/obeat",
					t, ROUNDS, RxCnt, cpi, cpo);

				if(!CFG.throttled && !CFG.relax) begin
					// Each vector completes in exactly max(NI,NO) cycles.
					// meas_cycles has up to 3 cycles of measurement
					// overhead: +1 fence-post, ±1 snapshot alignment.
					localparam int unsigned  CYC_PER_VEC = (NI > NO)? NI : NO;
					localparam int unsigned  MEAS_VECS = ROUNDS - WARMUP;
					assert(meas_cycles <= MEAS_VECS * CYC_PER_VEC + 3) else
						$warning("[%0d] REGRESSION: %0d cycles for %0d vectors (expected %0d)  W=%0d N=%0d PI=%0d PO=%0d",
							t, meas_cycles, MEAS_VECS, MEAS_VECS * CYC_PER_VEC, W, N, PI, PO);
				end
			end

			done[t] = 1;
		end

	end : genTests

`default_nettype wire
endmodule : vpc_tb

/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas Keller <github@tafk.dev>
 * @brief	A serializer's padded tail stalled across the next input handshake.
 ***************************************************************************/

module vpc_stall_test (
	input  logic  clk,
	input  logic  rst,
	output bit    done = 0
);
`default_nettype none

	typedef logic [1:0][5:0]  beat_t;
	logic [5:0][5:0]  idat = 'x;
	logic  ivld = 0;
	uwire  irdy;
	uwire beat_t  odat;
	uwire  ovld;
	logic  ordy = 0;
	bit    Witness = 0;
	beat_t HeldDat;
	int unsigned DataChecks = 0;
	int unsigned PaddingChecks = 0;
	int unsigned HeldChecks = 0;
	int unsigned TailChecks = 0;

	vpc #(.W(6), .N(3), .PI(6), .PO(2)) dut (
		.clk, .rst, .idat, .ivld, .irdy, .odat, .ovld, .ordy
	);

	task automatic report_checks();
		$display("CHECK RECEIPT top=vpc_tb config=unnamed stage=sim case=stall_trace data_elements=%0d padding_elements=%0d held_elements=%0d overlap_tail_elements=%0d witness=%0d",
			DataChecks, PaddingChecks, HeldChecks, TailChecks, Witness);
	endtask : report_checks

	initial begin
		$display("CHECK START top=vpc_tb scope=%m config=unnamed stage=sim case=stall_trace W=6 N=3 PI=6 PO=2 idat_bits=%0d odat_bits=%0d", $bits(dut.idat), $bits(dut.odat));
		assert(($bits(dut.idat) == 36) && ($bits(dut.odat) == 12)) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Stall trace DUT port widths do not match its lane widths.");
		end
		@(negedge clk iff !rst);
		// A's lane 3 is unused, nonzero, and belongs to its padded tail.
		idat = '{6'h36, 6'h35, 6'h34, 6'h33, 6'h12, 6'h11};
		ivld = 1;
		ordy = 1;
		@(posedge clk);
		assert(ivld && irdy) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Missing witness: vector A was not accepted.");
		end

		@(negedge clk);
		ivld = 0;
		@(posedge clk);
		assert(ovld && ordy) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Missing witness: expected output handshake did not occur.");
		end
		DataChecks += 2;
		assert(odat === beat_t'({6'h12, 6'h11})) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Vector A's first pair was not consumed correctly.");
		end

		@(negedge clk);
		ordy = 0;
		idat = '{6'h26, 6'h25, 6'h24, 6'h23, 6'h22, 6'h21};
		ivld = 1;
		@(posedge clk);
		Witness = ovld && !ordy && ivld && irdy;
		assert(Witness) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Missing witness: vector B was not accepted while A's tail stalled.");
		end
		TailChecks += 2;
		assert(odat === beat_t'({6'h00, 6'h33})) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Vector A's tail was not padded before the overlap.");
		end
		HeldDat = odat;
		$display("Stall witness: vector B accepted while vector A's padded tail is held.");

		// Sample after the input handshake has changed the fill state.
		@(negedge clk);
		ivld = 0;
		repeat(3) begin
			assert(Witness && ovld && !ordy) else begin
				$display("RESULT FAIL");
				report_checks();
				$fatal(1, "Missing witness: the overlapped output tail was not stalled.");
			end
			HeldChecks += 2;
			assert(odat === HeldDat) else begin
				$display("RESULT FAIL");
				report_checks();
				$fatal(1, "Output changed under backpressure after accepting vector B: %0h -> %0h.", HeldDat, odat);
			end
			@(negedge clk);
		end

		ordy = 1;
		@(posedge clk);
		assert(ovld && ordy) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Missing witness: expected output handshake did not occur.");
		end
		DataChecks++;
		PaddingChecks++;
		assert(odat === HeldDat) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Vector A's held tail was not consumed correctly.");
		end
		@(posedge clk);
		assert(ovld && ordy) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Missing witness: expected output handshake did not occur.");
		end
		DataChecks += 2;
		assert(odat === beat_t'({6'h22, 6'h21})) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Vector B's first pair was not consumed correctly.");
		end
		@(posedge clk);
		assert(ovld && ordy) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Missing witness: expected output handshake did not occur.");
		end
		DataChecks++;
		PaddingChecks++;
		assert(odat === beat_t'({6'h00, 6'h23})) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Vector B's tail was not padded correctly.");
		end
		@(negedge clk);
		ordy = 0;
		assert(!ovld) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Unexpected output after both vectors drained.");
		end
		assert((DataChecks == 6) && (PaddingChecks == 2) &&
			(HeldChecks == 6) && (TailChecks == 2) && Witness) else begin
			$display("RESULT FAIL");
			report_checks();
			$fatal(1, "Stall trace compared an incorrect number of elements.");
		end
		report_checks();
		$display("Stall trace PASS: two vectors, four output beats, overlap witnessed.");
		done = 1;
	end

endmodule : vpc_stall_test
`default_nettype wire
