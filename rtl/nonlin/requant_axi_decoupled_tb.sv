/****************************************************************************
 * Copyright Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 * @author	Thomas Keller <github@tafk.dev>
 * @brief	Testbench for requant_axi_decoupled.
 ***************************************************************************/

module requant_axi_decoupled_tb;
`default_nettype none

	localparam int unsigned  ROUNDS = 311;

	typedef struct {
		int unsigned  version;
		int unsigned  k;
		int unsigned  n;
		int unsigned  c;
		shortreal     scales[8];
		shortreal     biases[8];
		bit           throttled_in;
		bit           throttled_out;
		bit           signed_out;
		bit           signed_in;
	} cfg_t;

	localparam int unsigned  TEST_CNT = 10;
	localparam cfg_t  TESTS[TEST_CNT] = '{
		// Unsigned tests — scale mantissa bits ≈ 24-K, bias ≈ 10 bits
		'{ version: 1, k: 12, n: 8, c: 5,  // 12 scale mantissa bits
		   scales: '{ 0.079986572265625, 0.16998291015625, 0.3001708984375, 0.580322265625, 0.699951171875, 0.0, 0.0, 0.0 },
		   biases: '{ 11.296875, 7.7109375, 3.90234375, 0.30029296875, -1.701171875, 0.0, 0.0, 0.0 },
		   throttled_in: 1, throttled_out: 1, signed_out: 0, signed_in: 1 },
		'{ version: 2, k: 16, n: 6, c: 5,  // 8 scale mantissa bits
		   scales: '{ 0.034912109375, 0.06982421875, 0.10986328125, 0.2314453125, 0.470703125, 0.0, 0.0, 0.0 },
		   biases: '{ 0.2998046875, 1.10546875, 1.69921875, 2.8984375, 3.7109375, 0.0, 0.0, 0.0 },
		   throttled_in: 1, throttled_out: 1, signed_out: 0, signed_in: 1 },
		'{ version: 3, k: 10, n: 5, c: 5,  // 14 scale mantissa bits
		   scales: '{ 1.0999755859375, 0.85003662109375, 0.450042724609375, 0.2299957275390625, 0.1300201416015625, 0.0, 0.0, 0.0 },
		   biases: '{ -3.69921875, -1.900390625, 0.30029296875, 1.701171875, 3.30078125, 0.0, 0.0, 0.0 },
		   throttled_in: 0, throttled_out: 1, signed_out: 0, signed_in: 1 },
		'{ version: 1, k: 9, n: 5, c: 5,  // 15 scale mantissa bits
		   scales: '{ 1.29998779296875, 0.950042724609375, 0.709991455078125, 0.4499969482421875, 0.23000335693359375, 0.0, 0.0, 0.0 },
		   biases: '{ -0.9013671875, -0.30029296875, 0.0, 0.30029296875, 0.7001953125, 0.0, 0.0, 0.0 },
		   throttled_in: 1, throttled_out: 0, signed_out: 0, signed_in: 1 },
		'{ version: 2, k: 14, n: 7, c: 5,  // 10 scale mantissa bits
		   scales: '{ 0.190185546875, 0.37060546875, 0.5302734375, 0.7099609375, 0.9501953125, 0.0, 0.0, 0.0 },
		   biases: '{ -2.69921875, -1.302734375, 0.30029296875, 1.099609375, 2.90234375, 0.0, 0.0, 0.0 },
		   throttled_in: 1, throttled_out: 0, signed_out: 0, signed_in: 1 },
		'{ version: 3, k: 11, n: 6, c: 5,  // 13 scale mantissa bits
		   scales: '{ 0.019001007080078125, 0.03701019287109375, 0.0700225830078125, 0.130035400390625, 0.27008056640625, 0.0, 0.0, 0.0 },
		   biases: '{ 4.7109375, 3.30078125, 2.90234375, 1.701171875, 0.9013671875, 0.0, 0.0, 0.0 },
		   throttled_in: 0, throttled_out: 0, signed_out: 0, signed_in: 1 },
		'{ version: 1, k: 8, n: 4, c: 5,  // 16 scale mantissa bits
		   scales: '{ 0.45000457763671875, 0.33000946044921875, 0.26999664306640625, 0.18999862670898438, 0.13000106811523438, 0.0, 0.0, 0.0 },
		   biases: '{ 0.30029296875, 0.7001953125, 0.9013671875, 1.302734375, 1.701171875, 0.0, 0.0, 0.0 },
		   throttled_in: 1, throttled_out: 1, signed_out: 0, signed_in: 1 },
		// Signed tests
		'{ version: 1, k: 12, n: 8, c: 5,  // 12 scale mantissa bits
		   scales: '{ 0.23004150390625, 0.530029296875, 0.13006591796875, 0.710205078125, 0.070037841796875, 0.0, 0.0, 0.0 },
		   biases: '{ -14.296875, -7.1015625, 0.30029296875, 3.69921875, 6.8984375, 0.0, 0.0, 0.0 },
		   throttled_in: 1, throttled_out: 1, signed_out: 1, signed_in: 1 },
		'{ version: 3, k: 10, n: 5, c: 5,  // 14 scale mantissa bits
		   scales: '{ 0.450042724609375, 0.2299957275390625, 0.11000823974609375, 0.06999969482421875, 0.53009033203125, 0.0, 0.0, 0.0 },
		   biases: '{ -3.69921875, -1.900390625, 0.30029296875, 1.701171875, 3.30078125, 0.0, 0.0, 0.0 },
		   throttled_in: 0, throttled_out: 0, signed_out: 1, signed_in: 1 },
		// Unsigned input, including its top bit and both clipping limits
		'{ version: 2, k: 12, n: 8, c: 5,
		   scales: '{ 0.23004150390625, 0.530029296875, 0.13006591796875, 0.710205078125, 0.070037841796875, 0.0, 0.0, 0.0 },
		   biases: '{ -14.296875, -7.1015625, 0.30029296875, 3.69921875, 6.8984375, 0.0, 0.0, 0.0 },
		   throttled_in: 1, throttled_out: 1, signed_out: 0, signed_in: 0 }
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

	//-----------------------------------------------------------------------
	// Parallel test instances
	bit [TEST_CNT-1:0]  done = '0;
	always_comb begin
		if(&done) begin
			$display("RESULT PASS");
			$finish;
		end
	end

	initial begin
		#1ms;
		$display("RESULT FAIL: requant_axi_decoupled watchdog");
		$fatal(1, "Incomplete tests: %b", done);
	end

	for(genvar  t = 0; t < TEST_CNT; t++) begin : genTests
		localparam cfg_t  CFG = TESTS[t];
		localparam int unsigned  VERSION = CFG.version;
		localparam int unsigned  K = CFG.k;
		localparam int unsigned  N = CFG.n;
		localparam int unsigned  PE = (t % 3 == 0)? 1 : (t % 3 == 1)? 2 : 4;
		localparam int unsigned  C = CFG.c * PE;
		localparam int unsigned  CF = C/PE;
		localparam bit  SIGNED_OUT = CFG.signed_out;
		localparam bit  SIGNED_IN = CFG.signed_in;
		localparam int unsigned  KC = SIGNED_IN? K : K+1;
		int unsigned  Compared = 0;

		localparam bit  THROTTLED_IN  = CFG.throttled_in;
		localparam bit  THROTTLED_OUT = CFG.throttled_out;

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
			if(KC <= bw) begin
				res.x = KC;
				res.s = 25;
			end
			else begin
				res.x = aw < KC? aw : KC;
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
		function automatic params_t derive_one_param(input shortreal  sc_f, input shortreal  bi_f);
			params_t  p;
			bit [31:0]  s = $shortrealtobits(sc_f);
			bit [ 7:0]  sc = s[23+:8];
			bit [24:0]  sm = { 1'b1, s[0+:23], 1'b0 };
			int         se = int'(sc) - 127;
			bit [31:0]  b = $shortrealtobits(bi_f);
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
			return  p;
		endfunction : derive_one_param

		// Derive all channel params and SHIFT min/max
		function automatic shortreal scale(input int unsigned  pe, cf);
			return  CFG.scales[(cf + pe) % CF];
		endfunction
		function automatic shortreal bias(input int unsigned  pe, cf);
			return  CFG.biases[(cf + pe) % CF];
		endfunction

		typedef struct {
			int unsigned  min;
			int unsigned  max;
		} minmax_t;
		function automatic minmax_t derive_SHIFT_MINMAX();
			minmax_t  res = '{ min: 2**32-1, max: 0 };
			for(int unsigned  pe = 0; pe < PE; pe++)
			for(int unsigned  cf = 0; cf < CF; cf++) begin
				automatic params_t  p = derive_one_param(scale(pe, cf), bias(pe, cf));
				if(p.tap < res.min)  res.min = p.tap;
				if(p.tap > res.max)  res.max = p.tap;
			end
			return  res;
		endfunction : derive_SHIFT_MINMAX
		localparam minmax_t  SHIFT_MINMAX = derive_SHIFT_MINMAX();
		localparam int unsigned  SHIFT_MIN = SHIFT_MINMAX.min;
		localparam int unsigned  SHIFT_MAX = SHIFT_MINMAX.max;
		localparam int unsigned  SHIFT_RANGE = SHIFT_MAX - SHIFT_MIN + 1;
		localparam int unsigned  SHIFT_WIDTH = (SHIFT_RANGE > 1)? $clog2(SHIFT_RANGE) : 1;
		localparam int unsigned  PARAMS_LANE_WIDTH = S_WIDTH + SHIFT_WIDTH + BIAS_WIDTH;
		localparam int unsigned  I_WIDTH = (PE*K+7)/8 * 8;
		localparam int unsigned  O_WIDTH = (PE*N+7)/8 * 8;
		localparam int unsigned  P_WIDTH = (PE*PARAMS_LANE_WIDTH+7)/8 * 8;

		//---------------------------------------------------------------
		// Pack per-lane parameter word: { BIAS, SHIFT-SHIFT_MIN, SCALE }
		function automatic logic [PARAMS_LANE_WIDTH-1:0] pack_params(input int unsigned  pe, cf);
			automatic params_t  p = derive_one_param(scale(pe, cf), bias(pe, cf));
			return  { p.bias[BIAS_WIDTH-1:0], (SHIFT_WIDTH)'(p.tap - SHIFT_MIN), p.scale[S_WIDTH-1:0] };
		endfunction : pack_params

		//---------------------------------------------------------------
		// DUT Instantiation
		logic  irdy;
		logic  ivld;
		logic signed [I_WIDTH-1:0]  idat;
		logic  prdy;
		logic  pvld;
		logic [P_WIDTH-1:0]  pdat;
		logic  ordy;
		logic  ovld;
		logic [O_WIDTH-1:0]  odat;
		requant_axi_decoupled #(
			.VERSION(VERSION),
			.K(K), .N(N), .C(C), .PE(PE),
			.SHIFT_MIN(SHIFT_MIN), .SHIFT_MAX(SHIFT_MAX),
			.SIGNED_OUT(SIGNED_OUT), .SIGNED_IN(SIGNED_IN)
		) dut (
			.ap_clk(clk), .ap_rst_n(!rst),
			.s_axis_tready(irdy), .s_axis_tvalid(ivld), .s_axis_tdata(idat),
			.s_params_tready(prdy), .s_params_tvalid(pvld), .s_params_tdata(pdat),
			.m_axis_tready(ordy), .m_axis_tvalid(ovld), .m_axis_tdata(odat)
		);

		//---------------------------------------------------------------
		// Input and Reference Feed
		initial begin
			assert($bits(dut.s_axis_tdata) == I_WIDTH &&
			       $bits(dut.s_params_tdata) == P_WIDTH &&
			       $bits(dut.m_axis_tdata) == O_WIDTH &&
			       $bits(dut.impl.idat) == PE*KC)
				else $fatal(1, "[%0d] DUT formal width mismatch", t);
			$display("CHECK top=requant_axi_decoupled_tb stage=sim config=unnamed case=%0d PE=%0d VERSION=%0d K=%0d KC=%0d N=%0d SIGNED_IN=%0d SIGNED_OUT=%0d input_bits=%0d params_bits=%0d output_bits=%0d core_input_bits=%0d",
				t, PE, VERSION, K, KC, N, SIGNED_IN, SIGNED_OUT,
				$bits(dut.s_axis_tdata), $bits(dut.s_params_tdata),
				$bits(dut.m_axis_tdata), $bits(dut.impl.idat));
		end
		typedef logic [PE-1:0][N-1:0]  output_t;
		output_t  RefQ[$];
		int unsigned  Accepted = 0;
		int unsigned  Settled = 0;
		int unsigned  HighWater = 0;
		int unsigned  DataOnly = 0;
		int unsigned  ParamsOnly = 0;
		logic  Held = 0;
		logic [O_WIDTH-1:0]  HeldData = 'x;
		always_ff @(posedge clk) begin
			if(!rst) begin
				assert(!$isunknown({irdy, prdy, ovld}))
					else $fatal(1, "[%0d] Unknown handshake", t);
				assert(!(irdy || prdy) || (ivld && pvld && irdy && prdy))
					else $fatal(1, "[%0d] Input accepted without both valid streams", t);
				if(ivld && !pvld)  DataOnly++;
				if(pvld && !ivld)  ParamsOnly++;
				if(irdy && ivld)  Accepted++;
				if(ovld && ordy)  Settled++;
				if(Accepted - Settled > HighWater)  HighWater = Accepted - Settled;
				if(Held) assert(ovld && odat === HeldData)
					else $fatal(1, "[%0d] Output changed while stalled", t);
				Held = ovld && !ordy;
				HeldData = odat;
			end
		end

		initial begin
			idat = 'x;
			ivld = 0;
			pvld = 0;
			pdat = 'x;
			@(posedge clk iff !rst);
			for(int unsigned  r = 0; r < ROUNDS; r++) begin
				automatic logic [I_WIDTH-1:0]  data = '0;
				automatic logic [P_WIDTH-1:0]  params = '0;
				automatic output_t  expected;
				automatic int unsigned  cf = r % CF;
				for(int unsigned  pe = 0; pe < PE; pe++) begin
					automatic logic signed [K-1:0]  x;
					automatic int  exp;
					void'(std::randomize(x));
					// Distinct small values avoid clipping away lane differences.
					if(r < CF)  x = K'(8*(pe+1));
					if(!SIGNED_IN && r >= CF && r < 2*CF)  x = '0;
					if(!SIGNED_IN && r >= 2*CF && r < 3*CF)  x = '1;
					if(SIGNED_IN)
						exp = $rtoi($floor(scale(pe, cf) * $signed(x) + bias(pe, cf) + 0.5));
					else
						exp = $rtoi($floor(scale(pe, cf) * $unsigned(x) + bias(pe, cf) + 0.5));
					if(SIGNED_OUT) begin
						if(exp < -(2**(N-1)))  exp = -(2**(N-1));
						if(exp > 2**(N-1)-1)   exp = 2**(N-1)-1;
					end
					else begin
						if(exp < 0)         exp = 0;
						if(exp > 2**N - 1)  exp = 2**N - 1;
					end
					expected[pe] = N'(exp);
					data[pe*K+:K] = x;
					params[pe*PARAMS_LANE_WIDTH+:PARAMS_LANE_WIDTH] = pack_params(pe, cf);
				end
				RefQ.push_back(expected);
				while(THROTTLED_IN && (($urandom()%7) == 0)) @(posedge clk);
				// Alternate which stream arrives first; each holds until accepted.
				fork
					begin
						if(r % 2) repeat(1 + $urandom()%3) @(posedge clk);
						ivld <= 1;
						idat <= data;
						@(posedge clk iff irdy);
						ivld <= 0;
						idat <= 'x;
					end
					begin
						if(!(r % 2)) repeat(1 + $urandom()%3) @(posedge clk);
						pvld <= 1;
						pdat <= params;
						@(posedge clk iff prdy);
						pvld <= 0;
						pdat <= 'x;
					end
				join
			end
		end

		//---------------------------------------------------------------
		// Output Checker
		initial begin
			ordy = 0;
			@(posedge clk iff !rst);
			// All seven admitted beats must finish computing before draining.
			repeat(100) @(posedge clk);
			@(negedge clk);
			assert(Accepted == 7 && Settled == 0 && ovld)
				else $fatal(1, "[%0d] Queue not filled: accepted=%0d settled=%0d valid=%b",
					t, Accepted, Settled, ovld);
			repeat(ROUNDS) begin
				automatic output_t  expected;
				while(THROTTLED_OUT && (($urandom()%7) != 0)) @(posedge clk);
				if(THROTTLED_OUT && Compared % 31 == 0) repeat(32) @(posedge clk);
				ordy <= 1;
				@(posedge clk iff ovld);
				ordy <= 0;
				assert(!$isunknown(odat))
					else $fatal(1, "[%0d] Unknown output while ovld", t);
				assert(RefQ.size() > 0)
					else $fatal(1, "[%0d] Spurious output", t);
				expected = RefQ.pop_front();
				assert(odat === O_WIDTH'(expected))
					else $fatal(1, "[%0d] Output mismatch: %h instead of %h", t, odat, expected);
				Compared++;
			end
			@(negedge clk);
			assert(Compared == ROUNDS && Accepted == ROUNDS && Settled == ROUNDS &&
			       HighWater == 7 && DataOnly > 0 && ParamsOnly > 0 && RefQ.size() == 0)
				else $fatal(1, "[%0d] Incomplete coverage: compared=%0d accepted=%0d settled=%0d high_water=%0d data_only=%0d params_only=%0d",
					t, Compared, Accepted, Settled, HighWater, DataOnly, ParamsOnly);
			$display("CHECK top=requant_axi_decoupled_tb stage=sim config=unnamed case=%0d PE=%0d compared=%0d expected=%0d high_water=%0d data_only=%0d params_only=%0d",
				t, PE, Compared, ROUNDS, HighWater, DataOnly, ParamsOnly);
			done[t] <= 1;
		end

		final begin
			assert(RefQ.size() == 0) else begin
				$error("[%0d] Missing %0d outputs.", t, RefQ.size());
				$stop;
			end
		end

	end : genTests

`default_nettype wire
endmodule : requant_axi_decoupled_tb
