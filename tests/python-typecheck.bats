#!/usr/bin/env bats
# python-typecheck.bats — tracked Python files must pass ty and vulture,
# matching the ty and vulture hooks in .pre-commit-config.yaml.
#
# Run:  bats tests/python-typecheck.bats --filter-tags unit

BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"

setup() {
	command -v uvx >/dev/null 2>&1 || skip "uvx not installed"
	cd "$BIN_DIR" || exit 1
	mapfile -t PY_FILES < <(git ls-files '*.py')
}

# bats test_tags=unit
@test "ty check passes on tracked Python files" {
	run uvx ty check "${PY_FILES[@]}"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "vulture finds no dead code in tracked Python files" {
	run uvx vulture "${PY_FILES[@]}"
	[ "$status" -eq 0 ]
}
