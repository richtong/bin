#!/usr/bin/env bats
# include.bats — include.sh must be safe to source under set -euo pipefail.
# Per r-cto-dev91: behavioral coverage. Regression: a missing WS_DIR made the
# source_lib find fail and abort every strict-mode caller.

bats_require_minimum_version 1.5.0

SRC_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"

setup() {
	T="$(mktemp -d)"
	cp "$SRC_DIR/include.sh" "$T/include.sh"
	cat >"$T/caller.sh" <<'CALLER'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/include.sh"
echo REACHED
CALLER
}

teardown() { rm -rf "$T"; }

# bats test_tags=unit
@test "include.sh: missing WS_DIR does not abort a set -e caller" {
	run env -i PATH=/usr/bin:/bin HOME="$HOME" WS_DIR=/nonexistent bash "$T/caller.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *REACHED* ]]
	[[ "$output" != *"No such file"* ]]
}

# bats test_tags=unit
@test "include.sh: real WS_DIR still loads lib-debug.sh (log_verbose defined)" {
	[ -d "$HOME/ws" ] || skip "no ~/ws workspace on this machine"
	echo 'declare -F log_verbose >/dev/null && echo HAS_LOG_VERBOSE' >>"$T/caller.sh"
	run env -i PATH=/usr/bin:/bin HOME="$HOME" WS_DIR="$HOME/ws" bash "$T/caller.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *HAS_LOG_VERBOSE* ]]
}

# bats test_tags=unit
@test "include.sh: passes shellcheck" {
	command -v shellcheck >/dev/null || skip "shellcheck not installed"
	run shellcheck -x -S style "$SRC_DIR/include.sh"
	[ "$status" -eq 0 ]
}
