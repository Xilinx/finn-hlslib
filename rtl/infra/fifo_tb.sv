/******************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench for consolidated FIFO.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Simon Gerber <simon.gerber@amd.com>
 *****************************************************************************/

module fifo_tb;
`default_nettype none
	localparam int unsigned  TXNS = 15317;
	localparam int unsigned  DATA_WIDTH = 13;
	typedef logic [DATA_WIDTH-1:0]  dat_t;

	//-----------------------------------------------------------------------
	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(16) @(posedge clk);
		rst <= 0;
	end

	//-----------------------------------------------------------------------
	// Test Configurations
	localparam int unsigned  TEST_COUNT = 19;
	localparam int unsigned  DEPTHS[TEST_COUNT] = '{
		2, 5, 17, 18, 32,       // shift: minimum, mid, SRL16/SRL32, capacity 33 upper end
		33, 34, 50, 65, 256,    // distributed: capacity 34 lower end, mid, capacity 257 upper end
		257, 258, 750, 2028,    // block: capacity 258 lower end, single/split, depth 2028 upper end
		2029, 2064, 2100, 4113, 4200  // ultra: depth 2029 lower end, single and split memories
	};

	bit [TEST_COUNT-1:0]  done = '0;
	always_comb begin
		if(&done) begin
			$display("RESULT PASS top=fifo_tb stage=sim data_width=%0d tests=%0d", DATA_WIDTH, TEST_COUNT);
			$finish;
		end
	end

	initial begin
		#100ms;
		$display("RESULT FAIL timeout done=%h", done);
		$fatal(1, "FIFO test timeout.");
	end

	//-----------------------------------------------------------------------
	// Parallel Test Instantiation
	for(genvar  t = 0; t < TEST_COUNT; t++) begin : genTests
		localparam int unsigned  DEPTH = DEPTHS[t];

		//- DUT -------------------------
		dat_t  idat;
		logic  ivld;
		uwire  irdy;
		uwire dat_t  odat;
		uwire  ovld;
		logic  ordy;
		uwire [$clog2(DEPTH+1):0]  count;
		uwire [$clog2(DEPTH+1):0]  maxcount;
		fifo #(
			.DATA_WIDTH(DATA_WIDTH),
			.DEPTH(DEPTH)
		) dut (
			.clk, .rst,
			.idat, .ivld, .irdy,
			.odat, .ovld, .ordy,
			.count, .maxcount
		);

		//- Deterministic Capacity and Drain -------------------------------
		localparam int unsigned  CAPACITY = DEPTH + 1;
		bit  FillDone = 0;
		int unsigned  ComparedFill = 0;
		int unsigned  ComparedRandom = 0;
		initial begin
			idat = 'x;
			ivld = 0;
			ordy = 0;
			@(posedge clk iff !rst);
			// Hold the output stalled and fill the advertised capacity first.
			for(int unsigned  i = 0; i < CAPACITY; i++) begin
				int unsigned  wait_cycles;
				idat <= dat_t'(i);
				ivld <= 1;
				wait_cycles = 0;
				do begin
					@(posedge clk);
					wait_cycles++;
					assert(irdy || wait_cycles < 2*DEPTH + 16) else
						$fatal(1, "Test #%0d (depth=%0d): Backpressure before advertised capacity, item=%0d.", t, DEPTH, i);
				end while(!irdy);
				// A gap after the first item leaves a bubble in a stalled read pipeline.
				if(i == 0) begin
					ivld <= 0;
					repeat(8) @(posedge clk);
				end
			end
			ivld <= 0;
			idat <= 'x;
			@(negedge clk);
			assert(count == CAPACITY && maxcount >= CAPACITY) else
				$fatal(1, "Test #%0d (depth=%0d): Capacity mismatch, count=%0d maxcount=%0d expected=%0d.", t, DEPTH, count, maxcount, CAPACITY);

			ordy <= 1;
			for(int unsigned  i = 0; i < CAPACITY; i++) begin
				@(posedge clk iff ovld);
				assert(odat === dat_t'(i)) else
					$fatal(1, "Test #%0d (depth=%0d): Fill output mismatch, got=%0x expected=%0x.", t, DEPTH, odat, dat_t'(i));
				ComparedFill++;
			end
			ordy <= 0;
			@(negedge clk);
			assert(count == 0 && !ovld) else
				$fatal(1, "Test #%0d (depth=%0d): Fill did not drain, count=%0d.", t, DEPTH, count);
			$display("Test #%0d (depth=%0d): Capacity %0d filled and drained.", t, DEPTH, CAPACITY);
			FillDone = 1;
		end

		//- Occupancy Contract ----------
		// irdy is registered, so a FIFO holding DEPTH items must still take a push.
		always_ff @(posedge clk) begin
			if(!rst) begin
				assert(irdy || (count > DEPTH)) else
					$fatal(1, "Test #%0d (depth=%0d): Backpressure at occupancy %0d within DEPTH.", t, DEPTH, count);
			end
		end

		//- Stimulus Feed ---------------
		dat_t         Q[$];
		int unsigned  BackCycles = 0;
		initial begin
			idat = 'x;
			ivld = 0;
			@(posedge clk iff FillDone);

			repeat(TXNS) begin
				static dat_t  dat = 0;

				if($urandom()%237 == 0) begin
					repeat(2*DEPTH + 4) begin
						@(posedge clk);
						if(!irdy) begin
							if(BackCycles > 0)  BackCycles--;
							else begin
								$error("Test #%0d (depth=%0d): Unwarranted backpressure.", t, DEPTH);
								$stop;
							end
						end
					end
				end
				while($urandom()%53 == 0)  @(posedge clk);

				idat <= dat;
				ivld <= 1;
				Q.push_back(dat++);
				forever @(posedge clk) begin
					if(irdy)  break;
					if(BackCycles > 0)  BackCycles--;
					else begin
						$error("Test #%0d (depth=%0d): Unwarranted backpressure.", t, DEPTH);
						$stop;
					end
				end
				idat <= 'x;
				ivld <= 0;
			end
		end

		//- Output Checker --------------
		initial begin
			ordy = 0;
			@(posedge clk iff FillDone);

			repeat(TXNS) begin
				automatic dat_t  exp;

				if($urandom()%173 == 0) begin
					repeat(2*DEPTH + 5) begin
						@(posedge clk);
						BackCycles++;
					end
				end
				while($urandom()%19 == 0) begin
					@(posedge clk);
					BackCycles++;
				end
				ordy <= 1;
				@(posedge clk iff ovld);
				assert(Q.size > 0) else begin
					$error("Test #%0d (depth=%0d): Spurious output.", t, DEPTH);
					$stop;
				end
				exp = Q.pop_front();
			ComparedRandom++;
				assert(odat === exp) else begin
					$error("Test #%0d (depth=%0d): Output mismatch: %0x instead of %0x.", t, DEPTH, odat, exp);
					$stop;
				end
				ordy <= 0;
			end

			// All TXNS items pushed and popped: the FIFO must have drained.
			repeat(4) @(posedge clk);
			assert(count == 0) else begin
				$error("Test #%0d (depth=%0d): FIFO not drained, count=%0d.", t, DEPTH, count);
				$stop;
			end
			assert(maxcount >= CAPACITY) else begin
				$error(
					"Test #%0d (depth=%0d): Advertised capacity never reached, maxcount=%0d.",
					t, DEPTH, maxcount
				);
				$stop;
			end

			assert(ComparedFill == CAPACITY && ComparedRandom == TXNS) else
				$fatal(1, "Test #%0d: Missing word comparisons.", t);
			$display("COMPARE PASS top=fifo_tb stage=sim depth=%0d data_width=%0d fill_words=%0d random_words=%0d maxcount=%0d", DEPTH, DATA_WIDTH, ComparedFill, ComparedRandom, maxcount);
			done[t] <= 1;
		end
	end : genTests

`default_nettype wire
endmodule : fifo_tb
