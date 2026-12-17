/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Automated testbench for spatial stream cropping.
 * @author	Oliver Cassidy <oliver.cassidy@amd.com>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Thomas Keller <github@tafk.dev>
 ***************************************************************************/

module crop_tb;
`default_nettype none

	//=== Global Control ====================================================
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(8) @(posedge clk);
		rst <= 0;
	end

	//=== Test Configurations ===============================================
	typedef struct {
		int unsigned  frames;
		int unsigned  h, w, cf, data_width;
		int unsigned  crop_n, crop_e, crop_s, crop_w;
		bit  throttle_in, throttle_out, check_throughput;
		int unsigned  stall;	// occasional output stalls of up to this many cycles
	} cfg_t;
	localparam int unsigned  TESTS = 9;
	localparam cfg_t  CFGS[TESTS] = '{
		'{ frames:97, h:1,  w:1,  cf:1, data_width:1,  crop_n:0, crop_e:0, crop_s:0, crop_w:0, throttle_in:1, throttle_out:1, check_throughput:0, stall:0 },
		'{ frames:31, h:4,  w:5,  cf:3, data_width:8,  crop_n:0, crop_e:0, crop_s:0, crop_w:0, throttle_in:0, throttle_out:0, check_throughput:1, stall:0 },
		'{ frames:23, h:7,  w:11, cf:3, data_width:32, crop_n:1, crop_e:2, crop_s:0, crop_w:3, throttle_in:1, throttle_out:1, check_throughput:0, stall:0 },
		'{ frames:19, h:6,  w:8,  cf:4, data_width:13, crop_n:0, crop_e:3, crop_s:2, crop_w:0, throttle_in:0, throttle_out:1, check_throughput:0, stall:0 },
		'{ frames:47, h:5,  w:7,  cf:1, data_width:17, crop_n:2, crop_e:3, crop_s:2, crop_w:3, throttle_in:1, throttle_out:1, check_throughput:0, stall:0 },
		'{ frames:53, h:2,  w:3,  cf:2, data_width:4,  crop_n:0, crop_e:2, crop_s:1, crop_w:0, throttle_in:1, throttle_out:1, check_throughput:0, stall:0 },
		'{ frames:11, h:17, w:13, cf:5, data_width:64, crop_n:3, crop_e:1, crop_s:4, crop_w:6, throttle_in:1, throttle_out:1, check_throughput:0, stall:0 },
		// Output stalls that outlast a run of discarded folds while both forwarding entries are occupied
		'{ frames:61, h:1,  w:3,  cf:1, data_width:8,  crop_n:0, crop_e:0, crop_s:0, crop_w:1, throttle_in:0, throttle_out:1, check_throughput:0, stall:12 },
		'{ frames:29, h:4,  w:5,  cf:2, data_width:9,  crop_n:1, crop_e:1, crop_s:1, crop_w:1, throttle_in:1, throttle_out:1, check_throughput:0, stall:48 }
	};

	bit [TESTS-1:0]  done = '0;
	uwire [31:0]  compared[TESTS];
	initial begin
		automatic int unsigned  total = 0;
		$display("CHECK top=crop_tb config=unnamed stage=sim tests=%0d", TESTS);
		wait(&done);
		foreach(compared[t])  total += compared[t];
		$display("RESULT PASS top=crop_tb config=unnamed stage=sim tests=%0d compared=%0d", TESTS, total);
		$finish;
	end

	//=== Parallel Test Instances ===========================================
	for(genvar  t = 0; t < TESTS; t++) begin : genTests
		localparam cfg_t  CFG = CFGS[t];
		localparam int unsigned  H  = CFG.h;
		localparam int unsigned  W  = CFG.w;
		localparam int unsigned  CF = CFG.cf;
		localparam int unsigned  DATA_WIDTH = CFG.data_width;
		localparam int unsigned  CROP_N = CFG.crop_n;
		localparam int unsigned  CROP_E = CFG.crop_e;
		localparam int unsigned  CROP_S = CFG.crop_s;
		localparam int unsigned  CROP_W = CFG.crop_w;
		localparam int unsigned  FRAMES = CFG.frames;

		localparam int unsigned  OUTPUT_H = H - CROP_N - CROP_S;
		localparam int unsigned  OUTPUT_W = W - CROP_W - CROP_E;
		localparam int unsigned  OUTPUT_BEATS = FRAMES * OUTPUT_H * OUTPUT_W * CF;
		int unsigned  Compared = 0;
		assign compared[t] = Compared;
		task automatic report_failure;
			$display(string'({"RESULT FAIL top=crop_tb config=unnamed stage=sim ",
				"test=%0d compared=%0d expected=%0d"}), t, Compared, OUTPUT_BEATS);
		endtask
		initial begin
			$display(string'({"CHECK top=crop_tb config=unnamed stage=sim ",
				"case=%0d frames=%0d h=%0d w=%0d cf=%0d data_width=%0d ",
				"crop_n=%0d crop_e=%0d crop_s=%0d crop_w=%0d stall=%0d ",
				"throttle_in=%0d throttle_out=%0d check_throughput=%0d expected=%0d"}),
				t, FRAMES, H, W, CF, DATA_WIDTH, CROP_N, CROP_E, CROP_S, CROP_W,
				CFG.stall, CFG.throttle_in, CFG.throttle_out, CFG.check_throughput,
				OUTPUT_BEATS);
		end

		typedef logic [DATA_WIDTH-1:0]  data_t;

		//--- DUT -----------------------------------------------------------
		logic   ivld;
		logic   ordy;
		uwire   irdy;
		uwire   ovld;
		data_t  idat;
		uwire data_t  odat;

		crop #(
			.H(H), .W(W), .CF(CF), .DATA_WIDTH(DATA_WIDTH),
			.CROP_N(CROP_N), .CROP_E(CROP_E),
			.CROP_S(CROP_S), .CROP_W(CROP_W)
		) dut (
			.clk, .rst,
			.irdy, .ivld, .idat,
			.ordy, .ovld, .odat
		);
		initial begin
			$display(string'({"CHECK top=crop_tb config=unnamed stage=sim ",
				"case=%0d formal_idat_bits=%0d formal_odat_bits=%0d data_width=%0d"}),
				t, $bits(dut.idat), $bits(dut.odat), DATA_WIDTH);
			assert($bits(dut.idat) == DATA_WIDTH && $bits(dut.odat) == DATA_WIDTH)
			else begin
				$error("Test #%0d: DUT formal widths differ from DATA_WIDTH %0d.",
					t, DATA_WIDTH);
				report_failure();
				$stop;
			end
		end

		//--- Input Driver & Reference Queue --------------------------------
		data_t  RefQ[$];
		bit  InputDone = 0;
		initial begin
			idat <= 'x;
			ivld <= 0;
			@(posedge clk iff !rst);

			for(int unsigned  frame = 0; frame < FRAMES; frame++) begin
				for(int unsigned  h = 0; h < H; h++) begin
					for(int unsigned  w = 0; w < W; w++) begin
						for(int unsigned  cf = 0; cf < CF; cf++) begin
							automatic data_t  dat;

							while(CFG.throttle_in && $urandom()%7 == 0)  @(posedge clk);
							void'(std::randomize(dat));
							idat <= dat;
							ivld <= 1;
							if(CROP_N <= h && h < H-CROP_S && CROP_W <= w && w < W-CROP_E)
								RefQ.push_back(dat);
							@(posedge clk iff irdy);
							idat <= 'x;
							ivld <= 0;
						end
					end
				end
			end
			InputDone = 1;
		end

		//--- Randomized Output Backpressure --------------------------------
		int unsigned  Stall = 0;
		always_ff @(posedge clk) begin
			if(rst) begin
				ordy  <= 0;
				Stall <= 0;
			end
			else if(Stall > 0)  Stall <= Stall - 1;
			else if(!ordy || ovld) begin
				if((CFG.stall > 0) && ($urandom()%11 == 0)) begin
					ordy  <= 0;
					Stall <= $urandom()%CFG.stall;
				end
				else  ordy <= !CFG.throttle_out || ($urandom()%5 != 0);
			end
		end

		//--- Output Checker ------------------------------------------------
		always_ff @(posedge clk iff !rst) begin

			if(CFG.check_throughput) begin
				static bit  hot = 0;
				if(!hot)  hot <= ovld;
				else if(RefQ.size()) begin
					assert(ovld) else begin
						$error("Test #%0d: Output bubble.", t);
						report_failure();
						$stop;
					end
				end
			end

			if(ovld && ordy) begin
				automatic data_t  exp;
				assert(RefQ.size() > 0) else begin
					$error("Test #%0d: Spurious output beat %0x.", t, odat);
					report_failure();
					$stop;
				end
				exp = RefQ.pop_front();
				Compared++;
				assert(odat === exp) else begin
					$error("Test #%0d: Output mismatch %0x instead of %0x after %0d comparisons.", t, odat, exp, Compared);
					report_failure();
					$stop;
				end
			end
		end

		// Timeout after Completed Input
		initial begin
			@(posedge clk iff InputDone);
			repeat(8 + 3*CFG.stall) @(posedge clk);
			assert(RefQ.size() == 0) else begin
				$error("Test #%0d: Missing %0d output beats.", t, RefQ.size());
				report_failure();
				$stop;
			end
			assert(Compared == OUTPUT_BEATS) else begin
				$error("Test #%0d: Compared %0d beats instead of %0d.", t, Compared, OUTPUT_BEATS);
				report_failure();
				$stop;
			end
			$display("CHECK top=crop_tb config=unnamed stage=sim case=%0d completed compared=%0d expected=%0d", t, Compared, OUTPUT_BEATS);
			done[t] = 1;
		end

		//--- Protocol and Progress Monitors --------------------------------
		data_t  HeldData = 'x;
		logic   Holding = 0;
		always_ff @(posedge clk) begin
			if(rst) begin
				HeldData <= 'x;
				Holding <= 0;
			end
			else begin
				if(Holding) begin
					assert(ovld && odat === HeldData) else begin
						$error("Test #%0d: Output changed under backpressure.", t);
						report_failure();
						$stop;
					end
				end
				Holding <= ovld && !ordy;
				HeldData <= odat;
			end
		end

		initial begin
			automatic int unsigned  idle = 0;

			@(posedge clk iff !rst);
			while(!done[t]) begin
				@(posedge clk);
				if((ivld && irdy) || (ovld && ordy))  idle = 0;
				else                                  idle++;
				assert(idle < 5000) else begin
					$error("Test #%0d: Watchdog timeout.", t);
					report_failure();
					$stop;
				end
			end
		end

	end : genTests

`default_nettype wire
endmodule : crop_tb
