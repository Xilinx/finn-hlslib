/******************************************************************************
 *  Copyright (c) 2021, Xilinx, Inc.
 *  SPDX-License-Identifier: MIT
 *
 * @brief	Testbench for fifo_gauge.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *******************************************************************************/
module fifo_gauge_tb;

	localparam int unsigned  N = 1500;
	localparam int unsigned  W = 20;
	typedef logic [W-1:0]  data_t;
	typedef logic [ 31:0]  count_t;

	// Global Control
	logic  clk = 0;
	always #5ns  clk = !clk;
	uwire  rst = 0;

	//-----------------------------------------------------------------------
	// DUT

	// Input Stream
	data_t  idat;
	logic   ivld;
	uwire   irdy;

	// Output Stream
	uwire data_t  odat;
	uwire         ovld;
	logic         ordy;

	// Depth Monitoring
	uwire count_t  maxcount;

	fifo_gauge #(.WIDTH(W), .DATA_LOGFILE("fifo_trace.log")) dut (
		.clk, .rst,
		.idat, .ivld, .irdy,
		.odat, .ovld, .ordy,
		.count(), .maxcount
	);

	//-----------------------------------------------------------------------
	// Stimulus
	data_t  Q[$] = {};
	initial begin
		automatic int  ref_fd = $fopen("fifo_ref.log", "w");
		idat = 'x;
		ivld =  0;
		@(posedge clk iff !rst);
		repeat(N) begin
			automatic data_t  data = $urandom();
			repeat(3-$clog2(2+$urandom()%6))  @(posedge clk);
			idat <= data;
			ivld <= 1;
			Q.push_back(data);
			$fwrite(ref_fd, "%0x\n", data);
			@(posedge clk);
			idat <= 'x;
			ivld <=  0;
		end
		$fclose(ref_fd);
	end

	//-----------------------------------------------------------------------
	// Checker
	initial begin
		automatic bit  good = 1;

		ordy = 0;
		@(posedge clk iff !rst);
		repeat(N) begin
			repeat(3-$clog2(2+$urandom()%6))  @(posedge clk);
			ordy <= 1;
			@(posedge clk iff ovld);
			assert(Q.size()) else begin
				good = 0;
				$error("Spurious output.");
				$stop;
			end
			assert(odat == Q.pop_front()) else begin
				good = 0;
				$error("Output mismatch.");
				$stop;
			end
			ordy <= 0;
		end

		$display("Test %s.", good? "completed SUCCESSfully" : "FAILed");
		$display("MAX DEPTH: %0d", maxcount);
		$finish;
	end

endmodule : fifo_gauge_tb
