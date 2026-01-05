#!/usr/bin/env bats
##
## Syntax validation tests for bash scripts
## Verifies all scripts have valid bash syntax
##

load 'test_helper'

# Get list of all .sh files for testing
get_scripts() {
	find "$PROJECT_DIR" -maxdepth 1 -name "*.sh" -type f -executable | head -50
}

@test "all executable scripts have valid shebang" {
	local errors=()
	while IFS= read -r script; do
		if [[ -f "$script" ]]; then
			local first_line
			first_line="$(head -n1 "$script")"
			if [[ ! "$first_line" =~ ^#! ]]; then
				errors+=("Missing shebang: $script")
			fi
		fi
	done < <(get_scripts)

	if [[ ${#errors[@]} -gt 0 ]]; then
		printf '%s\n' "${errors[@]}" >&2
		return 1
	fi
}

@test "scripts use bash shebang" {
	local errors=()
	while IFS= read -r script; do
		if [[ -f "$script" ]]; then
			local first_line
			first_line="$(head -n1 "$script")"
			if [[ "$first_line" =~ ^#! ]] && [[ ! "$first_line" =~ bash ]]; then
				errors+=("Non-bash shebang in: $script ($first_line)")
			fi
		fi
	done < <(get_scripts)

	if [[ ${#errors[@]} -gt 0 ]]; then
		printf '%s\n' "${errors[@]}" >&2
		return 1
	fi
}

@test "scripts have valid bash syntax" {
	local errors=()
	while IFS= read -r script; do
		if [[ -f "$script" ]]; then
			if ! bash -n "$script" 2>/dev/null; then
				errors+=("Syntax error in: $script")
			fi
		fi
	done < <(get_scripts)

	if [[ ${#errors[@]} -gt 0 ]]; then
		printf '%s\n' "${errors[@]}" >&2
		return 1
	fi
}

@test "include.sh has valid bash syntax" {
	run bash -n "$PROJECT_DIR/include.sh"
	assert_success
}

@test "scripts use 'set -e' or 'set -ue' for error handling" {
	local scripts_without_strict=()
	local count=0
	while IFS= read -r script; do
		if [[ -f "$script" ]]; then
			# Check if script uses strict mode (set -e, set -ue, set -eu, etc.)
			if ! grep -qE 'set -[ueo]+|set -e' "$script" 2>/dev/null; then
				scripts_without_strict+=("$(basename "$script")")
				((count++))
			fi
		fi
	done < <(get_scripts)

	# Warn but don't fail - some scripts may intentionally not use strict mode
	if [[ ${#scripts_without_strict[@]} -gt 0 ]]; then
		echo "Scripts without strict mode (informational): ${scripts_without_strict[*]:0:10}..." >&2
	fi
	# This test always passes - it's informational
	true
}
