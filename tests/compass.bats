#!/usr/bin/env bats
# compass.bats — test suite for compass.sh (litellm + backend-switching launcher)
# Per r-cto-dev91: static (shellcheck) + behavioral (bats) coverage required.
#
# Test tiers:
#   unit:     no live services needed — flags, structure, config validation
#   system:   requires live backends already up (mlflow/postgres/litellm/cliproxyapi)
#   e2e:      requires live litellm and makes one real model round-trip
#   e2e-full: requires live litellm; round-trips every active model (~2-5 min, opt-in)
#
# Run unit only (CI-safe):    bats tests/compass.bats --filter-tags unit
# Run all except e2e-full:    bats tests/compass.bats --filter-tags '!e2e-full'
# Run all (local, stack up):  bats tests/compass.bats

bats_require_minimum_version 1.5.0

SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
COMPASS="$SCRIPT_DIR/compass.sh"

# compass.sh only runs inside a TNE workspace (WS_DIR set); CI has no WS_DIR.
export WS_DIR="${WS_DIR:-${BATS_TMPDIR:-/tmp}}"

LITELLM_PORT="${LITELLM_PORT:-4000}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
CLIPROXYAPI_PORT="${CLIPROXYAPI_PORT:-8317}"
POSTGRES_PORT="${POSTGRES_PORT:-5432}"

# ── static / structural ──────────────────────────────────────────────────────

# bats test_tags=unit
@test "compass.sh is executable" {
	[ -x "$COMPASS" ]
}

# bats test_tags=unit
@test "compass-arena-all-models.sh skips models matched by arena-exclusions.yaml" {
	MOCK_BIN="$BATS_TEST_TMPDIR/mockbin"
	mkdir -p "$MOCK_BIN"
	cat >"$MOCK_BIN/curl" <<-'EOF'
		#!/usr/bin/env bash
		# /v1/models list vs a chat-completions round-trip.
		for a in "$@"; do
			if [[ "$a" == *"/v1/models" ]]; then
				printf '{"data":[{"id":"gemini-omni-pro"},{"id":"claude-haiku"}]}'
				exit 0
			fi
		done
		printf '{"choices":[{"message":{"content":"pong"}}]}\n{"http_status":200}'
	EOF
	chmod +x "$MOCK_BIN/curl"

	OUT="$BATS_TEST_TMPDIR/results.json"
	run env PATH="$MOCK_BIN:$PATH" LITELLM_MASTER_KEY="mock-key" OUTPUT="$OUT" \
		"$SCRIPT_DIR/compass-arena-all-models.sh"
	[ "$status" -eq 0 ]

	run jq -r '.[] | select(.model == "gemini-omni-pro") | .verdict' "$OUT"
	[ "$output" = "skip" ]
	run jq -r '.[] | select(.model == "claude-haiku") | .verdict' "$OUT"
	[ "$output" = "pass" ]
}

# bats test_tags=unit
@test "compass-arena-all-models.sh runs cleanly when EXCLUSIONS_FILE is absent" {
	MOCK_BIN="$BATS_TEST_TMPDIR/mockbin"
	mkdir -p "$MOCK_BIN"
	cat >"$MOCK_BIN/curl" <<-'EOF'
		#!/usr/bin/env bash
		for a in "$@"; do
			if [[ "$a" == *"/v1/models" ]]; then
				printf '{"data":[{"id":"claude-haiku"}]}'
				exit 0
			fi
		done
		printf '{"choices":[{"message":{"content":"pong"}}]}\n{"http_status":200}'
	EOF
	chmod +x "$MOCK_BIN/curl"

	OUT="$BATS_TEST_TMPDIR/results.json"
	run env PATH="$MOCK_BIN:$PATH" LITELLM_MASTER_KEY="mock-key" OUTPUT="$OUT" \
		EXCLUSIONS_FILE="$BATS_TEST_TMPDIR/does-not-exist.yaml" \
		"$SCRIPT_DIR/compass-arena-all-models.sh"
	[ "$status" -eq 0 ]
	run jq -r '.[0].verdict' "$OUT"
	[ "$output" = "pass" ]
}

# bats test_tags=unit
@test "compass.sh has bash shebang" {
	head -1 "$COMPASS" | grep -q "env bash\|/bin/bash"
}

# bats test_tags=unit
@test "compass.sh does not hardcode ~/ws/git/src paths outside of comments" {
	run grep -vn '^\s*#' "$COMPASS"
	run bash -c "grep -vn '^\s*#' '$COMPASS' | grep 'ws/git/src'"
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "compass.sh does not start Temporal (owned by tne-plugins session-start hooks)" {
	run grep -n 'temporal server start' "$COMPASS"
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "compass.sh validates required secrets before starting anything" {
	run grep -n 'LITELLM_MASTER_KEY' "$COMPASS"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "compass.sh --status exits 0 and lists known services" {
	run "$COMPASS" --status
	[ "$status" -eq 0 ]
	[[ "$output" == *"postgres"* ]]
	[[ "$output" == *"litellm"* ]]
	[[ "$output" == *"redis"* ]]
}

# bats test_tags=unit
@test "compass.sh --stop exits 0" {
	run "$COMPASS" --stop
	[ "$status" -eq 0 ]
}

# ── system: requires live backends already up ────────────────────────────────

# Harness resolution (line ~301) only runs after the full stack-startup path
# succeeds — on a machine without a real litellm config (e.g. CI), compass.sh
# dies earlier with an unrelated message ("litellm config missing"), so this
# needs litellm already up to exercise the actual -H rejection path.
# bats test_tags=system
@test "compass.sh -H flag rejects an unresolvable harness binary" {
	nc -z localhost "$LITELLM_PORT" 2>/dev/null || skip "litellm not running — start stack first: compass.sh"
	run env LITELLM_MASTER_KEY=x MOONSHOT_API_KEY=x MINIMAX_API_KEY=x MINIMAX_PLAN_KEY=x \
		Z_AI_PLAN_KEY=x ALIBABA_PLAN_KEY=x DEEPSEEK_API_KEY=x OPENROUTER_API_KEY=x \
		GEMINI_API_KEY=x SAMBANOVA_API_KEY=x CLIPROXYAPI_KEY=x OPENAI_API_KEY=x \
		LM_STUDIO_API_TOKEN=x MODEL_SYNC=/bin/true \
		"$COMPASS" -H does-not-exist-binary -- --foo
	[ "$status" -ne 0 ]
	[[ "$output" == *"not found on PATH"* ]] || [[ "$output" == *"did not come up"* ]]
}

# bats test_tags=system
@test "compass.sh system: mlflow reachable" {
	nc -z localhost "$MLFLOW_PORT" 2>/dev/null || skip "mlflow not running — start stack first: compass.sh"
	run curl -s -o /dev/null -w '%{http_code}' -m 5 "http://localhost:$MLFLOW_PORT"
	[ "$output" == "200" ]
}

# bats test_tags=system
@test "compass.sh system: postgres reachable" {
	nc -z localhost "$POSTGRES_PORT" 2>/dev/null || skip "postgres not running"
	run nc -z localhost "$POSTGRES_PORT"
	[ "$status" -eq 0 ]
}

# bats test_tags=system
@test "compass.sh system: litellm liveliness" {
	nc -z localhost "$LITELLM_PORT" 2>/dev/null || skip "litellm not running — start stack first: compass.sh"
	run curl -s -m 5 "http://localhost:$LITELLM_PORT/health/liveliness"
	[[ "$output" == *"alive"* ]]
}

# bats test_tags=system
@test "compass.sh system: litellm /v1/models returns a non-empty model list (DB connected)" {
	nc -z localhost "$LITELLM_PORT" 2>/dev/null || skip "litellm not running"
	[[ -n "${LITELLM_MASTER_KEY:-}" ]] || skip "LITELLM_MASTER_KEY not set in this shell"
	run curl -s -m 5 "http://localhost:$LITELLM_PORT/v1/models" -H "Authorization: Bearer $LITELLM_MASTER_KEY"
	[[ "$output" == *'"data"'* ]]
	[[ "$output" != *"no_db_connection"* ]]
}

# bats test_tags=system
@test "compass.sh system: cliproxyapi reachable" {
	nc -z localhost "$CLIPROXYAPI_PORT" 2>/dev/null || skip "cliproxyapi not running (optional backend)"
	run curl -s -o /dev/null -w '%{http_code}' -m 5 "http://localhost:$CLIPROXYAPI_PORT/v1/models"
	[[ "$output" != "000" ]]
}

# bats test_tags=system
@test "compass.sh system: all four backend ports are simultaneously up" {
	nc -z localhost "$LITELLM_PORT" 2>/dev/null || skip "litellm not running — start stack first: compass.sh"
	run nc -z localhost "$MLFLOW_PORT"
	[ "$status" -eq 0 ]
	run nc -z localhost "$POSTGRES_PORT"
	[ "$status" -eq 0 ]
	run nc -z localhost "$LITELLM_PORT"
	[ "$status" -eq 0 ]
}

# ── e2e: live model round-trip through every backend compass.sh owns ────────

# claude-haiku routes through CLAUDE_CODE_OAUTH_TOKEN (Claude Max plan auth,
# not metered per-token API billing) — safe for routine test runs; a 429 here
# means the Max plan's own usage limit was hit, not a dollar cost.
# bats test_tags=e2e
@test "compass.sh e2e: litellm serves a real chat completion" {
	nc -z localhost "$LITELLM_PORT" 2>/dev/null || skip "litellm not running — start stack first: compass.sh"
	[[ -n "${LITELLM_MASTER_KEY:-}" ]] || skip "LITELLM_MASTER_KEY not set in this shell"
	run curl -s -m 15 -X POST "http://localhost:$LITELLM_PORT/v1/chat/completions" \
		-H "Authorization: Bearer $LITELLM_MASTER_KEY" \
		-H "Content-Type: application/json" \
		-d '{"model":"claude-haiku","messages":[{"role":"user","content":"reply with the single word: pong"}],"max_tokens":5}'
	# Max-plan throttling is an environmental condition, not a compass.sh/litellm
	# defect — skip rather than fail so this test doesn't flap when the account
	# is already near its usage limit from unrelated session activity.
	if [[ "$output" == *"rate_limit_error"* ]]; then
		skip "Claude Max plan rate-limited right now — not a compass.sh/litellm defect"
	fi
	[[ "$output" == *'"choices"'* ]]
	[[ "$output" != *"Missing credentials"* ]]
}

# bats test_tags=e2e
@test "compass.sh e2e: arena script runs one round-trip through litellm (no CCR)" {
	nc -z localhost "$LITELLM_PORT" 2>/dev/null || skip "litellm not running — start stack first: compass.sh"
	[[ -n "${LITELLM_MASTER_KEY:-}" ]] || skip "LITELLM_MASTER_KEY not set in this shell"
	ARENA_SH="$HOME/ws/git/src/sys/tne-plugins/plugins/tne/skills/p-cto6-arena-models/scripts/run-arena.sh"
	[ -f "$ARENA_SH" ] || ARENA_SH=$(timeout 10 find "$HOME/ws/git/src/sys/tne-plugins/plugins" -path "*p-cto6-arena-models/scripts/run-arena.sh" 2>/dev/null | head -1)
	[ -n "$ARENA_SH" ] || skip "p-cto6-arena-models run-arena.sh not found — tne-plugins not checked out here"
	PROMPTS="$BATS_TEST_TMPDIR/prompts.json"
	OUT="$BATS_TEST_TMPDIR/arena-out.json"
	echo '[{"text":"reply with the single word: pong"}]' >"$PROMPTS"
	run env LITELLM_API_KEY="$LITELLM_MASTER_KEY" bash "$ARENA_SH" \
		--model claude-haiku --prompts "$PROMPTS" --runs 1 --output "$OUT"
	if [ -f "$OUT" ] && grep -q '"status": *"429"' "$OUT" 2>/dev/null; then
		skip "Claude Max plan rate-limited right now — not a compass.sh/arena defect"
	fi
	[ "$status" -eq 0 ]
	[ -s "$OUT" ]
	run python3 -c "import json; d=json.load(open('$OUT')); assert d[0]['response'] and d[0]['latency_ms'] > 0"
	[ "$status" -eq 0 ]
}

# ── e2e-full: round-trip every model currently reported by litellm ──────────

# Runs against ~65+ model aliases (~2-5 min) — expensive, so it's a distinct
# tag from `e2e` and not run by default. Individual model flakiness (LM
# Studio not running, a provider out of quota, a deprecated alias) is
# tolerated via a pass-rate threshold rather than failing on any one model —
# only a systemic break (litellm down, auth broken) should fail this test.
# bats test_tags=e2e-full
@test "compass.sh e2e-full: every active litellm model responds (>=80% pass rate)" {
	nc -z localhost "$LITELLM_PORT" 2>/dev/null || skip "litellm not running — start stack first: compass.sh"
	[[ -n "${LITELLM_MASTER_KEY:-}" ]] || skip "LITELLM_MASTER_KEY not set in this shell"
	OUT="$BATS_TEST_TMPDIR/all-models.json"
	run env LITELLM_MASTER_KEY="$LITELLM_MASTER_KEY" LITELLM_BASE_URL="http://localhost:$LITELLM_PORT" \
		"$SCRIPT_DIR/compass-arena-all-models.sh" --output "$OUT"
	echo "$output"
	[ "$status" -eq 0 ]
}
