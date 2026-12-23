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
		# shellcheck disable=SC2016  # literal pattern: must not expand
		sed -n '/^if \[\[ -z "${CLAUDE_CODE_OAUTH_TOKEN/,/^fi$/p' "$SCRIPT_DIR/start-litellm.sh"
		# report only the length: never echo the token itself
		# shellcheck disable=SC2016  # literal: must not expand
		echo 'echo "resolved_len=${#CLAUDE_CODE_OAUTH_TOKEN}"'
	} >"$STUB_DIR/block.sh"
	run env -u CLAUDE_CODE_OAUTH_TOKEN OP_VAULT_DEVOPS=vault-x CLAUDE_TOKEN_ACCOUNT=acct "$@" PATH="$STUB_DIR:$PATH" bash "$STUB_DIR/block.sh"
}

# bats test_tags=unit
@test "start-litellm.sh resolves CLAUDE_CODE_OAUTH_TOKEN via op read when unset" {
	# shellcheck disable=SC2016  # literal: must not expand
	run_token_block '[[ "$1" == read && "$2" == "op://vault-x/Claude Max Token - acct/credential" ]] && echo fake-token-123'
	[ "$status" -eq 0 ]
	[[ "$output" == *"resolved_len=14"* ]]
}

# bats test_tags=unit
@test "start-litellm.sh resolves a legacy op:// literal in CLAUDE_CODE_OAUTH_TOKEN" {
	# shellcheck disable=SC2016  # literal: must not expand
	run_token_block '[[ "$1" == read && "$2" == "op://vault-x/Other Item/credential" ]] && echo fake-token-123' \
		'CLAUDE_CODE_OAUTH_TOKEN=op://vault-x/Other Item/credential'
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
@test "start-litellm.sh needs no vault variables when the token is already resolved" {
	STUB_DIR="$(mktemp -d)"
	{
		echo 'set -euo pipefail'
		# shellcheck disable=SC2016  # literal pattern: must not expand
		sed -n '/^if \[\[ -z "${CLAUDE_CODE_OAUTH_TOKEN/,/^fi$/p' "$SCRIPT_DIR/start-litellm.sh"
		echo 'echo ok'
	} >"$STUB_DIR/block.sh"
	run env -u OP_VAULT_DEVOPS -u CLAUDE_TOKEN_ACCOUNT CLAUDE_CODE_OAUTH_TOKEN=already-set bash "$STUB_DIR/block.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *"ok"* ]]
}

# bats test_tags=unit
@test "start-litellm.sh honours CLAUDE_TOKEN_OP_REF for the item to read" {
	# shellcheck disable=SC2016  # literal: must not expand
	run_token_block '[[ "$1" == read && "$2" == "op://vault-x/Claude Max Token - alt/credential" ]] && echo fake-token-123' \
		'CLAUDE_TOKEN_OP_REF=op://vault-x/Claude Max Token - alt/credential'
	[ "$status" -eq 0 ]
	[[ "$output" == *"resolved_len=14"* ]]
}

# bats test_tags=unit
@test "start-litellm.sh error names the reference it actually tried" {
	run_token_block 'exit 1' 'CLAUDE_CODE_OAUTH_TOKEN=op://vault-x/Other Item/credential'
	[ "$status" -ne 0 ]
	[[ "$output" == *"op://vault-x/Other Item/credential"* ]]
	[[ "$output" != *"Claude Max Token - acct"* ]]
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
@test "install-ai-auth.sh takes default accounts from CLAUDE_TOKEN_ACCOUNTS, none hardcoded" {
	local line
	line="$(grep '^DEFAULT_ACCOUNTS=' "$SCRIPT_DIR/install-ai-auth.sh")"
	[[ "$line" == *'CLAUDE_TOKEN_ACCOUNTS'* ]]
	[[ "$line" != *'@'* ]]
	# the item name the script derives must match the vault item naming
	local acct="a@example.com"
	[ "Claude Max Token - ${acct%%@*}" = "Claude Max Token - a" ]
}

# ── client-header forwarding scope (install-litellm.sh) ─────────────────────
# LiteLLM reads the global flag from general_settings (the old
# litellm_settings.forward_client_headers_to_llm_api key was never read), and a global
# "true" would forward the caller's Authorization header to every provider. The fix
# scopes forwarding to the Claude model group via litellm_settings.model_group_settings.

_load_forward_block() {
	LIB_CONFIG="${LIB_CONFIG:-$SCRIPT_DIR/../lib/lib-config.sh}"
	[ -f "$LIB_CONFIG" ] || skip "lib-config.sh not reachable (lib repo not checked out)"
	command -v yq >/dev/null || skip "yq not installed"
	TMP="$(mktemp -d)"
	LITELLM_CFG="$TMP/litellm_config.yaml"
	export LITELLM_CFG
	log_verbose() { :; }
	# shellcheck disable=SC1090
	source "$LIB_CONFIG"
	# Extract: the stale-key removal line + the provider table/loop through the scoped-list write.
	{
		grep -m1 "del(.litellm_settings.forward_client_headers_to_llm_api)" "$SCRIPT_DIR/install-litellm.sh"
		sed -n '/^declare -A _LITELLM_PROVIDERS=(/,/^log_verbose "litellm_config.yaml: forward_client_headers_to_llm_api scoped/p' "$SCRIPT_DIR/install-litellm.sh"
	} >"$TMP/block.sh"
}

# bats test_tags=unit
@test "install-litellm.sh never enables header forwarding globally or via the unread litellm_settings key" {
	run grep -n -E "litellm_settings\.forward_client_headers_to_llm_api'[[:space:]]+'true'|general_settings\.forward_client_headers_to_llm_api" "$SCRIPT_DIR/install-litellm.sh"
	[ "$status" -eq 1 ]
}

# bats test_tags=unit
@test "forward_client_headers_to_llm_api is scoped to the Claude models only" {
	_load_forward_block
	# shellcheck disable=SC2034 # consumed by the sourced block
	PROVIDERS="claude,claude-opus,claude-haiku,deepseek,kimi"
	_QWEN="" _QWEN_FLASH="" _QWEN_MAX="" _KIMI=kimi-k2.6 _GLM="" _GLM_FLASH="" _MINIMAX="" _GEMINI=""
	# shellcheck disable=SC1090
	source "$TMP/block.sh"
	run yq -o=json -I=0 '.litellm_settings.model_group_settings.forward_client_headers_to_llm_api' "$LITELLM_CFG"
	[ "$status" -eq 0 ]
	[ "$output" = '["claude-sonnet-5","claude-opus-4-8","claude-haiku-4-5"]' ]
	# deepseek/kimi entries exist but are not in the forward list
	run yq '.model_list[].model_name' "$LITELLM_CFG"
	[[ "$output" == *deepseek-v3* ]]
	run yq -o=json -I=0 '.litellm_settings.model_group_settings.forward_client_headers_to_llm_api' "$LITELLM_CFG"
	[[ "$output" != *deepseek* && "$output" != *kimi* ]]
}

# bats test_tags=unit
@test "stale global key is removed from an existing config and the list is rewritten, not appended" {
	_load_forward_block
	cat >"$LITELLM_CFG" <<-'YAML'
		litellm_settings:
		  forward_client_headers_to_llm_api: true
		  drop_params: true
		  model_group_settings:
		    forward_client_headers_to_llm_api:
		      - claude-retired-model
	YAML
	# shellcheck disable=SC2034 # consumed by the sourced block
	PROVIDERS="claude"
	_QWEN="" _QWEN_FLASH="" _QWEN_MAX="" _KIMI="" _GLM="" _GLM_FLASH="" _MINIMAX="" _GEMINI=""
	# shellcheck disable=SC1090
	source "$TMP/block.sh"
	run yq '.litellm_settings | has("forward_client_headers_to_llm_api")' "$LITELLM_CFG"
	[ "$output" = "false" ]
	run yq '.litellm_settings.drop_params' "$LITELLM_CFG"
	[ "$output" = "true" ]
	run yq -o=json -I=0 '.litellm_settings.model_group_settings.forward_client_headers_to_llm_api' "$LITELLM_CFG"
	[ "$output" = '["claude-sonnet-5"]' ]
}
