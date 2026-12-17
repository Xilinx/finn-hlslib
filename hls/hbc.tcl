#############################################################################
# Copyright Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
#
# @author	Thomas B. Preusser <thomas.preusser@amd.com>
# @brief	Standard recipe for running HLS tests.
#
# An .hbc file sets hbc_caller_dir to its own directory, sources this file and
# calls `run_test <kernel> ?options?` once per configuration:
#   -config <name>      named configuration, built in its own project; when
#                       HBC_CONFIG is set, only that configuration runs
#   -top <fn>           top function (default <kernel>_top)
#   -src <files>        top sources (default <kernel>_top.cpp)
#   -tb <files>         testbench sources (default <kernel>_tb.cpp)
#   -part <part>        (default xczu3eg-sbva484-1-i)
#   -clock <ns>         (default 5)
#   -std <std>          C++ standard (default c++14)
#   -cflags <flags>     extra compiler flags, e.g. -D<CFG>=<n>
#   -stages <list>      of csim csynth cosim (default all three)
#   -ii <n>             require the synthesized top's interval to be n
#   -cosim_args <args>  extra cosim_design arguments
#   -cosim_from <rel>   skip cosim before this Vitis HLS release (e.g. 2025.2: free-
#                       running ap_ctrl_none tops cannot be co-simulated before)
#   -directives <cmds>  HLS configuration commands run before synthesis
#   -export <flow>      export the design as IP and run the flow (syn, impl)
# Kernels include each other relative to the hls/ root.
#############################################################################
set hbc_root [file normalize [file dirname [info script]]]

proc run_test {kernel args} {
	set opt [dict create \
		-config {} -top ${kernel}_top -src ${kernel}_top.cpp -tb ${kernel}_tb.cpp \
		-part xczu3eg-sbva484-1-i -clock 5 -std c++14 -cflags {} \
		-stages {csim csynth cosim} -ii {} -cosim_args {} -cosim_from {} -directives {} -export {}]
	foreach {key value} $args {
		if { ![dict exists $opt $key] } { error "run_test $kernel: unknown option $key" }
		dict set opt $key $value
	}
	set config [dict get $opt -config]
	if { [info exists ::env(HBC_CONFIG)] && $::env(HBC_CONFIG) ne {} && $::env(HBC_CONFIG) ne $config } {
		return
	}
	set stages [dict get $opt -stages]
	foreach s $stages {
		if { [lsearch {csim csynth cosim} $s] < 0 } { error "run_test $kernel: unknown stage $s" }
	}
	if { [lsearch $stages cosim] >= 0 && [lsearch $stages csynth] < 0 } {
		error "run_test $kernel: cosim needs csynth"
	}
	set from [dict get $opt -cosim_from]
	if { $from ne {} && [lsearch $stages cosim] >= 0 && [version -short] < $from } {
		puts "INFO: run_test $kernel: cosim skipped, Vitis HLS [version -short] predates $from"
		set stages [lsearch -all -inline -not $stages cosim]
	}

	# Setup Project in the repository's build/hls/, replicating the source hierarchy
	set src_dir $::hbc_caller_dir
	set group [string range $src_dir [expr {[string length $::hbc_root]+1}] end]
	# HLS project names take neither "@" nor "-"
	set name [expr {$config eq {} ? $kernel : "${kernel}_$config"}]
	set projdir [file normalize [file join $::hbc_root .. build hls $group ${name}.hls]]
	file mkdir [file dirname $projdir]
	open_project -reset $projdir
	set cflags "-std=[dict get $opt -std] -Wall -O2 -I${::hbc_root} [dict get $opt -cflags]"
	foreach f [dict get $opt -src] {
		add_files -cflags $cflags -csimflags "-Wno-unknown-pragmas" [file join $src_dir $f]
	}
	if { [lsearch $stages csim] >= 0 || [lsearch $stages cosim] >= 0 } {
		foreach f [dict get $opt -tb] {
			add_files -cflags $cflags -tb [file join $src_dir $f]
		}
	}

	# Configure Design
	set top [dict get $opt -top]
	set_top $top
	open_solution sol1 -reset
	set_part [dict get $opt -part]
	create_clock -period [dict get $opt -clock] -name default
	foreach cmd [dict get $opt -directives] { eval $cmd }

	# Execute Test Stages
	if { [lsearch $stages csim] >= 0 } { csim_design }
	if { [lsearch $stages csynth] >= 0 } {
		csynth_design
		if { [dict get $opt -ii] ne {} } { check_ii $projdir $top [dict get $opt -ii] }
	}
	if { [lsearch $stages cosim] >= 0 } { cosim_design {*}[dict get $opt -cosim_args] }
	if { [dict get $opt -export] ne {} } {
		export_design -rtl verilog -format ip_catalog -flow [dict get $opt -export]
	}
	close_project
}

# Fails unless the synthesized top takes a new input every `expected` cycles: a
# pipelined top reports its II, a dataflow top the largest process II.
proc check_ii {projdir top expected} {
	set f [open [file join $projdir sol1 syn report ${top}_csynth.xml]]
	set xml [read $f]
	close $f
	if {![regexp {<PipelineInitiationInterval>(\d+)</PipelineInitiationInterval>} $xml -> ii] &&
	    ![regexp {<Interval-max>(\d+)</Interval-max>} $xml -> ii]} {
		error "$top: no interval in the synthesis report"
	}
	if {$ii != $expected} {
		error "$top: II = $ii, expected $expected"
	}
	puts "II check: $top at II = $ii"
}
