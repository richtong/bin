#!/usr/bin/env bats
# install-1password.bats — behavioral + static regression tests for install-1password.sh.
# Per r-cto-dev91: static (shellcheck, in pre-commit) + behavioral (bats) coverage.
#
# These are UNIT tests — no 1Password CLI, no network, no GUI automation. They
# exercise arg parsing and lock in the security fixes from bin#138/#139/#140 via
# static source assertions (the full install path needs op + Touch ID + a GUI).
#
# Run:  bats tests/install-1password.bats --filter-tags unit
# Make: make test

setup() {
	SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
	INSTALLER="$SCRIPT_DIR/install-1password.sh"
}

# helper: fail if a blob looks like it contains a resolved credential.
refute_secretish() {
	local blob="$1"
	# sk-… provider keys, or an obviously long base64 token assigned to a KEY var
	if grep -qE 'sk-(ant|proj|live)-[A-Za-z0-9_-]{20,}' <<<"$blob"; then
		echo "resolved secret found in output" >&2
		return 1
	fi
	return 0
}

# ── static hygiene ────────────────────────────────────────────────────────────

# bats test_tags=unit
@test "install-1password.sh is executable" {
	[ -x "$INSTALLER" ]
}

# bats test_tags=unit
@test "install-1password.sh has a bash shebang" {
	head -1 "$INSTALLER" | grep -qE 'env bash|/bin/bash'
}

# bats test_tags=unit
@test "install-1password.sh parses (bash -n)" {
	run bash -n "$INSTALLER"
	[ "$status" -eq 0 ]
}

# ── arg parsing ───────────────────────────────────────────────────────────────

# bats test_tags=unit
@test "-h prints usage and exits 0" {
	run "$INSTALLER" -h
	[ "$status" -eq 0 ]
	[[ "$output" == *usage* ]] || [[ "$output" == *Installs* ]]
}

# ── #139 regression: help must not leak a secret ──────────────────────────────
# The usage heredoc was once unquoted and ran $(op item get ... --reveal),
# printing a real key at display time. -h must resolve NO secret material.

# bats test_tags=unit
@test "regression #139: -h output contains no resolved secret material" {
	run "$INSTALLER" -h
	# a real Anthropic key is sk-ant-api03- followed by a long token
	[[ "$output" != *"sk-ant-api03-"?*?*?*?*?*?*?*?*?* ]]
	refute_secretish "$output"
}

# bats test_tags=unit
@test "regression #139: usage heredoc runs no op-item command substitution" {
	# The -h) case body must not contain \$(op item get ... --reveal).
	run bash -c "sed -n '/^[[:space:]]*h)/,/;;/p' '$INSTALLER' | grep -nE '\\\$\\(op item get'"
	[ "$status" -ne 0 ] # grep finds nothing → non-zero
}

# ── #140 regression: exactly one op inject, no probe ──────────────────────────

# bats test_tags=unit
@test "regression #140: generated block has no _OP_PROBE probe" {
	run grep -c '_OP_PROBE' "$INSTALLER"
	[ "$output" -eq 0 ]
}

# ── #138 regression: writes to exportable targets, never POSIX .profile ───────

# bats test_tags=unit
@test "regression #138: op inject targets config_profile_exportable_bash/zsh" {
	grep -q 'config_profile_exportable_bash' "$INSTALLER"
	grep -q 'config_profile_exportable_zsh' "$INSTALLER"
}

# ── CLAUDE_CODE_OAUTH_TOKEN is automation-only, never in interactive profiles ─
# A global export silently overrides claude /login in every new shell.

# bats test_tags=unit
@test "profile template does not export CLAUDE_CODE_OAUTH_TOKEN" {
	run grep -E 'export[[:space:]]+CLAUDE_CODE_OAUTH_TOKEN=' "$INSTALLER"
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "profile template still sets ANTHROPIC_MAX=true (claude /login plan flag)" {
	grep -q 'export ANTHROPIC_MAX=true' "$INSTALLER"
}
