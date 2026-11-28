#!/usr/bin/env bats
# install-pre-commit.bats — behavioral coverage for install-pre-commit.sh using
# throwaway git repos under a bats temp dir (never the real ~/ws/git/src tree).
# The script sources lib-debug.sh from the sibling `lib` repo via include.sh, so
# skip when that isn't reachable (standalone CI checkout), like the other
# git-submodule-*.bats files.

BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
SCRIPT="$BIN_DIR/install-pre-commit.sh"

setup() {
	command -v pre-commit >/dev/null || skip "pre-commit not installed"
	FIX="$(mktemp -d)"
	mkrepo() { # name
		git init -q "$FIX/$1"
		printf 'repos: []\n' >"$FIX/$1/.pre-commit-config.yaml"
	}
	mkrepo plain
	# Probe: is lib reachable? A plain run on an empty search dir must not die with 127.
	run "$SCRIPT" -n "$FIX"
	if [[ "$status" -eq 127 ]] || [[ "$output" == *"command not found"* ]]; then
		skip "lib repo not reachable (standalone checkout)"
	fi
}

teardown() {
	# if-form: a skip in setup() leaves FIX unset, and `[[ ]] && rm` would then
	# return 1 and fail the skipped test.
	if [[ -n "${FIX:-}" ]]; then rm -rf "$FIX"; fi
}

# bats test_tags=unit
@test "installs pre-commit, commit-msg and pre-push hooks" {
	run "$SCRIPT" "$FIX"
	[ "$status" -eq 0 ]
	[ -x "$FIX/plain/.git/hooks/pre-commit" ]
	[ -x "$FIX/plain/.git/hooks/commit-msg" ]
	[ -x "$FIX/plain/.git/hooks/pre-push" ]
	[[ "$output" == *"1 succeeded, 0 failed"* ]]
}

# bats test_tags=unit
@test "a repo with core.hooksPath set is skipped with a warning, not counted as a failure" {
	mkrepo custom
	git -C "$FIX/custom" config core.hooksPath .githooks
	run "$SCRIPT" "$FIX"
	[ "$status" -eq 0 ]
	[[ "$output" == *"core.hooksPath is set"* ]]
	[[ "$output" == *"1 succeeded, 0 failed, 1 skipped"* ]]
	[ ! -e "$FIX/custom/.git/hooks/pre-push" ]
	[ -x "$FIX/plain/.git/hooks/pre-push" ]
}

# bats test_tags=unit
@test "dry run installs nothing" {
	run "$SCRIPT" -n "$FIX"
	[ "$status" -eq 0 ]
	[ ! -e "$FIX/plain/.git/hooks/pre-push" ]
}
