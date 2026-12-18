/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench for ONNX Where with timing measurement.
 * @author	Oliver Cassidy <oliver.cassidy@amd.com>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Thomas Keller <github@tafk.dev>
 ***************************************************************************/

module where_case #(
	int unsigned  ID = 0,
	int unsigned  DATA_WIDTH = 8,
	int unsigned  PE = 2,
	int unsigned  NDIMS = 2,

	int unsigned  OUT_SHAPE[NDIMS]  = '{ default: 1 },
	int unsigned  COND_SHAPE[NDIMS] = '{ default: 1 },
	int unsigned  X_SHAPE[NDIMS]    = '{ default: 1 },
	int unsigned  Y_SHAPE[NDIMS]    = '{ default: 1 },

	int unsigned  ROUNDS = 4,

	bit  THROTTLE_COND = 1,
	bit  THROTTLE_X = 1,
	bit  THROTTLE_Y = 1,
	bit  THROTTLE_OUT = 1,
	bit  FORCE_OUT_BACKPRESSURE = 0,
	int unsigned  OUT_BACKPRESSURE_PERIOD = 3,
	int unsigned  OUT_BACKPRESSURE_CYCLES = 4
)(
	input	logic  clk,
	input	logic  rst,
	output	logic  done
);
`default_nettype none

	import where_tb_pkg::*;

	localparam int unsigned  COND_ELEMS = product(COND_SHAPE, NDIMS);
	localparam int unsigned  X_ELEMS    = product(X_SHAPE, NDIMS);
	localparam int unsigned  Y_ELEMS    = product(Y_SHAPE, NDIMS);
	localparam int unsigned  OUT_ELEMS  = product(OUT_SHAPE, NDIMS);

	localparam int unsigned  COND_PE = (COND_SHAPE[NDIMS-1] == 1)? 1 : PE;
	localparam int unsigned  X_PE = (X_SHAPE[NDIMS-1] == 1)? 1 : PE;
	localparam int unsigned  Y_PE = (Y_SHAPE[NDIMS-1] == 1)? 1 : PE;

	typedef logic [DATA_WIDTH-1:0]  dat_t;
	typedef logic [COND_PE-1:0]  cond_word_t;
	typedef dat_t [X_PE-1:0]  x_word_t;
	typedef dat_t [Y_PE-1:0]  y_word_t;
	typedef dat_t [PE-1:0]  out_word_t;

	//-----------------------------------------------------------------------
	// DUT
	logic  cvld;
	uwire  crdy;
	cond_word_t  cdat;
	logic  xvld;
	uwire  xrdy;
	x_word_t  xdat;
	logic  yvld;
	uwire  yrdy;
	y_word_t  ydat;
	logic  ordy;
	uwire  ovld;
	uwire out_word_t  odat;

	where #(
		.DATA_WIDTH(DATA_WIDTH),
		.PE(PE),
		.NDIMS(NDIMS),
		.OUT_SHAPE(OUT_SHAPE),
		.COND_SHAPE(COND_SHAPE),
		.X_SHAPE(X_SHAPE),
		.Y_SHAPE(Y_SHAPE)
	) dut (
		.clk, .rst,
		.cdat, .cvld, .crdy,
		.xdat, .xvld, .xrdy,
		.ydat, .yvld, .yrdy,
		.odat, .ovld, .ordy
	);

	//-----------------------------------------------------------------------
	int unsigned  Compared = 0;

	initial begin
		assert($bits(dut.cdat) == COND_PE &&
			$bits(dut.xdat) == X_PE * DATA_WIDTH &&
			$bits(dut.ydat) == Y_PE * DATA_WIDTH &&
			$bits(dut.odat) == PE * DATA_WIDTH) else begin
			$display("RESULT FAIL");
			$error("DUT port widths do not match the configured lanes.");
			$stop;
		end
	end

	// Per-round element-granularity reference storage
	bit    CRef[ROUNDS][COND_ELEMS];
	dat_t  XRef[ROUNDS][X_ELEMS];
	dat_t  YRef[ROUNDS][Y_ELEMS];

	//=== Timing Measurement ================================================
	int unsigned  CycCnt = 0;
	always_ff @(posedge clk)  CycCnt <= CycCnt + 1;

	int unsigned  FirstInputCyc;
	int unsigned  OutputStartCyc[ROUNDS];

	initial begin
		done = 0;
		$display(
			"[%0d] where: DATA_WIDTH=%0d PE=%0d NDIMS=%0d ROUNDS=%0d elems c/x/y/out=%0d/%0d/%0d/%0d",
			ID, DATA_WIDTH, PE, NDIMS, ROUNDS, COND_ELEMS, X_ELEMS, Y_ELEMS, OUT_ELEMS
		);
	end

	//=== Condition Feed ====================================================
	initial begin
		cdat = 'x;
		cvld = 0;
		@(posedge clk iff !rst);
		for(int unsigned  r = 0; r < ROUNDS; r++) begin
			for(int unsigned  i = 0; i < COND_ELEMS; i += COND_PE) begin
				automatic cond_word_t  v;
				void'(std::randomize(v));
				while(THROTTLE_COND && (($urandom()%7) == 0)) @(posedge clk);
				cdat <= v;
				cvld <= 1;
				@(posedge clk iff crdy);
				foreach(v[p])  CRef[r][i + p] = v[p];
				if(r == 0 && i == 0)  FirstInputCyc = CycCnt;
				cvld <= 0;
				cdat <= 'x;
			end
		end
	end

	//=== X Feed ============================================================
	initial begin
		xdat = 'x;
		xvld = 0;
		@(posedge clk iff !rst);
		for(int unsigned  r = 0; r < ROUNDS; r++) begin
			for(int unsigned  i = 0; i < X_ELEMS; i += X_PE) begin
				automatic x_word_t  v;
				void'(std::randomize(v));
				while(THROTTLE_X && (($urandom()%9) == 0)) @(posedge clk);
				xdat <= v;
				xvld <= 1;
				@(posedge clk iff xrdy);
				foreach(v[p])  XRef[r][i + p] = v[p];
				xvld <= 0;
				xdat <= 'x;
			end
		end
	end

	//=== Y Feed ============================================================
	initial begin
		ydat = 'x;
		yvld = 0;
		@(posedge clk iff !rst);
		for(int unsigned  r = 0; r < ROUNDS; r++) begin
			for(int unsigned  i = 0; i < Y_ELEMS; i += Y_PE) begin
				automatic y_word_t  v;
				void'(std::randomize(v));
				while(THROTTLE_Y && (($urandom()%11) == 0)) @(posedge clk);
				ydat <= v;
				yvld <= 1;
				@(posedge clk iff yrdy);
				foreach(v[p])  YRef[r][i + p] = v[p];
				yvld <= 0;
				ydat <= 'x;
			end
		end
	end

	//=== Output Checker with Timing ========================================
	initial begin
		ordy = 0;
		@(posedge clk iff !rst);

		for(int unsigned  r = 0; r < ROUNDS; r++) begin
			automatic int unsigned  idx[NDIMS] = '{ default: 0 };

			for(int unsigned  i = 0; i < OUT_ELEMS; i += PE) begin
				while(THROTTLE_OUT && (($urandom()%13) == 0)) @(posedge clk);
				if(FORCE_OUT_BACKPRESSURE && OUT_BACKPRESSURE_PERIOD > 0 &&
					(((i/PE) % OUT_BACKPRESSURE_PERIOD) == (OUT_BACKPRESSURE_PERIOD-1))) begin
					repeat(OUT_BACKPRESSURE_CYCLES) @(posedge clk);
				end
				ordy <= 1;
				@(posedge clk iff ovld);
				ordy <= 0;

				// Record cycle of first output beat per round
				if(i == 0)  OutputStartCyc[r] = CycCnt;

				assert(!$isunknown(odat)) else begin
					$display("RESULT FAIL");
					$error("[%0d] R%0d Unknown output at element %0d.", ID, r, i);
					$stop;
				end
				for(int unsigned  lane = 0; lane < PE; lane++) begin
					automatic dat_t  exp = CRef[r][flat_idx(idx, COND_SHAPE, NDIMS)]?
						XRef[r][flat_idx(idx, X_SHAPE, NDIMS)] :
						YRef[r][flat_idx(idx, Y_SHAPE, NDIMS)];
					assert(odat[lane] == exp) else begin
						$display("RESULT FAIL");
						$error("[%0d] R%0d Output mismatch at element %0d lane %0d: got %0h expected %0h.",
							ID, r, i, lane, odat[lane], exp);
						$stop;
					end
					Compared++;
					advance_idx(idx, OUT_SHAPE, NDIMS);
				end

			end
		end

		// Report timing
		begin
			automatic int unsigned  l0 = OutputStartCyc[0] - FirstInputCyc;
			automatic int unsigned  total_span = OutputStartCyc[ROUNDS-1] - OutputStartCyc[0];
			automatic int unsigned  ii = (ROUNDS > 1)? total_span / (ROUNDS-1) : OUT_ELEMS/PE;
			$display(
				"[%0d] TIMING: L0=%0d  II=%0d  OUT_WORDS=%0d  (T(n) ~ n*%0d + %0d)",
				ID, l0, ii, OUT_ELEMS/PE, ii, l0
			);
		end

		@(posedge clk);
		assert(Compared == ROUNDS * OUT_ELEMS) else begin
			$display("RESULT FAIL");
			$error("Where comparison count does not match the configured elements.");
			$stop;
		end
		$display("COMPARE PASS instance=%m case=%0d compared=%0d expected=%0d output_bits=%0d",
			ID, Compared, ROUNDS * OUT_ELEMS, $bits(dut.odat));
		$display("[%0d] Completed %0d rounds.", ID, ROUNDS);
		done <= 1;
	end

`default_nettype wire
endmodule : where_case

module where_tb;
	initial $display("TEST START top=where_tb config=unnamed stage=sim");
`default_nettype none

	//------------------------------------------------------------------------
	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(8) @(posedge clk);
		rst <= 0;
	end

	//------------------------------------------------------------------------
	// Parallel Test Instances
	localparam int unsigned  TEST_CNT = 12;
	bit [TEST_CNT-1:0]  done = '0;
	initial begin
		#100us;
		$display("RESULT FAIL");
		$fatal(1, "Where watchdog expired with incomplete cases: %b.", ~done);
	end
	always_comb begin
		if(&done) begin
			$display("RESULT PASS");
			$finish;
		end
	end

	where_case #(
		.ID(0), .DATA_WIDTH(8), .PE(2), .NDIMS(2),
		.OUT_SHAPE('{ 3, 4 }),
		.COND_SHAPE('{ 3, 4 }),
		.X_SHAPE('{ 3, 4 }),
		.Y_SHAPE('{ 3, 4 })
	) test0 (.clk, .rst, .done(done[0]));

	where_case #(
		.ID(1), .DATA_WIDTH(13), .PE(4), .NDIMS(2),
		.OUT_SHAPE('{ 2, 8 }),
		.COND_SHAPE('{ 1, 1 }),
		.X_SHAPE('{ 2, 8 }),
		.Y_SHAPE('{ 1, 1 }),
		.THROTTLE_COND(0), .THROTTLE_Y(0)
	) test1 (.clk, .rst, .done(done[1]));

	where_case #(
		.ID(2), .DATA_WIDTH(16), .PE(2), .NDIMS(3),
		.OUT_SHAPE('{ 2, 3, 4 }),
		.COND_SHAPE('{ 1, 3, 1 }),
		.X_SHAPE('{ 2, 1, 4 }),
		.Y_SHAPE('{ 2, 3, 4 })
	) test2 (.clk, .rst, .done(done[2]));

	where_case #(
		.ID(3), .DATA_WIDTH(32), .PE(4), .NDIMS(3),
		.OUT_SHAPE('{ 2, 3, 8 }),
		.COND_SHAPE('{ 2, 1, 8 }),
		.X_SHAPE('{ 1, 3, 8 }),
		.Y_SHAPE('{ 2, 1, 1 }),
		.THROTTLE_OUT(0)
	) test3 (.clk, .rst, .done(done[3]));

	where_case #(
		.ID(4), .DATA_WIDTH(7), .PE(4), .NDIMS(4),
		.OUT_SHAPE('{ 2, 2, 3, 8 }),
		.COND_SHAPE('{ 1, 2, 1, 1 }),
		.X_SHAPE('{ 2, 1, 3, 8 }),
		.Y_SHAPE('{ 1, 1, 1, 1 })
	) test4 (.clk, .rst, .done(done[4]));

	where_case #(
		.ID(5), .DATA_WIDTH(1), .PE(1), .NDIMS(4),
		.OUT_SHAPE('{ 2, 2, 2, 1 }),
		.COND_SHAPE('{ 1, 1, 1, 1 }),
		.X_SHAPE('{ 2, 2, 2, 1 }),
		.Y_SHAPE('{ 1, 1, 1, 1 }),
		.THROTTLE_X(0)
	) test5 (.clk, .rst, .done(done[5]));

	where_case #(
		.ID(6), .DATA_WIDTH(11), .PE(2), .NDIMS(3),
		.OUT_SHAPE('{ 2, 3, 4 }),
		.COND_SHAPE('{ 1, 3, 1 }),
		.X_SHAPE('{ 1, 1, 4 }),
		.Y_SHAPE('{ 2, 1, 1 }),
		.THROTTLE_COND(0)
	) test6 (.clk, .rst, .done(done[6]));

	where_case #(
		.ID(7), .DATA_WIDTH(24), .PE(4), .NDIMS(1),
		.OUT_SHAPE('{ 8 }),
		.COND_SHAPE('{ 8 }),
		.X_SHAPE('{ 1 }),
		.Y_SHAPE('{ 8 }),
		.THROTTLE_X(0)
	) test7 (.clk, .rst, .done(done[7]));

	where_case #(
		.ID(8), .DATA_WIDTH(32), .PE(4), .NDIMS(4),
		.OUT_SHAPE('{ 1, 2, 4, 8 }),
		.COND_SHAPE('{ 1, 1, 1, 8 }),
		.X_SHAPE('{ 1, 2, 4, 8 }),
		.Y_SHAPE('{ 1, 2, 4, 8 }),
		.THROTTLE_COND(0), .THROTTLE_X(0), .THROTTLE_Y(0), .THROTTLE_OUT(0),
		.FORCE_OUT_BACKPRESSURE(1),
		.OUT_BACKPRESSURE_PERIOD(2),
		.OUT_BACKPRESSURE_CYCLES(5)
	) test8 (.clk, .rst, .done(done[8]));

	//------------------------------------------------------------------------
	// Timing measurement (no throttle, 8 rounds)
	where_case #(
		.ID(9), .DATA_WIDTH(16), .PE(2), .NDIMS(3), .ROUNDS(8),
		.OUT_SHAPE('{ 2, 3, 4 }),
		.COND_SHAPE('{ 1, 3, 1 }),
		.X_SHAPE('{ 2, 1, 4 }),
		.Y_SHAPE('{ 2, 3, 4 }),
		.THROTTLE_COND(0), .THROTTLE_X(0), .THROTTLE_Y(0), .THROTTLE_OUT(0)
	) test9 (.clk, .rst, .done(done[9]));

	where_case #(
		.ID(10), .DATA_WIDTH(8), .PE(4), .NDIMS(4), .ROUNDS(8),
		.OUT_SHAPE('{ 2, 2, 3, 8 }),
		.COND_SHAPE('{ 1, 2, 1, 1 }),
		.X_SHAPE('{ 2, 1, 3, 8 }),
		.Y_SHAPE('{ 1, 1, 1, 1 }),
		.THROTTLE_COND(0), .THROTTLE_X(0), .THROTTLE_Y(0), .THROTTLE_OUT(0)
	) test10 (.clk, .rst, .done(done[10]));

	where_case #(
		.ID(11), .DATA_WIDTH(8), .PE(2), .NDIMS(2), .ROUNDS(8),
		.OUT_SHAPE('{ 3, 4 }),
		.COND_SHAPE('{ 3, 4 }),
		.X_SHAPE('{ 3, 4 }),
		.Y_SHAPE('{ 3, 4 }),
		.THROTTLE_COND(0), .THROTTLE_X(0), .THROTTLE_Y(0), .THROTTLE_OUT(0)
	) test11 (.clk, .rst, .done(done[11]));

`default_nettype wire
endmodule : where_tb
