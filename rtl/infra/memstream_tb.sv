/**
 * Copyright (c) 2023, Xilinx
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 */

module memstream_tb #(
	int unsigned  SETS = 3,
	int unsigned  DEPTH = 256,
	int unsigned  DATA_WIDTH = 32,
	bit  HIGH_PERFORMANCE = 0,
	bit  DISTRIBUTED = 0	// RAM_STYLE "distributed": the memory declared at a power of two
);

	localparam int unsigned  SET_BITS = SETS < 2? 1 : $clog2(SETS);

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst;

	// Configuration Interface
	logic [31:0]  config_address;
	logic  config_ce;
	logic  config_we;
	logic [DATA_WIDTH-1:0]  config_d0;
	uwire  config_rack;
	uwire [DATA_WIDTH-1:0]  config_q0;

	logic [SET_BITS-1:0]  sidx;
	logic  svld;
	uwire  srdy;

	// Streamed Output
	logic  ordy;
	uwire  ovld;
	uwire [DATA_WIDTH-1:0]  odat;

	// Cycle Counter
	int unsigned  Cycle = 0;
	always_ff @(posedge clk)  Cycle <= Cycle + 1;

	// AXI-Stream Protocol Check: a pending output must remain stable
	logic  Pend = 0;
	logic [DATA_WIDTH-1:0]  PDat = 'x;
	always_ff @(posedge clk) begin
		if(rst)  Pend <= 0;
		else begin
			if(Pend) begin
				assert(ovld && (odat == PDat)) else begin
					$error("Pending stream output withdrawn or modified.");
					$stop;
				end
			end
			Pend <= ovld && !ordy;
			PDat <= odat;
		end
	end

	initial begin
		config_address = 'x;
		config_ce = 0;
		config_we = 0;
		config_d0 = 'x;

		sidx = 'x;
		svld = 0;

		ordy = 0;

		rst = 1;
		repeat(16)  @(posedge clk);
		rst <= 0;

		// Write Parameters
		config_we <= 1;
		for(int unsigned  i = 0; i < SETS*DEPTH; i++) begin
			config_address <= i;
			config_d0 <= i;
			while($urandom()%59 == 0) @(posedge clk);

			config_ce <= 1;
			@(posedge clk);
			config_ce <= 0;
		end
		config_address <= 'x;
		config_d0 <= 'x;
		config_we <= 0;

		rst <= 1;
		@(posedge clk);
		rst <= 0;

		// One Round of Reading all Streams in Sequence
		ordy <= 1;
		if(SETS > 1) fork begin
			svld <= 1;
			for(int unsigned  s = 0; s < SETS; s++) begin
				sidx <= s;
				@(posedge clk iff srdy);
			end
			sidx <= 'x;
			svld <= 0;
		end join_none
		begin
			automatic int unsigned  t0;
			for(int unsigned  i = 0; i < SETS*DEPTH; i++) begin
				@(posedge clk iff ovld);
				if(i == 0)  t0 = Cycle;
				assert(odat == i) else begin
					$error("Unexpected output: %0d instead of %0d", odat, i);
					$stop;
				end
			end
			// Without backpressure, the stream must be delivered at full rate.
			$display("Unthrottled stream: %0d outputs in %0d cycles.", SETS*DEPTH, Cycle-t0+1);
			assert(Cycle-t0+1 == SETS*DEPTH) else begin
				$error("Stream not delivered at full rate.");
				$stop;
			end
		end
		ordy <= 0;

		// Full Parameter Readback
		fork
			begin	// Issue Read Requests
				config_ce <= 1;
				for(int unsigned  i = 0; i < SETS*DEPTH; i++) begin
					config_address <= i;
					@(posedge clk);
				end
				config_address <= 'x;
				config_ce <= 0;
			end
			begin	// Collect Replies
				for(int unsigned  i = 0; i < SETS*DEPTH; i++) begin
					@(posedge clk iff config_rack);
					assert(config_q0 == i) else begin
						$error("Readback mismatch: %0d instead of %0d", config_q0, i);
						$stop;
					end
				end
			end
		join

		repeat(6) @(posedge clk);

		// Reading Streams in reverse Order
		ordy <= 1;
		if(SETS > 1) fork begin
			svld <= 1;
			for(int unsigned  s = SETS; s-- > 0;) begin
				sidx <= s;
				@(posedge clk iff srdy);
			end
			sidx <= 'x;
			svld <= 0;
		end join_none
		for(int unsigned  s = SETS; s-- > 0;) begin
			for(int unsigned  i = 0; i < DEPTH; i++) begin
				automatic int unsigned  exp = s*DEPTH + i;
				@(posedge clk iff ovld);
				assert(odat == exp) else begin
					$error("Unexpected output: %0d instead of %0d", odat, exp);
					$stop;
				end
			end
		end
		ordy <= 0;

		// A few randomized Stream Reads with intermittent Read Backs
		if(1) begin
			automatic logic [DATA_WIDTH-1:0]  Q[$] = {};	// Read back reference
			automatic bit  term = 0;

			fork
				// Stream Output Checking
				begin
					repeat(7) begin
						automatic int unsigned  s = $urandom()%SETS;

						if(SETS > 1) fork begin
							sidx <= s;
							svld <= 1;
							@(posedge clk iff srdy);
							svld <= 0;
							sidx <= 'x;
						end join_none

						for(int unsigned  i = 0; i < DEPTH; i++) begin
							automatic int unsigned  exp = s*DEPTH + i;

							while($urandom()%7 == 0) @(posedge clk);
							ordy <= 1;
							@(posedge clk iff ovld);
							assert(odat == exp) else begin
								$error("Unexpected output: %0d instead of %0d", odat, exp);
								$stop;
							end
							ordy <= 0;
						end
					end
					term = 1;
				end

				// Intermittent Readbacks
				forever begin
					while($urandom() % 11) @(posedge clk);
					if(term)  break;

					config_ce <= 1;
					config_address <= $urandom() % (SETS*DEPTH);
					@(posedge clk);
					Q.push_back(config_address);
					config_ce <= 0;
					config_address <= 'x;
				end

				// Readback Checker
				forever begin
					if(Q.size()) begin
						automatic logic [DATA_WIDTH-1:0]  exp = Q.pop_front();
						@(posedge clk iff config_rack);
						assert(config_q0 == exp) else begin
							$error("Readback mismatch: %0d instead of %0d", config_q0, exp);
							$stop;
						end
					end
					else begin
						@(posedge clk);
						assert(!config_rack) else begin
							$error("Spurious readback reply.");
							$stop;
						end
						if(term)  break;
					end
				end
			join
		end

		$display("Test completed.");
		$finish;
	end

	memstream #(
		.SETS(SETS),
		.DEPTH(DEPTH),
		.WIDTH(DATA_WIDTH),
		.RAM_STYLE(DISTRIBUTED? "distributed" : "auto"),
		.HIGH_PERFORMANCE(HIGH_PERFORMANCE)
	) dut (
		.clk, .rst,

		.config_address,
		.config_ce,
		.config_we,
		.config_d0,
		.config_q0,
		.config_rack,

		.sidx, .svld, .srdy,
		.odat, .ovld, .ordy
	);

endmodule : memstream_tb
