/****************************************************************************
 * Copyright (C) 2026, Advanced Micro Devices, Inc.
 * SPDX-License-Identifier: MIT
 *
 * @brief	Single DSPFP32 fused multiply-add r = c + a*b.
 * @author	Shane Fleming <shane.fleming@amd.com>
 *
 * @description
 *	The Horner stage of the FP32 polynomial evaluations of pwpolyf and
 *	softmaxf (exp). Latency: 4 cycles.
 ***************************************************************************/

module pwpolyf_dspfp32 (
	input  logic         clk,
	input  logic         rst,

	input  logic [31:0]  a,
	input  logic [31:0]  b,
	input  logic [31:0]  c,

	output logic [31:0]  r,
	input  logic         rvld
);
`default_nettype none

	// FMA opmode: FPA_OUT = C + A*B
	//  FPOPMODE[6:5] = 00 (no sign flip on C or M)
	//  FPOPMODE[4:2] = 110 (select C for W mux, M for Z mux -- add path)
	//  FPOPMODE[1:0] = 01 (FP mode enable)
	localparam logic [6:0]  MODE_FMA = 7'b00_110_01;

	uwire  invalid;
	uwire  overflow;
	uwire  underflow;

	DSPFP32 #(
		.A_FPTYPE("B32"),
		.A_INPUT("DIRECT"),
		.BCASCSEL("B"),
		.B_D_FPTYPE("B32"),
		.B_INPUT("DIRECT"),
		.PCOUTSEL("FPA"),
		.USE_MULT("MULTIPLY"),
		.IS_CLK_INVERTED(1'b0),
		.IS_FPINMODE_INVERTED(1'b0),
		.IS_FPOPMODE_INVERTED(7'b0000000),
		.IS_RSTA_INVERTED(1'b0),
		.IS_RSTB_INVERTED(1'b0),
		.IS_RSTC_INVERTED(1'b0),
		.IS_RSTD_INVERTED(1'b0),
		.IS_RSTFPA_INVERTED(1'b0),
		.IS_RSTFPINMODE_INVERTED(1'b0),
		.IS_RSTFPMPIPE_INVERTED(1'b0),
		.IS_RSTFPM_INVERTED(1'b0),
		.IS_RSTFPOPMODE_INVERTED(1'b0),
		.ACASCREG(1),
		.AREG(1),
		.FPA_PREG(1),
		.FPBREG(1),
		.FPCREG(3),          // C needs 3 pipeline stages to align with M output
		.FPDREG(0),
		.FPMPIPEREG(1),
		.FPM_PREG(1),
		.FPOPMREG(0),
		.INMODEREG(0),
		.RESET_MODE("SYNC")
	) DSPFP32_inst (
		.ACOUT_EXP(), .ACOUT_MAN(), .ACOUT_SIGN(),
		.BCOUT_EXP(), .BCOUT_MAN(), .BCOUT_SIGN(),
		.PCOUT(),
		.FPM_INVALID(), .FPM_OVERFLOW(), .FPM_UNDERFLOW(), .FPM_OUT(),
		.FPA_INVALID(invalid), .FPA_OVERFLOW(overflow), .FPA_UNDERFLOW(underflow), .FPA_OUT(r),
		.ACIN_EXP('x), .ACIN_MAN('x), .ACIN_SIGN('x),
		.BCIN_EXP('x), .BCIN_MAN('x), .BCIN_SIGN('x),
		.PCIN('x),
		.CLK(clk),
		.FPINMODE('1),       // Select B path (not D)
		.FPOPMODE(MODE_FMA),
		.A_SIGN(a[31]), .A_EXP(a[30:23]), .A_MAN(a[22:0]),
		.B_SIGN(b[31]), .B_EXP(b[30:23]), .B_MAN(b[22:0]),
		.C(c),
		.D_SIGN('x), .D_EXP('x), .D_MAN('x),
		.ASYNC_RST('0),
		.CEA1('0), .CEA2('1),
		.CEB('1), .CEC('1), .CED('0),
		.CEFPA('1), .CEFPINMODE('0), .CEFPM('1), .CEFPMPIPE('1), .CEFPOPMODE('0),
		.RSTA('0), .RSTB('0), .RSTC('0), .RSTD('0),
		.RSTFPA('0), .RSTFPINMODE('0), .RSTFPM('0), .RSTFPMPIPE('0), .RSTFPOPMODE('0)
	);

	// Simulation-time warnings
	always_ff @(posedge clk) begin
		if(!rst && rvld) begin
			assert(!invalid) else $warning("%m generated invalid output.");
			assert(!overflow) else $warning("%m generated an overflow.");
			assert(!underflow) else $warning("%m generated an underflow.");
		end
	end

`default_nettype wire
endmodule : pwpolyf_dspfp32
