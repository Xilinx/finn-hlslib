###############################################################################
# Copyright (C) Advanced Micro Devices, Inc.
# SPDX-License-Identifier: BSD-3-Clause
###############################################################################
# Composability test: csim, synthesis with the II check and cosim of the tops
# of compose_top.hpp, two kernel instances with identical template arguments
# in one top, which must keep their states apart.
#
#  Env: COMPOSE_TOPS  tops to run (default: both)
#       COMPOSE_FLAGS extra compiler flags
#       CSIM, SYN, COSIM  enable steps (default: 1 1 1)
proc env_or {name dflt} { expr {[info exists ::env($name)] ? $::env($name) : $dflt} }
source [file join [file dirname [info script]] ii_check.tcl]
set tops [env_or COMPOSE_TOPS {dotp_class_top input_gen_class_top}]
# a failing step fails the test
set fails {}
proc outcome {top step failed} {
	puts "COMPOSE $top $step: [expr {$failed ? {FAIL} : {PASS}}]"
	if {$failed} { lappend ::fails "$top $step" }
}
foreach top $tops {
	set flags "-std=c++14 -I$::env(FINN_HLS_ROOT) -I$::env(FINN_HLS_ROOT)/tb -DCOMPOSE_TOP=$top [env_or COMPOSE_FLAGS {}]"
	if {[string match dotp_* $top]} { append flags " -DCOMPOSE_DOTP" }
	open_project -reset hls-syn-$top
	add_files compose_top.cpp -cflags $flags
	add_files -tb compose_tb.cpp -cflags $flags
	set_top $top
	open_solution sol1
	set_part xczu7ev-ffvc1156-2-e
	create_clock -period 3.333 -name default
	if {[env_or CSIM 1]} {
		outcome $top csim [catch {csim_design}]
	}
	if {[env_or SYN 1]} {
		if {[catch {csynth_design}]} {
			outcome $top csynth 1
			close_project
			continue
		}
		outcome $top csynth 0
		outcome $top ii [catch {check_ii hls-syn-$top $top}]
	}
	if {[env_or COSIM 1]} {
		outcome $top cosim [catch {cosim_design}]
	}
	close_project
}
if {[llength $fails]} { error "composability test failed: [join $fails {, }]" }
exit
