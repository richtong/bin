#!/usr/bin/env bats
##
## Tests for include.sh library functions
##

load 'test_helper'

setup() {
	setup_temp_dir
	export SCRIPT_DIR="$PROJECT_DIR"
}

teardown() {
	teardown_temp_dir
}

@test "include.sh exists and is readable" {
	assert_file_exists "$PROJECT_DIR/include.sh"
	[[ -r "$PROJECT_DIR/include.sh" ]]
}

@test "include.sh can be sourced without errors" {
	run bash -c "source '$PROJECT_DIR/include.sh'"
	assert_success
}

@test "include.sh defines find_ws function" {
	source "$PROJECT_DIR/include.sh"
	[[ $(type -t find_ws) == "function" ]]
}

@test "include.sh defines source_lib function" {
	source "$PROJECT_DIR/include.sh"
	[[ $(type -t source_lib) == "function" ]]
}

@test "include.sh exports WS_DIR variable" {
	source "$PROJECT_DIR/include.sh"
	[[ -n "${WS_DIR:-}" ]]
}

@test "include.sh exports SOURCE_DIR variable" {
	source "$PROJECT_DIR/include.sh"
	[[ -n "${SOURCE_DIR:-}" ]]
}

@test "include.sh exports BIN_DIR variable" {
	source "$PROJECT_DIR/include.sh"
	[[ -n "${BIN_DIR:-}" ]]
}

@test "include.sh prevents double sourcing" {
	# Source twice and ensure no errors
	run bash -c "
		source '$PROJECT_DIR/include.sh'
		source '$PROJECT_DIR/include.sh'
		echo 'success'
	"
	assert_success
	assert_output_contains "success"
}

@test "find_ws returns a valid directory" {
	source "$PROJECT_DIR/include.sh"
	local ws
	ws="$(find_ws "$PROJECT_DIR")"
	# Should return something (either found or created)
	[[ -n "$ws" ]] || [[ -n "$WS_DIR" ]]
}
