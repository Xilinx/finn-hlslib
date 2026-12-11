###############################################################################
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: BSD-3-Clause
###############################################################################
# Unit test of TLAST insertion (finn::TLastMarkerOut) and removal
# (finn::TLastMarkerIn): csim with the first top, synthesis and cosim of each top.
set csim 1
foreach top {last_marker_out_top last_marker_in_top} {
	open_project -reset hls-syn-$top
	add_files last_marker_top.cpp -cflags "-std=c++14 -I$::env(FINN_HLS_ROOT) -I$::env(FINN_HLS_ROOT)/tb"
	add_files -tb last_marker_tb.cpp -cflags "-std=c++14 -I$::env(FINN_HLS_ROOT) -I$::env(FINN_HLS_ROOT)/tb"
	set_top $top
	open_solution sol1
	set_part xczu3eg-sbva484-1-i
	create_clock -period 5 -name default
	if {$csim} {
		csim_design
		set csim 0
	}
	csynth_design
	cosim_design
	close_project
}
exit
