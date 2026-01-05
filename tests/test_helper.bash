#!/usr/bin/env bash
##
## Test helper for BATS tests
## Sets up common test environment and utilities
##

# Get the directory where test files are located
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$TESTS_DIR")"

# Export for use in tests
export TESTS_DIR
export PROJECT_DIR

# Set up minimal environment for testing
export SCRIPT_DIR="$PROJECT_DIR"

# Helper function to source a script without executing main logic
# Usage: source_script "script-name.sh"
source_script() {
	local script="$PROJECT_DIR/$1"
	if [[ -f "$script" ]]; then
		# shellcheck disable=SC1090
		source "$script"
	else
		echo "Script not found: $script" >&2
		return 1
	fi
}

# Helper to check if a command exists
command_exists() {
	command -v "$1" &>/dev/null
}

# Helper to create a temporary directory for test isolation
setup_temp_dir() {
	TEST_TEMP_DIR="$(mktemp -d)"
	export TEST_TEMP_DIR
}

# Helper to clean up temporary directory
teardown_temp_dir() {
	if [[ -n "${TEST_TEMP_DIR:-}" && -d "$TEST_TEMP_DIR" ]]; then
		rm -rf "$TEST_TEMP_DIR"
	fi
}

# Helper to skip test if command not available
skip_if_missing() {
	if ! command_exists "$1"; then
		skip "$1 is not installed"
	fi
}

# Helper to run a script and capture output
run_script() {
	local script="$PROJECT_DIR/$1"
	shift
	run bash "$script" "$@"
}

# Assert file exists
assert_file_exists() {
	[[ -f "$1" ]] || {
		echo "Expected file to exist: $1" >&2
		return 1
	}
}

# Assert directory exists
assert_dir_exists() {
	[[ -d "$1" ]] || {
		echo "Expected directory to exist: $1" >&2
		return 1
	}
}

# Assert output contains string
assert_output_contains() {
	[[ "$output" == *"$1"* ]] || {
		echo "Expected output to contain: $1" >&2
		echo "Actual output: $output" >&2
		return 1
	}
}

# Assert command succeeds
assert_success() {
	[[ "$status" -eq 0 ]] || {
		echo "Expected success (exit 0), got exit $status" >&2
		echo "Output: $output" >&2
		return 1
	}
}

# Assert command fails
assert_failure() {
	[[ "$status" -ne 0 ]] || {
		echo "Expected failure (exit non-zero), got exit 0" >&2
		echo "Output: $output" >&2
		return 1
	}
}
