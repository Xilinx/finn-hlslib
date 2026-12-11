###############################################################################
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: BSD-3-Clause
###############################################################################
# Unit test of the DMA kernels (dma.hpp) as FINN's IODMA uses them: csim with
# the first top, synthesis and cosim of each top.
#
#  Env: DMA_FLAGS  extra compiler flags (e.g. -DDMA_FREE for the former free
#                  functions)
#       CSIM, SYN, COSIM  enable steps (default: 1 1 1)
proc env_or {name dflt} { expr {[info exists ::env($name)] ? $::env($name) : $dflt} }
set csim [env_or CSIM 1]
foreach top {mem2stream_top mem2stream_wrap_top stream2mem_top} {
	set flags "-std=c++14 -I$::env(FINN_HLS_ROOT) -I$::env(FINN_HLS_ROOT)/tb [env_or DMA_FLAGS {}]"
	open_project -reset hls-syn-$top
	add_files dma_top.cpp -cflags $flags
	add_files -tb dma_tb.cpp -cflags $flags
	set_top $top
	open_solution sol1
	set_part xczu3eg-sbva484-1-i
	create_clock -period 5 -name default
	if {$csim} {
		csim_design
		set csim 0
	}
	if {[env_or SYN 1]}   { csynth_design }
	if {[env_or COSIM 1]} { cosim_design }
	close_project
}
exit
