##############################################################################
# Copyright (C) 2026, Advanced Micro Devices, Inc.
# All rights reserved.
#
# SPDX-License-Identifier: BSD-3-Clause
###############################################################################
# check_ii: fails unless the synthesized top of a free-running kernel takes a
# beat every cycle, i.e. its interval is 1.
proc check_ii {proj top} {
	set f [open [file join $proj sol1 syn report ${top}_csynth.xml]]
	set xml [read $f]
	close $f
	# a pipelined top reports its II, a dataflow top the largest process II
	if {![regexp {<PipelineInitiationInterval>(\d+)</PipelineInitiationInterval>} $xml -> ii] &&
	    ![regexp {<Interval-max>(\d+)</Interval-max>} $xml -> ii]} {
		error "$top: no interval in the synthesis report"
	}
	if {$ii != 1} {
		error "$top: II = $ii, expected 1"
	}
	puts "II check: $top at II = 1"
}
