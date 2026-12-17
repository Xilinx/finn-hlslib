#!/bin/bash
#############################################################################
# Copyright Advanced Micro Devices, Inc.
# SPDX-License-Identifier: MIT
#
# @author	Thomas B. Preußer <thomas.preusser@amd.com>
# @description
#  Facilities to run a set of tests with monitored and controlled parallelism.
#  Each test is executed in a forked background shell by calling:
#	run_test $test &
#  The maximum parallelism of background workers can be customized by
#  defining the value of MAX_WORKERS.
#############################################################################

# Runs the passed set of tests under controlled parallelism.
function run_tests {
	# Limit the number of parallel worker processes for test execution.
	((${MAX_WORKERS:=6}))

	# Active Workers: PID -> TEST_ID
	declare -A workers
	# Collected Return Codes: TEST_ID -> EXIT_CODE
	declare -A errcodes

	# Collect finishing Workers until no more than the passed Limit are active
	function collect_workers {
		local  pid test code
		while :; do
			# Collect finished workers
			for pid in "${!workers[@]}"; do
				if ! kill -0 "$pid" 2>/dev/null; then
					test=${workers["$pid"]}
					wait "$pid"
					code=$?
					errcodes["$test"]="$code"
					unset  "workers[$pid]"

					echo "- $test -> $code"
				fi
			done
			# Return when done
			if [ "${#workers[@]}" -le "$1" ]; then return; fi
			# Pause before going for another sweep
			echo -ne "\033[3mWaiting: ${#workers[@]} active workers ...\033[23m"
			sleep 3
			echo -ne '\r\033[K'
		done
	}

	# Start simulation for the passed .abc file in a forked worker
	function start_test {
		echo "+ $1 ..."
		run_test "$1" &
		workers[$!]="$1"
	}


	# Run all available tests and record encountered error counts
	echo -e "Running tests with $MAX_WORKERS parallel workers:\n"
	local  test
	for test in "$@"; do
		# Wait if two many workers already active
		collect_workers $((MAX_WORKERS - 1))
		start_test "$test"
	done
	# Wait for all workers to terminate
	collect_workers 0
	echo

	# Print error summary and derive overall exit code
	local  overall=0 code msg
	echo -e "Summary:\n"
	for test in "${!errcodes[@]}"; do
		code="${errcodes[$test]}"
		if [ "$code" -eq 0 ]; then  msg=$'\e[92;1mPASS\e[0m'
		else
			if [ "$code" -gt 1 ]; then  msg='s'; else msg=''; fi
			msg="$(printf $'\e[91;1mFAIL\e[0m [%u error%s]' "$code" "$msg")"
			overall=1
		fi
		printf ' %-28s - %s\n' "$msg" "$test"
	done
	echo

	return "$overall"
}

# Discovers test specification files by their file name extension, possibly
# restricted by additionally provided glob patterns, and requests `run_tests`
# to run them. A specification declaring named configurations (reported by the
# caller's `list_configs <file>`, if defined) yields one test per configuration,
# `<spec>@<config>`; a pattern may name one configuration that way.
function run_tests_by_extension {

	# Shift off location and extension
	local  ext=$1
	shift

	# Expand specification files (under restricting patterns if given)
	local -a specs=()
	local -A only=()
	if [ $# -gt 0 ]; then
		local  p base f
		for p in "$@"; do
			p=${p%/}
			if [ -d "$p" ]; then
				# A directory selects its test targets
				for f in "$p"/**/*."$ext"; do
					if ! declare -F accept_spec >/dev/null || accept_spec "$f"; then specs+=("$f"); fi
				done
				continue
			fi
			p=${p%".$ext"}
			base=${p%%@*}
			if [ "$base" != "$p" ]; then only["$base"]+=" ${p#*@}"; fi
# Allow globbing of the unquoted pattern.
# shellcheck disable=SC2206
			specs+=(${base}."$ext")
		done
	else
		# Select all tests throughout subdirectories, those the caller's
		# `accept_spec <file>` (if defined) accepts
		local  f
		for f in **/*."$ext"; do
			if ! declare -F accept_spec >/dev/null || accept_spec "$f"; then specs+=("$f"); fi
		done
	fi

	# Expand configurations
	local -a tests=()
	local  spec name cfg
	for spec in "${specs[@]}"; do
		name=${spec%".$ext"}
		local -a cfgs=()
		if [ -n "${only[$name]}" ]; then
			read -r -a cfgs <<< "${only[$name]}"
		elif declare -F list_configs >/dev/null; then
			mapfile -t cfgs < <(list_configs "$spec")
		fi
		if [ ${#cfgs[@]} -eq 0 ]; then
			tests+=("$name")
		else
			for cfg in "${cfgs[@]}"; do tests+=("$name@$cfg"); done
		fi
	done

	# Request tests to be run
	run_tests "${tests[@]}"
}
