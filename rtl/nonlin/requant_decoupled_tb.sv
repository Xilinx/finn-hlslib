/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Thomas Keller <github@tafk.dev>
 * @brief	Testbench for requant_decoupled.
 ***************************************************************************/

module requant_decoupled_tb;
	initial $display("TEST START top=requant_decoupled_tb config=unnamed stage=sim");
`default_nettype none

	localparam int unsigned  ROUNDS = 257;
	localparam int unsigned  PIPELINE_LATENCY = 4;
	localparam int unsigned  C = 6;

	typedef struct {
		int unsigned  version;
		int unsigned  pe;
		int unsigned  k;
		int unsigned  n;
		shortreal  scales[C];
		shortreal  biases[C];
		bit  throttled;
		bit  signed_out;
		bit  full_shift_window;
	} cfg_t;

	localparam int unsigned  TEST_CNT = 14;
	localparam cfg_t  TESTS[TEST_CNT] = '{
		// Unsigned tests
		'{ version: 1, pe: 1, k: 12, n: 8,  // 12 scale mantissa bits
		   scales: '{ 0.079986572265625, 0.16998291015625, 0.3001708984375, 0.580322265625, 0.699951171875, 0.949951171875 },
		   biases: '{ 11.296875, 7.7109375, 3.90234375, 0.30029296875, -1.701171875, -3.30078125 },
		   throttled: 1, signed_out: 0, full_shift_window: 0 },
		'{ version: 2, pe: 2, k: 16, n: 6,  // 8 scale mantissa bits
		   scales: '{ 0.034912109375, 0.06982421875, 0.10986328125, 0.2314453125, 0.470703125, 0.85546875 },
		   biases: '{ 0.2998046875, 1.10546875, 1.69921875, 2.8984375, 3.7109375, 4.296875 },
		   throttled: 1, signed_out: 0, full_shift_window: 0 },
		'{ version: 3, pe: 3, k: 10, n: 5,  // 14 scale mantissa bits
		   scales: '{ 1.0999755859375, 0.85003662109375, 0.450042724609375, 0.2299957275390625, 0.1300201416015625, 0.06999969482421875 },
		   biases: '{ -3.69921875, -1.900390625, 0.30029296875, 1.701171875, 3.30078125, 5.1015625 },
		   throttled: 0, signed_out: 0, full_shift_window: 0 },
		'{ version: 1, pe: 6, k: 8, n: 4,  // 16 scale mantissa bits
		   scales: '{ 0.45000457763671875, 0.33000946044921875, 0.26999664306640625, 0.18999862670898438, 0.13000106811523438, 0.07000160217285156 },
		   biases: '{ 0.30029296875, 0.7001953125, 0.9013671875, 1.302734375, 1.701171875, 2.10546875 },
		   throttled: 0, signed_out: 0, full_shift_window: 0 },
		'{ version: 2, pe: 2, k: 14, n: 7,  // 10 scale mantissa bits
		   scales: '{ 0.190185546875, 0.37060546875, 0.5302734375, 0.7099609375, 0.9501953125, 1.302734375 },
		   biases: '{ -2.69921875, -1.302734375, 0.30029296875, 1.099609375, 2.90234375, 4.3046875 },
		   throttled: 1, signed_out: 0, full_shift_window: 0 },
		'{ version: 3, pe: 3, k: 11, n: 6,  // 13 scale mantissa bits
		   scales: '{ 0.019001007080078125, 0.03701019287109375, 0.0700225830078125, 0.130035400390625, 0.27008056640625, 0.5301513671875 },
		   biases: '{ 4.7109375, 3.30078125, 2.90234375, 1.701171875, 0.9013671875, 0.30029296875 },
		   throttled: 0, signed_out: 0, full_shift_window: 0 },
		'{ version: 1, pe: 1, k: 9, n: 5,  // 15 scale mantissa bits
		   scales: '{ 1.29998779296875, 0.950042724609375, 0.709991455078125, 0.4499969482421875, 0.23000335693359375, 0.11000442504882812 },
		   biases: '{ -0.9013671875, -0.30029296875, 0.0, 0.30029296875, 0.7001953125, 1.302734375 },
		   throttled: 1, signed_out: 0, full_shift_window: 0 },
		// Signed tests
		'{ version: 1, pe: 2, k: 12, n: 8,  // 12 scale mantissa bits
		   scales: '{ 0.23004150390625, 0.530029296875, 0.13006591796875, 0.710205078125, 0.070037841796875, 0.949951171875 },
		   biases: '{ -14.296875, -7.1015625, 0.30029296875, 3.69921875, 6.8984375, -10.703125 },
		   throttled: 1, signed_out: 1, full_shift_window: 0 },
		'{ version: 2, pe: 3, k: 10, n: 5,  // 14 scale mantissa bits
		   scales: '{ 0.450042724609375, 0.2299957275390625, 0.11000823974609375, 0.06999969482421875, 0.53009033203125, 0.269989013671875 },
		   biases: '{ -3.69921875, -1.900390625, 0.30029296875, 1.701171875, 3.30078125, -3.10546875 },
		   throttled: 0, signed_out: 1, full_shift_window: 0 },
		'{ version: 3, pe: 1, k: 14, n: 7,  // 10 scale mantissa bits
		   scales: '{ 0.130126953125, 0.27001953125, 0.5302734375, 1.052734375, 0.0699462890625, 0.03497314453125 },
		   biases: '{ -29.34375, -14.703125, 0.30029296875, 7.1015625, 13.921875, 27.71875 },
		   throttled: 1, signed_out: 1, full_shift_window: 0 },
		// Wide multiplier operands and high-bit input truncation
		'{ version: 1, pe: 2, k: 20, n: 8,
		   scales: '{ 0.0001220703125, -0.0001220703125, 0.000244140625,
		              -0.000244140625, 0.00048828125, -0.00048828125 },
		   biases: '{ 0.25, 1.25, 2.25, 3.25, 4.25, 5.25 },
		   throttled: 1, signed_out: 0, full_shift_window: 0 },
		'{ version: 2, pe: 3, k: 24, n: 8,
		   scales: '{ 0.00000762939453125, -0.00000762939453125,
		              0.0000152587890625, -0.0000152587890625,
		              0.000030517578125, -0.000030517578125 },
		   biases: '{ -2.25, -1.25, -0.25, 0.25, 1.25, 2.25 },
		   throttled: 0, signed_out: 1, full_shift_window: 1 },
		'{ version: 1, pe: 2, k: 30, n: 8,
		   scales: '{ 0.00000762939453125, -0.00000762939453125,
		              0.0000152587890625, -0.0000152587890625,
		              0.000030517578125, -0.000030517578125 },
		   biases: '{ -2.25, -1.25, -0.25, 0.25, 1.25, 2.25 },
		   throttled: 1, signed_out: 1, full_shift_window: 0 },
		'{ version: 3, pe: 3, k: 30, n: 8,
		   scales: '{ 0.00000762939453125, -0.00000762939453125,
		              0.0000152587890625, -0.0000152587890625,
		              0.000030517578125, -0.000030517578125 },
		   biases: '{ -2.25, -1.25, -0.25, 0.25, 1.25, 2.25 },
		   throttled: 0, signed_out: 1, full_shift_window: 1 }
	};

	//-----------------------------------------------------------------------
	// Clock and Reset Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(8) @(posedge clk);
		rst <= 0;
	end

	//-----------------------------------------------------------------------
	// Parallel Instances Running Individual Tests
	bit [TEST_CNT-1:0]  done = '0;
	always_comb begin
		if(&done) begin
			$display("RESULT PASS");
			$finish;
		end
	end

	for(genvar  i = 0; i < TEST_CNT; i++) begin : genDUTs
		localparam cfg_t  CFG = TESTS[i];
		localparam int unsigned  VERSION = CFG.version;
		localparam int unsigned  PE = CFG.pe;
		localparam int unsigned  K = CFG.k;
		localparam int unsigned  N = CFG.n;
		localparam int unsigned  CF = C/PE;
		localparam bit  SIGNED_OUT = CFG.signed_out;
		typedef shortreal  flat_t[C];
		typedef shortreal  mat_t[PE][CF];
		function automatic mat_t to_mat(input flat_t  flat);
			mat_t  mat;
			for(int unsigned  pe = 0; pe < PE; pe++) begin
				for(int unsigned  cf = 0; cf < CF; cf++) begin
					mat[pe][cf] = flat[pe*CF + cf];
				end
			end
			return  mat;
		endfunction : to_mat
		localparam mat_t  SCALES = to_mat(CFG.scales);
		localparam mat_t  BIASES = to_mat(CFG.biases);
		localparam bit  THROTTLED = CFG.throttled;

		//---------------------------------------------------------------
		// Derive multiplier widths (matches requant.sv::derive_MUL_WIDTHS)
		typedef struct {
			int unsigned  s;
			int unsigned  x;
		} mul_widths_t;
		function automatic mul_widths_t derive_MUL_WIDTHS();
			mul_widths_t  res;
			int unsigned  aw;
			int unsigned  bw;
			unique case(VERSION)
			1: begin  aw = 25; bw = 18; end
			2: begin  aw = 27; bw = 18; end
			3: begin  aw = 27; bw = 24; end
			default: begin  aw = 0; bw = 0; end
			endcase
			if(K <= bw) begin
				res.x = K;
				res.s = 25;
			end
			else begin
				res.x = aw < K? aw : K;
				res.s = bw;
			end
			return  res;
		endfunction : derive_MUL_WIDTHS
		localparam mul_widths_t  MUL_WIDTHS = derive_MUL_WIDTHS();
		localparam int unsigned  S_WIDTH    = MUL_WIDTHS.s;
		localparam int unsigned  X_WIDTH    = MUL_WIDTHS.x;
		localparam int unsigned  BIAS_WIDTH = S_WIDTH + X_WIDTH;

		//---------------------------------------------------------------
		// Derive fixed-point parameters (matches requant.sv::derive_PARAMS)
		typedef struct {
			bit signed   [S_WIDTH               -1:0]  scale;
			bit signed   [S_WIDTH + X_WIDTH       :0]  bias;
			int unsigned  tap;
		} params_t;
		typedef params_t  params_mat_t[PE][CF];
		function automatic params_mat_t derive_PARAMS();
			params_mat_t  res;
			foreach(res[pe, cf]) begin
				params_t  p;
				bit [31:0]  s = $shortrealtobits(SCALES[pe][cf]);
				bit [ 7:0]  sc = s[23+:8];
				bit [24:0]  sm = { 1'b1, s[0+:23], 1'b0 };
				int         se = int'(sc) - 127;
				bit [31:0]  b = $shortrealtobits(BIASES[pe][cf]);
				bit [ 7:0]  bc = b[23+:8];
				bit [23:0]  bm = { 1'b1, b[0+:23] };
				int         be = int'(bc) - 127;
				p.tap = (S_WIDTH - 2) - se;
				sm >>= (25 - S_WIDTH);
				p.scale = sm[1+:24] + sm[0];
				if(s[31])  p.scale = -p.scale;
				begin
					automatic int  shift = be - (23 - p.tap);
					p.bias =
						(shift < -24)? 0 :
						(shift <   0)? bm >> -shift :
						/* else */     bm <<  shift;
					if(b[31])  p.bias = -p.bias;
					if(p.tap > 0)       p.bias += 1 << (p.tap-1);
					else if(shift < 0)  p.bias += bm[-shift-1];
				end
				res[pe][cf] = p;
			end
			return  res;
		endfunction : derive_PARAMS
		localparam params_mat_t  PARAMS = derive_PARAMS();

		// Derive TAP min/max across all channels
		typedef struct {
			int unsigned  min;
			int unsigned  max;
		} minmax_t;
		function automatic minmax_t derive_SHIFT_MINMAX();
			minmax_t  res = '{ min: 2**32-1, max: 0 };
			foreach(PARAMS[pe, cf]) begin
				automatic int unsigned  tap = PARAMS[pe][cf].tap;
				if(tap < res.min)  res.min = tap;
				if(tap > res.max)  res.max = tap;
			end
			return  res;
		endfunction : derive_SHIFT_MINMAX
		localparam minmax_t  SHIFT_MINMAX = derive_SHIFT_MINMAX();
		localparam int unsigned  SHIFT_MIN = CFG.full_shift_window? 0 : SHIFT_MINMAX.min;
		localparam int unsigned  SHIFT_MAX = CFG.full_shift_window? S_WIDTH + X_WIDTH + 1 - N : SHIFT_MINMAX.max;
		localparam int unsigned  SHIFT_RANGE = SHIFT_MAX - SHIFT_MIN + 1;
		localparam int unsigned  SHIFT_WIDTH = (SHIFT_RANGE > 1)? $clog2(SHIFT_RANGE) : 1;
		localparam int unsigned  PARAMS_LANE_WIDTH = S_WIDTH + SHIFT_WIDTH + BIAS_WIDTH;

		//---------------------------------------------------------------
		// Pack per-lane parameter word: { BIAS, TAP-SHIFT_MIN, SCALE }
		function automatic logic [PARAMS_LANE_WIDTH-1:0] pack_params(
			input int unsigned  pe, input int unsigned  cf
		);
			automatic params_t  p = PARAMS[pe][cf];
			return  { p.bias[BIAS_WIDTH-1:0], (SHIFT_WIDTH)'(p.tap - SHIFT_MIN), p.scale[S_WIDTH-1:0] };
		endfunction : pack_params

		//---------------------------------------------------------------
		// DUT Instantiation
		typedef logic signed [PE-1:0][K-1:0]  idat_t;
		typedef logic        [PE-1:0][N-1:0]  odat_t;

		logic   ivld;
		idat_t  idat;
		logic [PE-1:0][PARAMS_LANE_WIDTH-1:0]  pdat;
		uwire   ovld;
		uwire odat_t  odat;

		requant_decoupled #(
			.VERSION(VERSION),
			.K(K), .N(N), .C(C), .PE(PE),
			.SHIFT_MIN(SHIFT_MIN), .SHIFT_MAX(SHIFT_MAX),
			.SIGNED_OUT(SIGNED_OUT)
		) dut (
			.clk, .rst,
			.idat, .ivld,
			.pdat,
			.odat, .ovld
		);

		//---------------------------------------------------------------
		// Stimulus and Reference Model
		int unsigned  Compared = 0;
		initial begin
			assert($bits(dut.idat) == PE * K &&
				$bits(dut.pdat) == PE * PARAMS_LANE_WIDTH &&
				$bits(dut.odat) == PE * N) else begin
				$display("RESULT FAIL");
				$error("DUT port widths do not match the configured lanes.");
				$stop;
			end
		end

		int unsigned  TxCnt = 0;
		int unsigned  RxCnt = 0;
		typedef struct {
			idat_t  x;
			odat_t  exp;
		} ref_t;
		ref_t  RefQ[$];
		initial begin
			automatic int unsigned  cf = 0;
			ivld = 0;
			idat = 'x;
			pdat = 'x;

			$display(
				"[%0d] requant_decoupled test: VERSION=%0d K=%0d N=%0d C=%0d PE=%0d throttled=%0d signed_out=%0d",
				i, VERSION, K, N, C, PE, THROTTLED, SIGNED_OUT
			);
			@(posedge clk iff !rst);

			repeat(ROUNDS) begin
				automatic idat_t  x;
				automatic odat_t  exp;

				while(THROTTLED && ($urandom()%7 == 0)) @(posedge clk);

				void'(std::randomize(x));
				foreach(x[pe]) begin
					// The core keeps the signed high X_WIDTH bits of a wide input.
					automatic int  v = $signed(x[pe]) >>> (K - X_WIDTH);
					automatic int  y = $rtoi($floor(real'(SCALES[pe][cf]) * v +
						real'(BIASES[pe][cf]) + 0.5));
					if(SIGNED_OUT) begin
						if(y < -(2**(N-1)))  y = -(2**(N-1));
						if(y > 2**(N-1)-1)   y = 2**(N-1)-1;
					end
					else begin
						if(y <        0)  y = 0;
						if(y > 2**N - 1)  y = 2**N - 1;
					end
					exp[pe] = y;
				end
				RefQ.push_back('{ x: x, exp: exp });

				ivld <= 1;
				idat <= x;
				foreach(pdat[pe])  pdat[pe] <= pack_params(pe, cf);
				@(posedge clk);
				ivld <=  0;
				idat <= 'x;
				pdat <= 'x;

				TxCnt++;
				cf = (cf + 1) % CF;
			end

			repeat(PIPELINE_LATENCY + 6) @(posedge clk);

			assert(RxCnt == TxCnt) else begin
				$display("RESULT FAIL");
				$error("[%0d] Output count mismatch: %0d instead of %0d.", i, RxCnt, TxCnt);
				$stop;
			end
			assert(RefQ.size() == 0) else begin
				$display("RESULT FAIL");
				$error("[%0d] Missing %0d queued references.", i, RefQ.size());
				$stop;
			end

			assert(Compared == ROUNDS * PE) else begin
				$display("RESULT FAIL");
				$error("Requant comparison count does not match the configured elements.");
				$stop;
			end
			$display("COMPARE PASS instance=%m case=%0d version=%0d K=%0d PE=%0d full_shift_window=%0d compared=%0d expected=%0d output_bits=%0d",
				i, VERSION, K, PE, CFG.full_shift_window, Compared, ROUNDS * PE, $bits(dut.odat));
			$display("[%0d] Test completed: %0d samples.", i, RxCnt);
			done[i] <= 1;
		end

		//---------------------------------------------------------------
		// Output Checker (synchronous, pipeline-latency matched)
		logic  VldPipe[PIPELINE_LATENCY] = '{ default: 0 };
		always_ff @(posedge clk) begin
			if(rst) begin
				VldPipe <= '{ default: 0};
				RxCnt <= 0;
			end
			else begin
				VldPipe <= { ivld, VldPipe[0:PIPELINE_LATENCY-2] };
				assert(ovld === VldPipe[PIPELINE_LATENCY-1]) else begin
					$display("RESULT FAIL");
					$error("[%0d] ovld mismatch: got %0b exp %0b.", i, ovld, VldPipe[PIPELINE_LATENCY-1]);
					$stop;
				end

				if(ovld) begin
					automatic ref_t  exp;

					assert(RefQ.size() > 0) else begin
						$display("RESULT FAIL");
						$error("[%0d] Spurious output without queued reference.", i);
						$stop;
					end

					exp = RefQ.pop_front();
					assert(odat === exp.exp) else begin
						$display("RESULT FAIL");
						$error("[%0d] Output mismatch: got %p instead of %p.", i, odat, exp.exp);
						$stop;
					end
					Compared += PE;
					RxCnt <= RxCnt + 1;
				end
			end
		end

	end : genDUTs

`default_nettype wire
endmodule : requant_decoupled_tb
