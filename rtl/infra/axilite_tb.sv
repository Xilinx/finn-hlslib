/******************************************************************************
 * Copyright (C) 2024, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *****************************************************************************/

module axilite_tb #(
	int unsigned  AXI_DATA_WIDTH = 32,
	int unsigned  IP_ADDR_WIDTH  = 11,
	int unsigned  IP_DATA_WIDTH  = 83
)();
	localparam int unsigned  IP_DATA_FOLD   = 1 + (IP_DATA_WIDTH-1)/AXI_DATA_WIDTH;
	localparam int unsigned  IP_DATA_STRIDE = 2**$clog2(IP_DATA_FOLD);
	localparam int unsigned  AXI_ADDR_WIDTH = $clog2(IP_DATA_FOLD) + IP_ADDR_WIDTH + 2;
	localparam string  CONFIG_NAME = (IP_DATA_WIDTH == 17)? "single" :
	                                (IP_DATA_WIDTH == 83)? "folded" : "custom";
	typedef logic [IP_ADDR_WIDTH-1:0]  addr_t;
	typedef logic [IP_DATA_WIDTH-1:0]  data_t;
	int unsigned  ScriptedCompared = 0;
	int unsigned  RandomCompared = 0;
	int unsigned  RandomExpected = 0;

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
	// DUT

	// Write Channels
	uwire  awready;
	logic  awvalid;
	logic [AXI_ADDR_WIDTH-1:0]  awaddr;
	uwire  wready;
	logic  wvalid;
	logic [AXI_DATA_WIDTH-1:0]  wdata;
	logic  bready;
	uwire  bvalid;
	uwire [1:0]  bresp;

	// Read Channels
	uwire  arready;
	logic  arvalid;
	logic [AXI_ADDR_WIDTH-1:0]  araddr;
	logic  rready;
	uwire  rvalid;
	uwire [1:0]  rresp;
	uwire [AXI_DATA_WIDTH-1:0]  rdata;

	// IP-side Interface
	uwire  ip_en;
	uwire  ip_wen;
	uwire [IP_ADDR_WIDTH-1:0]  ip_addr;
	uwire [IP_DATA_WIDTH-1:0]  ip_wdata;
	logic  ip_rack;
	logic [IP_DATA_WIDTH-1:0]  ip_rdata;

	axilite #(
		.ADDR_WIDTH(AXI_ADDR_WIDTH),
		.DATA_WIDTH(AXI_DATA_WIDTH),
		.IP_DATA_WIDTH(IP_DATA_WIDTH)
	) dut (
		.aclk(clk), .aresetn(!rst),

		.awready, .awvalid, .awprot('x), .awaddr,
		.wready,  .wvalid,  .wstrb('1),  .wdata,
		.bready, .bvalid, .bresp,

		.arready, .arvalid, .arprot('x), .araddr,
		.rready,  .rvalid,  .rresp,      .rdata,

		.ip_en, .ip_wen,
		.ip_addr, .ip_wdata,
		.ip_rack, .ip_rdata
	);

	initial begin
		$display("TEST top=axilite_tb config=%s stage=sim IP_DATA_WIDTH=%0d AXI_DATA_WIDTH=%0d dut_ip_rdata_bits=%0d dut_rdata_bits=%0d",
		         CONFIG_NAME, IP_DATA_WIDTH, AXI_DATA_WIDTH, $bits(dut.ip_rdata), $bits(dut.rdata));
		assert($bits(dut.ip_rdata) == IP_DATA_WIDTH) else begin
			$display("RESULT FAIL DUT IP read-data width");
			$fatal(1, "DUT ip_rdata has %0d bits instead of %0d.", $bits(dut.ip_rdata), IP_DATA_WIDTH);
		end
		assert($bits(dut.rdata) == AXI_DATA_WIDTH) else begin
			$display("RESULT FAIL DUT AXI read-data width");
			$fatal(1, "DUT rdata has %0d bits instead of %0d.", $bits(dut.rdata), AXI_DATA_WIDTH);
		end
	end

	always @(posedge clk) begin : check_known_outputs
		if(!rst) begin
			assert(!$isunknown({arready, rvalid, awready, wready, bvalid}) &&
			       (!rvalid || !$isunknown({rdata, rresp}))) else begin
				$display("RESULT FAIL unknown AXI-Lite output ARREADY=%b RVALID=%b AWREADY=%b WREADY=%b BVALID=%b RDATA=%h RRESP=%b",
				         arready, rvalid, awready, wready, bvalid, rdata, rresp);
				$fatal(1, "Unknown AXI-Lite output.");
			end
		end
	end : check_known_outputs

	//-----------------------------------------------------------------------
	// Client Stub
	logic  Scripted = 1;
	logic  ReplyHold = 0;
	if(1) begin : blkClient
		data_t  Mem[2**IP_ADDR_WIDTH] = '{ default: 'x };

		data_t  ReplyQ[$];
		int unsigned  ReplyAt[$];
		int unsigned  Cycle = 0;
		logic   RAck = 0;
		data_t  RData = 'x;
		always_ff @(posedge clk) begin
			if(rst) begin
				ReplyQ <= {};
				ReplyAt <= {};
				Cycle <= 0;
				RAck  <= 0;
				RData <= 'x;
			end
			else begin
				Cycle <= Cycle + 1;
				// Read Reply
				RAck <= 0;
				RData <= 'x;
				if(ReplyQ.size() && (Scripted? ((Cycle >= ReplyAt[0]) && !ReplyHold) : ($urandom()%7 != 0))) begin
					void'(ReplyAt.pop_front());
					RAck <= 1;
					RData <= ReplyQ.pop_front();
				end

				// Request Issuing
				if(ip_en) begin
					if(ip_wen)  Mem[ip_addr] <= ip_wdata;
					else begin
						ReplyQ.push_back(Mem[ip_addr]);
						ReplyAt.push_back(Cycle + 6);
					end
				end
			end
		end
		assign	ip_rack = RAck;
		assign	ip_rdata = RData;

	end : blkClient

	//-----------------------------------------------------------------------
	// Stimulus
	task issue_write(input addr_t  addr, input data_t  data);
		fork
			// Address
			for(int unsigned  j = 0; j < IP_DATA_FOLD; j++) begin
				while($urandom()%13 == 0) @(posedge clk);
				awvalid <= 1;
				awaddr  <= (addr*IP_DATA_STRIDE + j) << 2;
				@(posedge clk iff awready);
				awvalid <= 0;
				awaddr  <= 'x;
			end
			// Data
			for(int unsigned  j = 0; j < IP_DATA_FOLD; j++) begin
				while($urandom()%13 == 0) @(posedge clk);
				wvalid <= 1;
				wdata  <= data;
				@(posedge clk iff wready);
				data = { {(AXI_DATA_WIDTH){1'bx}}, data } >> AXI_DATA_WIDTH;
				wvalid <= 0;
				wdata  <= 'x;
			end
		join
	endtask : issue_write
	task issue_read(input addr_t  addr);
		// Address
		for(int unsigned  j = 0; j < IP_DATA_FOLD; j++) begin
			while($urandom()%13 == 0) @(posedge clk);
			arvalid <= 1;
			araddr  <= (addr*IP_DATA_STRIDE + j) << 2;
			@(posedge clk iff arready);
			arvalid <= 0;
			araddr  <= 'x;
		end
	endtask : issue_read
	task take_scripted_reply(input logic [AXI_DATA_WIDTH-1:0]  exp);
		@(negedge clk);
		rready <= 1;
		@(posedge clk iff rvalid);
		ScriptedCompared++;
		$display("COMPARE top=axilite_tb config=%s stage=sim phase=scripted compared=%0d actual=%0x expected=%0x",
		         CONFIG_NAME, ScriptedCompared, rdata, exp);
		assert((rresp === '0) && (rdata === exp)) else begin
			$display("RESULT FAIL scripted read back %0x instead of %0x compared=%0d", rdata, exp, ScriptedCompared);
			$fatal(1, "Scripted read back %0x instead of %0x.", rdata, exp);
		end
		rready <= 0;
	endtask : take_scripted_reply
	task read_scripted_word(input addr_t  addr, input int unsigned  j, input data_t  data);
		@(negedge clk);
		arvalid <= 1;
		araddr  <= (addr*IP_DATA_STRIDE + j) << 2;
		@(posedge clk iff arready);
		arvalid <= 0;
		araddr  <= 'x;
		take_scripted_reply(AXI_DATA_WIDTH'(data >> j*AXI_DATA_WIDTH));
	endtask : read_scripted_word

	// Distinct contents per address, version and bus word
	function data_t  pattern(input addr_t  addr, input int unsigned  ver);
		automatic logic [IP_DATA_FOLD-1:0][AXI_DATA_WIDTH-1:0]  words;
		for(int unsigned  j = 0; j < IP_DATA_FOLD; j++)  words[j] = 'h5 | (j << 4) | (addr << 8) | (ver << 12);
		return  data_t'(words);
	endfunction : pattern

	data_t  RefMem[2**IP_ADDR_WIDTH] = '{ default: 'x };
	int unsigned  WrCnt = 0;
	logic [AXI_DATA_WIDTH-1:0]  RdQ[$];
	initial begin

		// Write Channels
		awvalid = 0;
		awaddr = 'x;
		wvalid = 0;
		wdata = 'x;
		bready = 0;

		// Read Channels
		arvalid = 0;
		araddr = 'x;
		rready = 0;

		@(posedge clk iff !rst);

		// Two distinct initialized words, replies six cycles after each IP
		// request. Release the fixed stall independently of the second reply:
		// a correct slave waits to issue that read until the first is taken.
		if(IP_DATA_FOLD == 1) begin
			WrCnt += 2;
			issue_write(0, data_t'('h13579));
			issue_write(1, data_t'('h02468));
			wait(WrCnt == 0);
			@(negedge clk);
			fork
				begin
					arvalid <= 1;
					araddr <= 0;
					@(posedge clk iff arready);
					araddr <= 4;
					@(posedge clk iff arready);
					arvalid <= 0;
					araddr <= 'x;
				end
				begin
					repeat(24) @(posedge clk);
					take_scripted_reply(AXI_DATA_WIDTH'(data_t'('h13579)));
					take_scripted_reply(AXI_DATA_WIDTH'(data_t'('h02468)));
				end
			join
			$display("Scripted delayed reads completed.");
		end

		// A read of address 2 pending at the IP while writes of all words of
		// addresses 2 and 3 complete. Its reply is then stalled on R. The read
		// returns the IP word as it was when its word 0 was issued to the IP,
		// all of its words from that one sample. Later reads see the writes.
		begin
			WrCnt += 2*IP_DATA_FOLD;
			issue_write(2, pattern(2, 0));
			issue_write(3, pattern(3, 0));
			wait(WrCnt == 0);

			ReplyHold <= 1;
			@(negedge clk);
			arvalid <= 1;
			araddr  <= (2*IP_DATA_STRIDE) << 2;
			@(posedge clk iff arready);
			arvalid <= 0;
			araddr  <= 'x;
			@(posedge clk iff ip_en && !ip_wen);
			WrCnt += 2*IP_DATA_FOLD;
			issue_write(2, pattern(2, 1));
			issue_write(3, pattern(3, 1));
			wait(WrCnt == 0);
			ReplyHold <= 0;
			repeat(12) @(posedge clk);
			take_scripted_reply(AXI_DATA_WIDTH'(pattern(2, 0)));
			for(int unsigned  j = 1; j < IP_DATA_FOLD; j++)  read_scripted_word(2, j, pattern(2, 0));

			for(int unsigned  j = 0; j < IP_DATA_FOLD; j++)  read_scripted_word(2, j, pattern(2, 1));
			for(int unsigned  j = 0; j < IP_DATA_FOLD; j++)  read_scripted_word(3, j, pattern(3, 1));
			$display("Scripted read during writes completed.");
		end
		Scripted <= 0;

		// Full Initialization
		foreach(RefMem[i]) begin
			automatic data_t  val = i;

			WrCnt += IP_DATA_FOLD;
			issue_write(i, val);
			RefMem[i] = val;
		end

		// Randomized Readbacks and Occassional Contents Update
		repeat(1234) begin
			automatic addr_t  addr;
			automatic data_t  data;
			std::randomize(addr);

			if($urandom()%31 == 0) @(posedge clk);
			randcase
			17: begin // Readback
				data = RefMem[addr];
				for(int unsigned  j = 0; j < IP_DATA_FOLD; j++) begin
					RdQ.push_back(data);
					RandomExpected++;
					data >>= AXI_DATA_WIDTH;
				end
				issue_read(addr);
			end
			1: begin // Update
				std::randomize(data);

				WrCnt += IP_DATA_FOLD;
				issue_write(addr, data);
				RefMem[addr] = data;
			end
			endcase
		end

		repeat(20) @(posedge clk);
		assert(WrCnt == 0) else begin
			$display("RESULT FAIL missing write confirmation");
			$error("Missing write confirmation.");
			$stop;
		end
		assert(RdQ.size() == 0) else begin
			$display("RESULT FAIL missing reply");
			$error("Missing reply.");
			$stop;
		end

		assert((ScriptedCompared == ((IP_DATA_FOLD == 1)? 2 : 0) + 3*IP_DATA_FOLD) &&
		       (RandomCompared == RandomExpected) && (RandomCompared > 0)) else begin
			$display("RESULT FAIL comparison coverage scripted=%0d random=%0d random_expected=%0d",
			         ScriptedCompared, RandomCompared, RandomExpected);
			$fatal(1, "Incomplete AXI-Lite readback comparisons.");
		end
		$display("RESULT PASS top=axilite_tb config=%s stage=sim IP_DATA_WIDTH=%0d compared=%0d scripted=%0d random=%0d random_expected=%0d",
		         CONFIG_NAME, IP_DATA_WIDTH, ScriptedCompared + RandomCompared,
		         ScriptedCompared, RandomCompared, RandomExpected);
		$finish;
	end

	// Write Confirmation Checker
	initial begin
		bready = 0;
		@(posedge clk iff !rst);

		forever begin
			while($urandom()%23 == 0) @(posedge clk);
			bready <= 1;
			@(posedge clk iff bvalid);
			assert(bresp == '0) else begin
				$display("RESULT FAIL write error");
				$error("Write error.");
				$stop;
			end
			assert(WrCnt > 0) else begin
				$display("RESULT FAIL spurious write confirmation");
				$error("Spurious write confirmation.");
				$stop;
			end
			bready <= 0;
			WrCnt--;
		end
	end

	// Read Reply Checker
	initial begin
		@(posedge clk iff !rst && !Scripted);

		forever begin
			automatic logic [AXI_DATA_WIDTH-1:0]  exp;

			while($urandom()%23 == 0) @(posedge clk);
			if($urandom()%5 == 0) repeat(12) @(posedge clk);
			rready <= 1;
			@(posedge clk iff rvalid);
			assert(rresp == '0) else begin
				$display("RESULT FAIL read error");
				$error("Read error.");
				$stop;
			end
			assert(RdQ.size() > 0) else begin
				$display("RESULT FAIL spurious reply");
				$error("Spurious reply.");
				$stop;
			end
			exp = RdQ.pop_front();
			RandomCompared++;
			assert(rdata == exp) else begin
				$display("RESULT FAIL read back %0x instead of %0x compared=%0d scripted=%0d random=%0d",
				         rdata, exp, ScriptedCompared + RandomCompared, ScriptedCompared, RandomCompared);
				$error("Read back %0x instead of %0x.", rdata, exp);
				$stop;
			end
			rready <= 0;
		end
	end

	initial begin
		#2ms;
		$display("RESULT FAIL timeout");
		$fatal(1, "Timed out waiting for AXI-Lite transactions.");
	end

endmodule : axilite_tb
