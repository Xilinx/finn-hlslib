/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench of softmaxf_axi with FP32 and with integer input lanes.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Streams VECTORS vectors of N elements in beats of SIMD lanes with
 *	random bubbles and back-pressure: FP32 values (FP32_PASSTHROUGH) or
 *	integers of WIDTH bits (signed by SIGNED). Every output element is
 *	compared with the softmax computed in double precision from the input
 *	values; the error must stay within TOL. The first vector is all zero.
 *	FP32 vectors also include one, several and all positive-infinity lanes;
 *	the reference divides the probability equally among those lanes.
 ***************************************************************************/

module softmaxf_axi_tb #(
	int unsigned  N = 12,
	int unsigned  SIMD = 3,
	bit  FP32_PASSTHROUGH = 1,
	int unsigned  WIDTH = 32,
	bit  SIGNED = 1,
	real  TOL = 5e-3	// absolute error bound (FINN accepts 2^-4 for the RTL softmax)
);

	localparam int unsigned  VECTORS = 40;
	localparam int unsigned  BEATS = N/SIMD;

	typedef logic [SIMD-1:0][WIDTH-1:0]  ibeat_t;
	typedef logic [SIMD-1:0][31:0]  obeat_t;

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;

	// DUT
	ibeat_t  idat;
	logic  ivld;
	uwire  irdy;
	uwire obeat_t  odat;
	uwire  ovld;
	logic  ordy;
	softmaxf_axi #(
		.N(N), .SIMD(SIMD), .FP32_PASSTHROUGH(FP32_PASSTHROUGH), .WIDTH(WIDTH), .SIGNED(SIGNED)
	) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.s_axis_input_tdata(idat), .s_axis_input_tvalid(ivld), .s_axis_input_tready(irdy),
		.m_axis_output_tdata(odat), .m_axis_output_tvalid(ovld), .m_axis_output_tready(ordy)
	);

	// Stimuli and Expectation
	ibeat_t  IQ[$];
	real  OQ[$];
	initial begin
		for(int unsigned  v = 0; v < VECTORS; v++) begin
			automatic real  x[N];
			automatic real  m;
			automatic real  sum = 0.0;
			automatic bit  inf_lane[N] = '{ default: 0 };
			automatic int unsigned  inf_count = 0;
			for(int unsigned  b = 0; b < BEATS; b++) begin
				automatic ibeat_t  beat;
				for(int unsigned  i = 0; i < SIMD; i++) begin
					if(FP32_PASSTHROUGH) begin
						automatic int unsigned  idx = b*SIMD + i;
						inf_lane[idx] = (v == 1 && idx == N-1) ||
							(v == 2 && (idx == 0 || idx == N-1)) || (v == 3);
						if(inf_lane[idx]) begin
							beat[i] = 32'h7f80_0000;
							inf_count++;
						end
						else  beat[i] = (v == 0)? 0 :
							$shortrealtobits(16.0*($urandom()/4294967295.0 - 0.5));
						x[b*SIMD + i] = $bitstoshortreal(beat[i]);
					end
					else begin
						beat[i] = (v == 0)? 0 : $urandom();
						x[b*SIMD + i] = SIGNED? real'($signed(beat[i])) : real'(beat[i]);
					end
				end
				IQ.push_back(beat);
			end
			if(inf_count != 0)
				foreach(x[i])  OQ.push_back(inf_lane[i]? 1.0/inf_count : 0.0);
			else begin
				m = x[0];
				foreach(x[i])  if(x[i] > m)  m = x[i];
				foreach(x[i])  sum += $exp(x[i] - m);
				foreach(x[i])  OQ.push_back($exp(x[i] - m) / sum);
			end
		end
	end

	// Input
	initial begin
		ivld = 0;
		idat = 'x;
		repeat(8) @(posedge clk);
		rst <= 0;
		@(posedge clk);
		while(IQ.size() > 0) begin
			ivld <= ($urandom()%4 != 0);
			idat <= IQ[0];
			@(posedge clk iff !ivld || irdy);
			if(ivld)  void'(IQ.pop_front());
		end
		ivld <= 0;
		idat <= 'x;
	end

	// Output
	int unsigned  Errors = 0;
	int unsigned  Outputs = 0;
	real  MaxErr = 0.0;
	always_ff @(posedge clk) begin
		if(rst)  ordy <= 0;
		else begin
			ordy <= ($urandom()%4 != 0);
			if(ovld && ordy) begin
				automatic int unsigned  errs = 0;
				automatic real  max_err = MaxErr;
				for(int unsigned  i = 0; i < SIMD; i++) begin
					if(OQ.size() == 0)  errs++;
					else begin
						automatic real  exp = OQ.pop_front();
						automatic real  y = $bitstoshortreal(odat[i]);
						automatic real  err = (y > exp)? y - exp : exp - y;
						if(!(err <= TOL)) begin
							if(Errors + errs < 10)  $error("Output %0d.%0d: %g instead of %g.", Outputs, i, y, exp);
							errs++;
						end
						if(err > max_err)  max_err = err;
					end
				end
				Errors <= Errors + errs;
				MaxErr <= max_err;
				Outputs <= Outputs + 1;
			end
		end
	end

	initial begin
		@(negedge rst);
		fork
			wait(OQ.size() == 0);
			repeat(VECTORS * N * 100) @(posedge clk);
		join_any
		repeat(20) @(posedge clk);
		if((Errors == 0) && (OQ.size() == 0))  $display("RESULT PASS outputs=%0d max_err=%g", Outputs, MaxErr);
		else  $display("RESULT FAIL errors=%0d missing=%0d max_err=%g", Errors, OQ.size(), MaxErr);
		$finish;
	end

endmodule : softmaxf_axi_tb
