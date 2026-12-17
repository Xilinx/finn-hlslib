/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Testbench of fifo_axi with fifo (GAUGE = 0) and fifo_gauge (GAUGE = 1).
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *	Random input and back-pressure, then a phase of 2*DEPTH inputs against
 *	a stalled output. Checks:
 *	  - the data order;
 *	  - count and maxcount against the occupancy every cycle;
 *	  - fifo: the input stalls with at least DEPTH entries held;
 *	  - fifo_gauge: input is never back-pressured, the occupancy reaches
 *	    2*DEPTH, and the log DATA_LOGFILE holds one line per input.
 ***************************************************************************/

module fifo_axi_tb #(
	int unsigned  DEPTH = 37,
	bit  GAUGE = 0,
	parameter  RAM_STYLE = "auto",
	parameter  DATA_LOGFILE = ""
);

	localparam int unsigned  DATA_WIDTH = 11;
	localparam int unsigned  ROUNDS = 3000;	// random phase
	localparam int unsigned  COUNT_WIDTH = 32;
	typedef logic [DATA_WIDTH-1:0]  dat_t;

	// Global Control
	logic  clk = 0;
	always #5ns clk = !clk;
	logic  rst = 1;

	// DUT
	dat_t  idat;
	logic  ivld;
	uwire  irdy;
	uwire dat_t  odat;
	uwire  ovld;
	logic  ordy;
	uwire [COUNT_WIDTH-1:0]  count;
	uwire [COUNT_WIDTH-1:0]  maxcount;
	fifo_axi #(
		.DEPTH(DEPTH), .DATA_WIDTH(DATA_WIDTH), .RAM_STYLE(RAM_STYLE),
		.GAUGE(GAUGE), .DATA_LOGFILE(DATA_LOGFILE), .LOG_VERBOSE(0), .LOG_FLUSH_CYCLES(1),
		.COUNT_WIDTH(COUNT_WIDTH)
	) dut (
		.ap_clk(clk), .ap_rst_n(!rst),
		.s_axis_input_tdata(idat), .s_axis_input_tvalid(ivld), .s_axis_input_tready(irdy),
		.m_axis_output_tdata(odat), .m_axis_output_tvalid(ovld), .m_axis_output_tready(ordy),
		.count, .maxcount
	);

	// Scoreboard
	dat_t  Q[$];
	int unsigned  Occupancy = 0;
	int unsigned  MaxOccupancy = 0;
	int unsigned  Inputs = 0;
	int unsigned  Outputs = 0;
	int unsigned  Errors = 0;	// data order
	int unsigned  CountErrors = 0;	// fill counts
	int unsigned  RunErrors = 0;	// occupancy and log
	bit  Stalled = 0;	// irdy seen low
	always_ff @(posedge clk) begin
		if(!rst) begin
			automatic int unsigned  occ = Occupancy;
			if(ivld && irdy) begin
				Q.push_back(idat);
				occ++;
				Inputs <= Inputs + 1;
			end
			if(ovld && ordy) begin
				automatic dat_t  exp = Q.pop_front();
				if(odat !== exp) begin
					if(Errors < 10)  $error("Output #%0d: %0x instead of %0x.", Outputs, odat, exp);
					Errors++;
				end
				occ--;
				Outputs <= Outputs + 1;
			end
			Occupancy <= occ;
			if(occ > MaxOccupancy)  MaxOccupancy <= occ;
			if(ivld && !irdy)  Stalled <= 1;
		end
	end

	// The fill counts follow the occupancy
	always_ff @(posedge clk) begin
		if(!rst) begin
			if((count != Occupancy) || (maxcount != MaxOccupancy)) begin
				if(CountErrors < 10)  $error("count/maxcount %0d/%0d instead of %0d/%0d.", count, maxcount, Occupancy, MaxOccupancy);
				CountErrors++;
			end
		end
	end

	// Stimulus
	initial begin
		ivld = 0;
		idat = 'x;
		ordy = 0;
		repeat(8) @(posedge clk);
		rst <= 0;
		@(posedge clk);

		// Random traffic
		fork
			begin
				repeat(ROUNDS) begin
					ivld <= ($urandom()%3 != 0);
					idat <= $urandom();
					@(posedge clk iff !ivld || irdy);
				end
				ivld <= 0;
			end
			repeat(ROUNDS) begin
				ordy <= ($urandom()%3 != 0);
				@(posedge clk);
			end
		join
		ordy <= 1;
		while(Occupancy > 0)  @(posedge clk);

		// Stalled output: fifo saturates, fifo_gauge keeps taking input
		ordy <= 0;
		begin
			automatic int unsigned  base = Inputs;
			automatic int unsigned  last = Inputs;
			automatic int unsigned  idle = 0;
			ivld <= 1;
			idat <= $urandom();
			while((Inputs - base < 2*DEPTH) && (idle < 16)) begin
				@(posedge clk);
				#1ps;
				if(Inputs == last)  idle++;
				else begin
					last = Inputs;
					idle = 0;
					idat <= $urandom();
				end
			end
			ivld <= 0;
		end
		repeat(4) @(posedge clk);
		if(GAUGE? (Stalled || (MaxOccupancy != 2*DEPTH)) : (!Stalled || (MaxOccupancy < DEPTH) || (MaxOccupancy >= 2*DEPTH))) begin
			$error("Maximum occupancy %0d with irdy %s.", MaxOccupancy, Stalled? "dropped" : "high");
			RunErrors++;
		end
		ordy <= 1;
		while(Occupancy > 0)  @(posedge clk);
		repeat(4) @(posedge clk);

		// fifo_gauge's log: a header and one line per input
		if(GAUGE && (DATA_LOGFILE != "")) begin
			automatic int  fd = $fopen(DATA_LOGFILE, "r");
			automatic int unsigned  lines = 0;
			automatic string  line;
			while($fgets(line, fd))  lines++;
			$fclose(fd);
			if(lines != 1 + Inputs) begin
				$error("Log with %0d lines for %0d inputs.", lines, Inputs);
				RunErrors++;
			end
		end

		if(Errors + CountErrors + RunErrors == 0)  $display("RESULT PASS inputs=%0d maxcount=%0d", Inputs, maxcount);
		else  $display("RESULT FAIL errors=%0d/%0d/%0d", Errors, CountErrors, RunErrors);
		$finish;
	end

endmodule : fifo_axi_tb
