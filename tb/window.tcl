###############################################################################
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: BSD-3-Clause
###############################################################################
# Unit test of window(): csim of all configurations of window_top.hpp with the
# first project, synthesis and cosim of each top.
#
#  Env: WINDOW_CFGS  tops as cfg[:SELECT[:RAM_STYLE]] (see window_top.hpp),
#                    default: both selections and all row buffer storages over
#                    lanes, sub-beats, replay, stride, dilation and CF > 1
#       CSIM, SYN, COSIM  enable steps (default: 1 1 1)
proc env_or {name dflt} { expr {[info exists ::env($name)] ? $::env($name) : $dflt} }
set tops [env_or WINDOW_CFGS {15 15:MUX 5 3 6 16 12 17:MUX:BLOCK 18::BLOCK}]
set csim [env_or CSIM 1]
foreach top $tops {
	lassign [split $top :] cfg sel ram
	set flags "-std=c++14 -I$::env(FINN_HLS_ROOT) -I$::env(FINN_HLS_ROOT)/tb -DWINDOW_CFG=$cfg"
	if {$sel ne ""} { append flags " -DWINDOW_SELECT=$sel" }
	if {$ram ne ""} { append flags " -DWINDOW_RAM_STYLE=$ram" }
	open_project -reset hls-syn-window-[string map {: _} $top]
	add_files window_top.cpp -cflags $flags
	add_files -tb window_tb.cpp -cflags $flags
	set_top window_top
	open_solution sol1
	set_part xczu7ev-ffvc1156-2-e
	create_clock -period 3.333 -name default
	if {$csim} {
		csim_design
		set csim 0
	}
	if {[env_or SYN 1]}   { csynth_design }
	if {[env_or COSIM 1]} { cosim_design }
	close_project
}
exit
