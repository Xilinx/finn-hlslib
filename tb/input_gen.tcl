##############################################################################
# Copyright (C) 2026, Advanced Micro Devices, Inc.
# All rights reserved.
#
# SPDX-License-Identifier: BSD-3-Clause
###############################################################################
# Unit test of input_gen<>: csim of all checks with the first project,
# synthesis, the II check and cosim of each top.
#
#  Env: CSIM, SYN, COSIM  enable steps (default: 1 1 1)
proc env_or {name dflt} { expr {[info exists ::env($name)] ? $::env($name) : $dflt} }
source [file join [file dirname [info script]] ii_check.tcl]
set csim [env_or CSIM 1]
foreach top {input_gen_top input_gen_scatter_top} {
	open_project -reset hls-syn-$top
	add_files input_gen_top.cpp -cflags "-std=c++14 -I$::env(FINN_HLS_ROOT) -I$::env(FINN_HLS_ROOT)/tb"
	add_files -tb input_gen_tb.cpp -cflags "-std=c++14 -I$::env(FINN_HLS_ROOT) -I$::env(FINN_HLS_ROOT)/tb"
	set_top $top
	open_solution sol1
	set_part xczu3eg-sbva484-1-i
	create_clock -period 5 -name default
	if {$csim} {
		csim_design
		set csim 0
	}
	if {[env_or SYN 1]} {
		csynth_design
		check_ii hls-syn-$top $top
	}
	if {[env_or COSIM 1]} { cosim_design }
	close_project
}
exit
