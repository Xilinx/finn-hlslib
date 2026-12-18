/****************************************************************************
 * Copyright (C) 2026, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench for pwpolyf: FP32 piecewise polynomial activation.
 * @author	Shane Fleming <shane.fleming@amd.com>
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Tests all four activation functions (gelu, silu, sigmoid, tanh) in
 *	parallel using random FP32 stimulus with online shortreal-based
 *	checking against a reference function: with FINN's default K=3 and
 *	degree 2, and, in the same simulation, GELU with K=2 and degree 3 and
 *	tanh with K=4 and degree 1 (instances of different tables side by side).
 *	The tables come from the package pwpolyf_tb_pkg, which the test
 *	generates with `pwpoly_coeffs.py package`.
 ***************************************************************************/

module pwpolyf_tb;
	import  pwpolyf_tb_pkg::*;

	localparam int unsigned  TEST_COUNT = 6;

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;
	initial begin
		repeat(12) @(posedge clk);
		rst <= 0;
	end

	uwire [TEST_COUNT-1:0]  done;
	always_comb begin
		if(&done)  $finish;
	end

	pwpolyf_tb_unit #(.FUNC("gelu"),    .K(3), .DEGREE(2), .COEFFS(GELU_K3_D2))    gelu    (.clk, .rst, .done(done[0]));
	pwpolyf_tb_unit #(.FUNC("silu"),    .K(3), .DEGREE(2), .COEFFS(SILU_K3_D2))    silu    (.clk, .rst, .done(done[1]));
	pwpolyf_tb_unit #(.FUNC("sigmoid"), .K(3), .DEGREE(2), .COEFFS(SIGMOID_K3_D2)) sigmoid (.clk, .rst, .done(done[2]));
	pwpolyf_tb_unit #(.FUNC("tanh"),    .K(3), .DEGREE(2), .COEFFS(TANH_K3_D2))    tanh    (.clk, .rst, .done(done[3]));
	pwpolyf_tb_unit #(.FUNC("gelu"),    .K(2), .DEGREE(3), .COEFFS(GELU_K2_D3))    gelu_k2 (.clk, .rst, .done(done[4]));
	pwpolyf_tb_unit #(.FUNC("tanh"),    .K(4), .DEGREE(1), .COEFFS(TANH_K4_D1))    tanh_k4 (.clk, .rst, .done(done[5]));

endmodule : pwpolyf_tb


// One function and table on a PE=1 pwpolyf, checked online.
module pwpolyf_tb_unit #(
	string  FUNC,
	int unsigned  K,
	int unsigned  DEGREE,
	logic [31:0]  COEFFS[1 + 2*5*2**K][DEGREE+1]
)(
	input	logic  clk,
	input	logic  rst,
	output	logic  done
);

	localparam int unsigned  RUNS = 4096;

	initial  done = 0;

	// DUT wired for PE=1
	logic [31:0]  xdat;
	logic  xvld;
	uwire  xrdy;
	uwire [31:0]  ydat;
	uwire  yvld;
	logic  yrdy;

	pwpolyf #(.PE(1), .FUNC(FUNC), .K(K), .DEGREE(DEGREE), .COEFFS(COEFFS)) dut (
		.clk, .rst,
		.xdat, .xvld, .xrdy,
		.ydat, .yvld, .yrdy
	);
	shortreal  y;
	assign  y = $bitstoshortreal(ydat);

	// Reference function -- compute in real, cast to shortreal
	function automatic shortreal ref_func(input shortreal x);
		automatic real  xr = real'(x);
		automatic real  yr;
		if(xr >= 8.0)
			return (FUNC == "gelu" || FUNC == "silu")? x : shortreal'(1.0);
		if(xr <= -8.0)
			return (FUNC == "tanh")? shortreal'(-1.0) : shortreal'(0.0);
		if(FUNC == "gelu") begin
			automatic real  t = $tanh($sqrt(2.0/3.14159265358979) * (xr + 0.044715*xr*xr*xr));
			yr = 0.5 * xr * (1.0 + t);
		end
		else if(FUNC == "silu")  yr = xr / (1.0 + $exp(-xr));
		else if(FUNC == "sigmoid")  yr = 1.0 / (1.0 + $exp(-xr));
		else  yr = $tanh(xr);
		return shortreal'(yr);
	endfunction

	// Online checking state
	shortreal  ExpQ[$];

	// Stimulus driver
	initial begin
		xdat = '0;
		xvld = 0;
		@(posedge clk iff !rst);

		repeat(RUNS) begin
			automatic logic [31:0]  vbits;

			// Cover range [-8, 8) across all 5 octaves (exp 125..129)
			vbits = 32'h40000000 + ($urandom() % 32'h01800000);  // [2.0, 6.0) range
			if($urandom() % 2)  vbits[31] = 1;  // random sign
			if($urandom() % 4 == 0) vbits = 32'h3F800000;  // 1.0
			if($urandom() % 8 == 0) vbits = 32'h00000000;  // 0.0
			if($urandom() % 8 == 0) vbits = 32'h40E00000 | ($urandom() % 32'h00100000);  // [7.0, 7.5)

			while($urandom() % 17 == 0) @(posedge clk);

			xdat <= vbits;
			xvld <= 1;

			@(posedge clk iff xrdy);
			ExpQ.push_back(ref_func($bitstoshortreal(vbits)));

			xvld <= 0;
		end
	end

	always_ff @(posedge clk iff yvld && yrdy) begin
		automatic shortreal  exp, err;
		assert(ExpQ.size) else begin
			$error("[%s K=%0d D=%0d] Spurious output.", FUNC, K, DEGREE);
			$stop;
		end
		exp = ExpQ.pop_front();
		err = y - exp;
		err *= err;
		assert((err < 1e-3) || ($shortrealtobits(y) == $shortrealtobits(exp))) else begin
			$error("[%s K=%0d D=%0d] Output mismatch: %f/%08x instead of %f/%08x",
				FUNC, K, DEGREE, y, $shortrealtobits(y), exp, $shortrealtobits(exp));
			$stop;
		end
	end

	// Output collector -- drives yrdy backpressure
	initial begin
		yrdy = 0;
		@(posedge clk iff !rst);

		repeat(RUNS) begin
			while($urandom() % 17 == 0) @(posedge clk);
			yrdy <= 1;
			@(posedge clk iff yvld);
			yrdy <= 0;
		end

		// Verify all expected outputs were consumed
		@(posedge clk);
		assert(ExpQ.size() == 0) else begin
			$error("[%s K=%0d D=%0d] Missing %0d outputs.", FUNC, K, DEGREE, ExpQ.size());
			$stop;
		end

		$display("PWPOLYF[%s K=%0d D=%0d]: %0d outputs verified online.", FUNC, K, DEGREE, RUNS);
		done = 1;
	end
endmodule : pwpolyf_tb_unit
