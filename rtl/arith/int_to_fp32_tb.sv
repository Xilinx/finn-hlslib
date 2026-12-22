/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench for int_to_fp32.
 * @author	Shane Fleming <shane.fleming@amd.com>
 * @author	Thomas Keller <github@tafk.dev>
 ***************************************************************************/

module int_to_fp32_tb;
`default_nettype none

	localparam int unsigned  RANDOM_RUNS = 10000;

	typedef struct {
		int unsigned  width;
		bit           sgn;
	} cfg_t;
	localparam int unsigned  NUM_TESTS = 10;
	localparam cfg_t         CFGS[NUM_TESTS] = '{
		'{  1, 0 },
		'{  1, 1 },
		'{  2, 0 },
		'{  2, 1 },
		'{  8, 0 },
		'{  8, 1 },
		'{ 16, 0 },
		'{ 24, 1 },
		'{ 32, 0 },
		'{ 48, 1 }
	};

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;

	// Test Instantiations
	bit [NUM_TESTS-1:0]  done = '0;
	always_comb begin
		if(&done) begin
			$display("RESULT PASS");
			$finish;
		end
	end
	for(genvar  test = 0; test < NUM_TESTS; test++) begin : genTests
		localparam cfg_t         CFG    = CFGS[test];
		localparam int unsigned  WIDTH  = CFG.width;
		localparam bit           SIGNED = CFG.sgn;
		localparam longint unsigned  EXPECTED = WIDTH <= 16? (64'd1 << WIDTH) :
			RANDOM_RUNS + 3 + (SIGNED? 2 : 0) + WIDTH-1 + (WIDTH > 24? 3 : 0);
		longint unsigned  Compared = 0;

		// DUT
		logic [WIDTH-1:0]  ival;
		uwire       [31:0]  fval;

		int_to_fp32 #(.WIDTH(WIDTH), .SIGNED(SIGNED)) dut (.ival, .fval);

		initial begin
			assert($bits(dut.ival) == WIDTH && $bits(dut.fval) == 32)
				else $fatal(1, "Test #%0d: DUT formal width mismatch", test);
			$display("CHECK top=int_to_fp32_tb stage=sim config=unnamed case=%0d WIDTH=%0d SIGNED=%0d input_bits=%0d output_bits=%0d",
				test, WIDTH, SIGNED, $bits(dut.ival), $bits(dut.fval));
		end

		// Reference: truncate the integer magnitude to 24 significant bits.
		// Its conversion is then exact, so host floating-point rounding is irrelevant.
		function automatic logic [31:0] ref_bits(input logic [WIDTH-1:0]  v);
			logic [WIDTH-1:0]  mag;
			bit  neg;
			int unsigned  significant;
			shortreal  exact;
			neg = SIGNED && v[WIDTH-1];
			mag = neg? -v : v;
			significant = 0;
			for(int unsigned  i = 0; i < WIDTH; i++)
				if(mag[i])  significant = i + 1;
			if(significant > 24) begin
				for(int unsigned  i = 0; i < significant - 24; i++)  mag[i] = 0;
			end
			exact = shortreal'($unsigned(mag));
			return  $shortrealtobits(neg? -exact : exact);
		endfunction

		// Apply stimulus and check the exact round-toward-zero bit pattern.
		task automatic apply_and_check(input logic [WIDTH-1:0]  v);
			automatic logic [31:0]  exp_bits;
			ival = v;
			#1;
			exp_bits = ref_bits(v);
			assert(fval === exp_bits) else begin
				$error("Test #%0d (WIDTH=%0d,SIGNED=%0d): v=%0d dut=%08x exp=%08x",
					test, WIDTH, SIGNED, v, fval, exp_bits);
				$stop;
			end
			Compared++;
		endtask

		// Stimulus
		initial begin
			ival = '0;
			@(posedge clk);

			if(WIDTH <= 16) begin
				// Exhaustive
				for(longint i = 0; i < (longint'(1) << WIDTH); i++)
					apply_and_check(WIDTH'(i));
			end
			else begin
				// Corner cases
				apply_and_check('0);
				apply_and_check(WIDTH'(1));
				apply_and_check('1);
				if(SIGNED) begin
					apply_and_check({1'b0, {(WIDTH-1){1'b1}}});	// signed max
					apply_and_check({1'b1, {(WIDTH-1){1'b0}}});	// signed min
				end
				for(int unsigned p = 1; p < WIDTH; p++)
					apply_and_check(WIDTH'(longint'(1) << p));
				if(WIDTH > 24) begin
					apply_and_check(WIDTH'((longint'(1) << 24) - 1));
					apply_and_check(WIDTH'(longint'(1) << 24));
					apply_and_check(WIDTH'((longint'(1) << 24) + 1));
				end

				// Random
				repeat(RANDOM_RUNS) begin
					automatic logic [WIDTH-1:0]  v;
					void'(std::randomize(v));
					apply_and_check(v);
				end
			end

			assert(Compared == EXPECTED)
				else $fatal(1, "Test #%0d: Compared %0d of %0d elements", test, Compared, EXPECTED);
			$display("CHECK top=int_to_fp32_tb stage=sim config=unnamed case=%0d compared_elements=%0d expected=%0d", test, Compared, EXPECTED);
			done[test] = 1;
		end

	end : genTests

`default_nettype wire
endmodule : int_to_fp32_tb
