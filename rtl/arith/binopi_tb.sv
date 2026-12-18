/****************************************************************************
 * Copyright (C) 2026, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench for binopi.
 * @author	Shane Fleming <shane.fleming@amd.com>
 * @author	Thomas Keller <github@tafk.dev>
 ***************************************************************************/

module binopi_tb;
`default_nettype none

	localparam int unsigned  RUNS = 2459;
	typedef struct {
		string       op;
		int unsigned width;
		bit          sgn;
	} cfg_t;
	localparam int unsigned  TESTS = 12;
	localparam cfg_t  CFGS[TESTS] = '{
		'{ "ADD",  8, 0 },
		'{ "ADD",  8, 1 },
		'{ "ADD", 16, 0 },
		'{ "ADD", 16, 1 },
		'{ "SUB",  8, 0 },
		'{ "SUB",  8, 1 },
		'{ "SUB", 16, 0 },
		'{ "SUB", 32, 1 },
		'{ "SBR", 16, 0 },
		'{ "SBR", 32, 1 },
		'{ "MUL",  8, 0 },
		'{ "MUL", 16, 1 }
	};

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(12) @(posedge clk);
		rst <= 0;
	end

	// Test Instantiations
	bit [TESTS-1:0]  done = '0;
	always_comb begin
		if(&done) begin
			$display("RESULT PASS");
			$finish;
		end
	end
	initial begin
		#1ms;
		$display("RESULT FAIL: binopi watchdog");
		$fatal(1, "Incomplete tests: %b", done);
	end

	for(genvar  test = 0; test < TESTS; test++) begin : genTests
		localparam cfg_t  CFG = CFGS[test];
		localparam int unsigned  W = CFG.width;
		localparam bit  IS_MUL = (CFG.op == "MUL");
		localparam int unsigned  OW = IS_MUL? 2*W : W + 1;
		int unsigned  Compared = 0;

		function logic [OW-1:0] compute_ref(input logic [W-1:0]  av, input logic [W-1:0]  bv);
			if(CFG.sgn) begin
				unique case(CFG.op)
				"ADD":  return  OW'($signed(av) + $signed(bv));
				"SUB":  return  OW'($signed(av) - $signed(bv));
				"SBR":  return  OW'($signed(bv) - $signed(av));
				"MUL":  return  OW'($signed(av) * $signed(bv));
				endcase
			end
			else begin
				unique case(CFG.op)
				"ADD":  return  av + bv;
				"SUB":  return  av - bv;
				"SBR":  return  bv - av;
				"MUL":  return  av * bv;
				endcase
			end
		endfunction : compute_ref

		// DUT
		logic [W-1:0]  a_in;
		logic  avld;
		logic [W-1:0]  b_in;
		logic  bload;
		uwire [OW-1:0]  r_out;
		uwire  rvld;
		binopi #(.OP(CFG.op), .WIDTH(W), .SIGNED(CFG.sgn)) dut (
			.clk, .rst,
			.a(a_in), .avld,
			.b(b_in), .bload,
			.r(r_out), .rvld
		);

		initial begin
			assert($bits(dut.a) == W && $bits(dut.b) == W && $bits(dut.r) == OW)
				else $fatal(1, "Test #%0d: DUT formal width mismatch", test);
			$display("CHECK top=binopi_tb stage=sim config=unnamed case=%0d OP=%s WIDTH=%0d SIGNED=%0d a_bits=%0d b_bits=%0d result_bits=%0d",
				test, CFG.op, W, CFG.sgn, $bits(dut.a), $bits(dut.b), $bits(dut.r));
		end

		// Reference Queue
		logic [W-1:0]  B0;
		logic [OW-1:0]  Q[$];

		// Stimulus
		initial begin
			a_in = 'x;
			avld = 0;
			b_in = 'x;
			bload = 0;
			@(posedge clk iff !rst);

			if(IS_MUL) begin
				// MUL: b registered via bload, a presented with avld
				fork
					forever begin
						automatic logic [W-1:0]  val = $urandom();
						bload <= 1;
						b_in <= val;
						B0 <= val;
						@(posedge clk);
						bload <= 0;
						b_in <= 'x;
						while($urandom()%37 != 0) @(posedge clk);
					end
				join_none

				repeat(RUNS) begin
					while($urandom()%17 == 0) @(posedge clk);

					avld <= 1;
					a_in <= $urandom();
					@(posedge clk);
					Q.push_back(compute_ref(a_in, B0));
					avld <= 0;
					a_in <= 'x;
				end
			end
			else begin
				// ADD/SUB/SBR: both a and b read directly from ports
				repeat(RUNS) begin
					automatic logic [W-1:0]  av = $urandom();
					automatic logic [W-1:0]  bv = $urandom();
					while($urandom()%17 == 0) @(posedge clk);

					avld <= 1;
					a_in <= av;
					b_in <= bv;
					@(posedge clk);
					Q.push_back(compute_ref(av, bv));
					avld <= 0;
					a_in <= 'x;
					b_in <= 'x;
				end
			end

			repeat(7) @(posedge clk);
			assert(Q.size() == 0) else begin
				$error("Test #%0d: Missing output.", test);
				$stop;
			end
			assert(Compared == RUNS)
				else $fatal(1, "Test #%0d: Compared %0d of %0d elements", test, Compared, RUNS);
			$display("CHECK top=binopi_tb stage=sim config=unnamed case=%0d compared_elements=%0d expected=%0d", test, Compared, RUNS);
			done[test] = 1;
		end

		// Checker
		always_ff @(posedge clk iff rvld) begin
			automatic logic [OW-1:0]  exp_val;
			assert(Q.size) else begin
				$error("Test #%0d: Spurious output.", test);
				$stop;
			end
			exp_val = Q.pop_front();
			assert(r_out === exp_val) else begin
				$error(
					"Test #%0d: Output mismatch: %0h instead of %0h",
					test, r_out, exp_val
				);
				$stop;
			end
			Compared++;
		end

	end : genTests

`default_nettype wire
endmodule : binopi_tb
