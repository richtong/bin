#!/usr/bin/env bats
##
## Structure validation tests for bash scripts
## Verifies scripts follow project conventions
##

load 'test_helper'

@test "project has include.sh library" {
	assert_file_exists "$PROJECT_DIR/include.sh"
}

@test "include.sh is not executable (should be sourced)" {
	[[ ! -x "$PROJECT_DIR/include.sh" ]]
}

@test "project has at least 100 shell scripts" {
	local count
	count=$(find "$PROJECT_DIR" -maxdepth 1 -name "*.sh" -type f | wc -l)
	[[ $count -ge 100 ]]
}

@test "install scripts exist" {
	local install_count
	install_count=$(find "$PROJECT_DIR" -maxdepth 1 -name "install-*.sh" -type f | wc -l)
	[[ $install_count -gt 0 ]]
}

@test "git helper scripts exist" {
	local git_count
	git_count=$(find "$PROJECT_DIR" -maxdepth 1 -name "git-*.sh" -type f | wc -l)
	[[ $git_count -gt 0 ]]
}

@test "scripts are executable" {
	local non_exec=()
	while IFS= read -r script; do
		if [[ -f "$script" && ! -x "$script" ]]; then
			# Skip include.sh which should not be executable
			[[ "$(basename "$script")" == "include.sh" ]] && continue
			non_exec+=("$(basename "$script")")
		fi
	done < <(find "$PROJECT_DIR" -maxdepth 1 -name "*.sh" -type f | head -20)

	if [[ ${#non_exec[@]} -gt 0 ]]; then
		echo "Non-executable scripts: ${non_exec[*]}" >&2
		return 1
	fi
}

@test "README.md exists" {
	assert_file_exists "$PROJECT_DIR/README.md"
}

@test "docs directory exists" {
	assert_dir_exists "$PROJECT_DIR/docs"
}

@test ".pre-commit-config.yaml exists" {
	assert_file_exists "$PROJECT_DIR/.pre-commit-config.yaml"
}

@test "Makefile exists" {
	assert_file_exists "$PROJECT_DIR/Makefile"
}
