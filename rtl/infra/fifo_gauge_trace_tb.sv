/****************************************************************************
 * Copyright (C) Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Trace check of fifo_gauge: runs fifo_gauge_tb and compares the
 *		data log of fifo_gauge with the testbench's reference.
 * @author	Thomas B. Preußer <thomas.preusser@amd.com>
 *
 * @description
 *  Replaces FINN's former fifo/sim.sh: at the end of the simulation, the
 *  data lines of fifo_trace.log, written by fifo_gauge (DATA_LOGFILE), must
 *  equal fifo_ref.log, written by fifo_gauge_tb, line by line. Comment lines
 *  ('#') and simulator notes ('[') of the trace are skipped.
 ***************************************************************************/

module fifo_gauge_trace_tb;

	fifo_gauge_tb  tb();

	// Next data line of a log, "" at its end
	function automatic string next_line(int  fd);
		string  line;
		while($fgets(line, fd)) begin
			if((line.len() > 0) && (line[line.len()-1] == "\n"))  line = line.substr(0, line.len()-2);
			if((line.len() > 0) && (line[0] != "#") && (line[0] != "["))  return  line;
		end
		return  "";
	endfunction : next_line

	final begin
		automatic int  ref_fd;
		automatic int  trc_fd;
		automatic int unsigned  lines = 0;
		automatic int unsigned  errors = 0;

		$fflush();	// the trace may still be open in fifo_gauge
		ref_fd = $fopen("fifo_ref.log", "r");
		trc_fd = $fopen("fifo_trace.log", "r");
		if(!ref_fd || !trc_fd) begin
			$error("Cannot open fifo_ref.log or fifo_trace.log.");
			errors++;
		end
		else begin
			forever begin
				automatic string  r = next_line(ref_fd);
				automatic string  t = next_line(trc_fd);
				if((r == "") && (t == ""))  break;
				if(r != t) begin
					$error("Trace mismatch at data line %0d: %s instead of %s", lines+1, t, r);
					errors++;
					break;
				end
				lines++;
			end
			$fclose(ref_fd);
			$fclose(trc_fd);
			if((errors == 0) && (lines == 0)) begin
				$error("Empty reference and trace.");
				errors++;
			end
		end

		if(errors == 0)  $display("RESULT PASS: trace matches reference (%0d lines)", lines);
		else             $display("RESULT FAIL: trace mismatch");
	end

endmodule : fifo_gauge_trace_tb
