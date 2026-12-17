#!/usr/bin/env bats
# agents-md.bats — AGENTS.md stays a short install/use/change guide.
# Per r-cto-dev104: no per-script tables; the README owns the script list.

bats_require_minimum_version 1.5.0

SRC_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
F="$SRC_DIR/AGENTS.md"

@test "AGENTS.md is at most 80 lines" {
	[ "$(wc -l <"$F")" -le 80 ]
}

@test "AGENTS.md has no table rows" {
	run ! grep -E '^\s*\|' "$F"
}

@test "AGENTS.md does not enumerate install-*.sh scripts" {
	# install-ai.sh is the one allowed entry point
	[ "$(grep -oE 'install-[a-z0-9-]+\.sh' "$F" | sort -u | grep -vc '^install-ai\.sh$')" -eq 0 ]
}

@test "AGENTS.md has install, use and change sections" {
	grep -q '^## Install' "$F"
	grep -q '^## Use' "$F"
	grep -q '^## Change' "$F"
}
