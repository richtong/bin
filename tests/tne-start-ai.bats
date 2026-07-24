#!/usr/bin/env bats
# tne-start-ai.bats — unit + system tests for tne-start-ai.sh
#
# tne-start-ai.sh is installed to ~/.local/bin/tne-start-ai by p-cio-llm0-install.
# It is launched by the LaunchAgent via:
#   op run --env-file ~/.config/tne/op-secrets.env -- tne-start-ai
#
# NOTE: tne-start-ai is installed by the p-cio-llm0-install skill (tne-plugins
# repo) — it does not ship inside this repo checkout, so a bare `git clone` of
# bin/ (including CI) will not have it at $TNE_START_AI. All tests below skip
# cleanly via setup() when the script is absent, rather than failing on a
# missing-file error (r-cto-dev162-catch-report-not-crash).
#
# Test tiers:
#   unit:   static checks, env-var validation, exit-code contract — no live services
#   system: requires live AI stack (postgres/mlflow/litellm/cliproxyapi)
#
# Run unit only (CI-safe):  bats tests/tne-start-ai.bats --filter-tags unit
# Run all (local):          bats tests/tne-start-ai.bats

bats_require_minimum_version 1.5.0

TNE_START_AI="${TNE_START_AI:-$HOME/.local/bin/tne-start-ai}"

setup() {
	[ -x "$TNE_START_AI" ] || skip "tne-start-ai not installed at $TNE_START_AI (installed by the p-cio-llm0-install skill; not shipped in this repo checkout)"
}

# ── Static / structural tests ─────────────────────────────────────────────────

# bats test_tags=unit
@test "tne-start-ai is installed and executable" {
	[ -x "$TNE_START_AI" ]
}

# bats test_tags=unit
@test "tne-start-ai has bash shebang" {
	head -1 "$TNE_START_AI" | grep -q "env bash\|/bin/bash"
}

# bats test_tags=unit
@test "tne-start-ai does not reference ~/ws/git/src paths" {
	run ! grep -q 'ws/git/src' "$TNE_START_AI"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "tne-start-ai uses op run pattern comment (not op inject)" {
	run grep -q 'op run' "$TNE_START_AI"
	[ "$status" -eq 0 ]
	run ! grep -qw 'op inject' "$TNE_START_AI"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "tne-start-ai passes shellcheck" {
	command -v shellcheck >/dev/null 2>&1 || skip "shellcheck not installed"
	shellcheck -S warning "$TNE_START_AI"
}

# ── Env-var validation contract ───────────────────────────────────────────────
# tne-start-ai must exit 1 with a clear error when any required secret is absent.
# Secrets are pre-resolved by op run — the script validates presence, not format.

# bats test_tags=unit
@test "tne-start-ai exits 1 when LITELLM_MASTER_KEY is unset" {
	run env -i HOME="$HOME" PATH="$PATH" \
		MOONSHOT_API_KEY=x MINIMAX_API_KEY=x MINIMAX_PLAN_KEY=x \
		Z_AI_PLAN_KEY=x ALIBABA_PLAN_KEY=x DEEPSEEK_API_KEY=x \
		OPENROUTER_API_KEY=x GEMINI_API_KEY=x SAMBANOVA_API_KEY=x \
		CLIPROXYAPI_KEY=x \
		"$TNE_START_AI"
	[ "$status" -eq 1 ]
	[[ "$output" == *"LITELLM_MASTER_KEY"* ]]
}

# bats test_tags=unit
@test "tne-start-ai exits 1 when CLIPROXYAPI_KEY is unset" {
	run env -i HOME="$HOME" PATH="$PATH" \
		LITELLM_MASTER_KEY=x MOONSHOT_API_KEY=x MINIMAX_API_KEY=x \
		MINIMAX_PLAN_KEY=x Z_AI_PLAN_KEY=x ALIBABA_PLAN_KEY=x \
		DEEPSEEK_API_KEY=x OPENROUTER_API_KEY=x GEMINI_API_KEY=x \
		SAMBANOVA_API_KEY=x \
		"$TNE_START_AI"
	[ "$status" -eq 1 ]
	[[ "$output" == *"CLIPROXYAPI_KEY"* ]]
}

# bats test_tags=unit
@test "tne-start-ai error message references op run pattern" {
	run env -i HOME="$HOME" PATH="$PATH" \
		"$TNE_START_AI"
	[ "$status" -eq 1 ]
	[[ "$output" == *"op run"* ]]
}

# bats test_tags=unit
@test "tne-start-ai error message does not reference op inject" {
	run env -i HOME="$HOME" PATH="$PATH" \
		"$TNE_START_AI"
	[[ "$output" != *"op inject"* ]]
}

# ── Idempotency / skip-if-running contract ────────────────────────────────────

# bats test_tags=unit
@test "tne-start-ai skips already-running litellm port (nc check)" {
	# Stub nc to always return port-up so the script short-circuits.
	# We use a PATH override with a wrapper script.
	TMP_BIN=$(mktemp -d)
	printf '#!/usr/bin/env bash\nexit 0\n' >"$TMP_BIN/nc"
	chmod +x "$TMP_BIN/nc"

	run env -i HOME="$HOME" PATH="$TMP_BIN:$PATH" \
		LITELLM_MASTER_KEY=x MOONSHOT_API_KEY=x MINIMAX_API_KEY=x \
		MINIMAX_PLAN_KEY=x Z_AI_PLAN_KEY=x ALIBABA_PLAN_KEY=x \
		DEEPSEEK_API_KEY=x OPENROUTER_API_KEY=x GEMINI_API_KEY=x \
		SAMBANOVA_API_KEY=x CLIPROXYAPI_KEY=x \
		"$TNE_START_AI" --dry-run

	rm -rf "$TMP_BIN"
	# If the script exits because all ports appear up, that is a valid skip path.
	# We only assert it does NOT exit with the secret-missing error (status 1 + message).
	[[ "$output" != *"unset"* ]]
}

# ── System tests (require live stack) ────────────────────────────────────────

# bats test_tags=system
@test "litellm port 4000 is reachable after stack start" {
	LITELLM_PORT="${LITELLM_PORT:-4000}"
	run nc -z localhost "$LITELLM_PORT"
	[ "$status" -eq 0 ]
}

# bats test_tags=system
@test "cliproxyapi port 8317 is reachable after stack start" {
	CLIPROXYAPI_PORT="${CLIPROXYAPI_PORT:-8317}"
	run nc -z localhost "$CLIPROXYAPI_PORT"
	[ "$status" -eq 0 ]
}

# bats test_tags=system
@test "mlflow port 5001 is reachable after stack start" {
	MLFLOW_PORT="${MLFLOW_PORT:-5001}"
	run nc -z localhost "$MLFLOW_PORT"
	[ "$status" -eq 0 ]
}
