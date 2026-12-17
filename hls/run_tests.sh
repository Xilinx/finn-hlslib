#!/bin/bash
#############################################################################
# Copyright Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
#
# @author	Thomas B. Preußer <thomas.preusser@amd.com>
#############################################################################
# shellcheck disable=SC1091,SC2034
shopt -s nullglob globstar

# If asserted, logs are kept beside the projects in build/hls/.
((${KEEP_LOG:=0}))
# Limit the number of parallel worker processes for simulation.
((${MAX_WORKERS:=9}))

# Change into script location
if ! cd "$(dirname -- "${BASH_SOURCE[0]}")"; then
	echo 1>&2 "Cannot change into test directory."
	exit 2
fi

# Load shared facilities
source ../scripts/run_tests.sh

# Vitis HLS runs in the build tree, so its by-products stay out of the sources
src=$(pwd)
bld=../build/hls

# Test Execution Recipe invoking Vitis HLS: a test is <spec>[@<config>]; the
# configuration reaches the .hbc as HBC_CONFIG. Its error count is the number of
# "ERROR:" lines if vitis-run exits successfully.
function run_test {
	local  log=/dev/null cfg=
	if [ "$KEEP_LOG" -gt 0 ]; then log="$bld/${1}.log"; fi
	if [[ "$1" == *@* ]]; then cfg=${1#*@}; fi
	# Each test runs in a directory of its own: vitis-run keeps its log files
	# (logs/hls_run_tcl.log) in the working directory
	mkdir -p "$bld/$1.run"
	(cd "$bld/$1.run" && HBC_CONFIG="$cfg" vitis-run --mode hls --tcl "$src/${1%%@*}.hbc") 2>&1 | tee "$log" \
		| exit "$(grep -c '^ERROR:')"
	exit $((PIPESTATUS[0] + PIPESTATUS[2]))
}

# Named configurations of an .hbc file
function list_configs {
	sed -nE 's/.*run_test[[:space:]].*-config[[:space:]]+([^[:space:]]+).*/\1/p' "$1"
}

# Discover and execute tests in this script's location
run_tests_by_extension hbc "$@"
