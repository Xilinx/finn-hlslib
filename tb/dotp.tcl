###############################################################################
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: BSD-3-Clause
###############################################################################
# Unit test of dotp() and dotp_dw(): csim of all configurations of
# dotp_top.hpp with the first project, synthesis and cosim of each top.
#
#  Env: DOTP_CFGS  tops as cfg[:legacy|:composite] (see dotp_top.hpp), legacy
#                  selecting the Matrix_/Vector_Vector_Activate_Batch
#                  reference, composite the input_gen<> replay with dotp(),
#                  default: dense and depthwise, streamed and embedded,
#                  PE/SIMD/SF/NF 1 and > 1, XNOR popcount, bipolar x int,
#                  LUT and DSP MACs, single-beat dot products
#       CSIM, SYN, COSIM  enable steps (default: 1 1 1)
#  The synthesis of each top is followed by the II check (ii_check.tcl).
proc env_or {name dflt} { expr {[info exists ::env($name)] ? $::env($name) : $dflt} }
source [file join [file dirname [info script]] ii_check.tcl]
set tops [env_or DOTP_CFGS {0 2 3 5 8 9 10 11 12 13 14 15 16 23 24 25}]
set csim [env_or CSIM 1]
foreach top $tops {
	lassign [split $top :] cfg variant
	set flags "-std=c++14 -I$::env(FINN_HLS_ROOT) -I$::env(FINN_HLS_ROOT)/tb -DDOTP_CFG=$cfg"
	open_project -reset hls-syn-dotp-[string map {: _} $top]
	add_files dotp_top.cpp -cflags $flags
	add_files -tb dotp_tb.cpp -cflags $flags
	set topfn [expr {$variant ne "" ? "${variant}_top" : "dotp_top"}]
	set_top $topfn
	open_solution sol1
	set_part xczu7ev-ffvc1156-2-e
	create_clock -period 3.333 -name default
	if {$csim} {
		csim_design
		set csim 0
	}
	if {[env_or SYN 1]} {
		csynth_design
		check_ii hls-syn-dotp-[string map {: _} $top] $topfn
	}
	if {[env_or COSIM 1]} { cosim_design }
	close_project
}
exit
