#!/usr/bin/env bats
# litellm-config.bats — regression tests for start-litellm.sh / install-litellm.sh
# key-injection config, split out of the retired ai-stack.bats (which tested
# check-ai.sh/start-ai.sh, both absorbed into compass.sh --status/--stop).
#
# Run: bats tests/litellm-config.bats

SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"

# bats test_tags=unit
@test "start-litellm.sh injects ALIBABA_PLAN_KEY for Qwen Max" {
	START="$SCRIPT_DIR/start-litellm.sh"
	[ -f "$START" ]
	# ALIBABA_PLAN_KEY is the active Alibaba/Qwen key (not Kimi — Kimi uses MOONSHOT_API_KEY)
	run grep "ALIBABA_PLAN_KEY" "$START"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "start-litellm.sh injects MOONSHOT_API_KEY" {
	START="$SCRIPT_DIR/start-litellm.sh"
	[ -f "$START" ]
	# MOONSHOT_API_KEY is the active Kimi key since 2026-06-22
	run grep "MOONSHOT_API_KEY" "$START"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "start-litellm.sh does not reference op://<vault>/Moonshot" {
	START="$SCRIPT_DIR/start-litellm.sh"
	[ -f "$START" ]
	run grep "Moonshot API Key Dev" "$START"
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "install-litellm.sh does not write to zshrc" {
	run grep -c "ANTHROPIC_BASE_URL" "$SCRIPT_DIR/install-litellm.sh"
	# Must be absent entirely (was removed in fix)
	[ "$status" -ne 0 ]
}

# ── CLAUDE_CODE_OAUTH_TOKEN: automation-only, resolved by start-litellm.sh ────
# Interactive profiles no longer export it (it overrides claude /login), so
# start-litellm.sh must obtain it itself. Behavioral tests run only the
# resolution block against a stub `op`; no real 1Password, no real token.

# helper: run the token-resolution block from start-litellm.sh with a stub op.
# $1 = stub op body ; remaining args = env assignments for the block.
run_token_block() {
	local stub_body="$1"
	shift
	STUB_DIR="$(mktemp -d)"
	printf '#!/usr/bin/env bash\n%s\n' "$stub_body" >"$STUB_DIR/op"
	chmod +x "$STUB_DIR/op"
	{
		echo 'set -euo pipefail'
		sed -n '/^_CLAUDE_TOKEN_REF=/,/^unset _CLAUDE_TOKEN_REF/p' "$SCRIPT_DIR/start-litellm.sh"
		# report only the length: never echo the token itself
		# shellcheck disable=SC2016  # literal: must not expand
		echo 'echo "resolved_len=${#CLAUDE_CODE_OAUTH_TOKEN}"'
	} >"$STUB_DIR/block.sh"
	run env -u CLAUDE_CODE_OAUTH_TOKEN "$@" PATH="$STUB_DIR:$PATH" bash "$STUB_DIR/block.sh"
}

# bats test_tags=unit
@test "start-litellm.sh resolves CLAUDE_CODE_OAUTH_TOKEN via op read when unset" {
	# shellcheck disable=SC2016  # literal: must not expand
	run_token_block '[[ "$1" == read && "$2" == "op://<vault>/Claude Max Token - ops/credential" ]] && echo fake-token-123'
	[ "$status" -eq 0 ]
	[[ "$output" == *"resolved_len=14"* ]]
}

# bats test_tags=unit
@test "start-litellm.sh resolves a legacy op:// literal in CLAUDE_CODE_OAUTH_TOKEN" {
	# shellcheck disable=SC2016  # literal: must not expand
	run_token_block '[[ "$1" == read && "$2" == "op://<vault>/Other Item/credential" ]] && echo fake-token-123' \
		'CLAUDE_CODE_OAUTH_TOKEN=op://<vault>/Other Item/credential'
	[ "$status" -eq 0 ]
	[[ "$output" == *"resolved_len=14"* ]]
}

# bats test_tags=unit
@test "start-litellm.sh keeps an already-resolved CLAUDE_CODE_OAUTH_TOKEN without calling op" {
	run_token_block 'echo "op must not be called" >&2; exit 99' 'CLAUDE_CODE_OAUTH_TOKEN=already-set'
	[ "$status" -eq 0 ]
	[[ "$output" == *"resolved_len=11"* ]]
}

# bats test_tags=unit
@test "start-litellm.sh honours CLAUDE_TOKEN_OP_REF for the item to read" {
	# shellcheck disable=SC2016  # literal: must not expand
	run_token_block '[[ "$1" == read && "$2" == "op://<vault>/Claude Max Token - rizzi/credential" ]] && echo fake-token-123' \
		'CLAUDE_TOKEN_OP_REF=op://<vault>/Claude Max Token - rizzi/credential'
	[ "$status" -eq 0 ]
	[[ "$output" == *"resolved_len=14"* ]]
}

# bats test_tags=unit
@test "start-litellm.sh error names the reference it actually tried" {
	run_token_block 'exit 1' 'CLAUDE_CODE_OAUTH_TOKEN=op://<vault>/Other Item/credential'
	[ "$status" -ne 0 ]
	[[ "$output" == *"op://<vault>/Other Item/credential"* ]]
	[[ "$output" != *"Claude Max Token - ops"* ]]
}

# bats test_tags=unit
@test "start-litellm.sh fails clearly when op read fails (1Password locked)" {
	run_token_block 'exit 1'
	[ "$status" -ne 0 ]
	[[ "$output" == *"could not read CLAUDE_CODE_OAUTH_TOKEN"* ]]
}

# bats test_tags=unit
@test "1Password Claude token names avoid em dash (unsupported in op:// references)" {
	run grep -nF "Claude Max Token —" \
		"$SCRIPT_DIR/start-litellm.sh" "$SCRIPT_DIR/install-1password.sh" "$SCRIPT_DIR/install-ai-auth.sh"
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "no op:// reference contains an @ (unsupported in op:// references)" {
	run grep -nE 'op://[^"]*@' "$SCRIPT_DIR/start-litellm.sh" "$SCRIPT_DIR/install-1password.sh"
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "install-ai-auth.sh names the 1Password item by email local part" {
	# shellcheck disable=SC2016  # literal: must not expand
	grep -qF '_ITEM="Claude Max Token - ${_ACCT%%@*}"' "$SCRIPT_DIR/install-ai-auth.sh"
}

# bats test_tags=unit
@test "install-ai-auth.sh default accounts use user@example.com (item 'Claude Max Token - ops'), not op@" {
	local line
	line="$(grep '^DEFAULT_ACCOUNTS=' "$SCRIPT_DIR/install-ai-auth.sh")"
	[[ "$line" == *'"user@example.com,'* ]]
	[[ "$line" != *'"user@example.com'* ]]
	# the item name the script derives for it must match the existing vault item
	local acct="user@example.com"
	[ "Claude Max Token - ${acct%%@*}" = "Claude Max Token - ops" ]
}
