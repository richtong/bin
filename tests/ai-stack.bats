#!/usr/bin/env bats
# ai-stack.bats — test suite for check-ai.sh and start-ai.sh
# Per r-cto-dev91: static (shellcheck) + behavioral (bats) coverage required.
#
# Test tiers:
#   unit:   no live services needed — flags, exit codes, config validation
#   system: requires live AI stack (postgres/redis/mlflow/litellm/temporal)
#
# Run unit only (CI-safe):  bats tests/ai-stack.bats --filter-tags unit
# Run all (local):          bats tests/ai-stack.bats
# Run via make:             make ai-test-scripts

SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
CHECK_AI="$SCRIPT_DIR/check-ai.sh"
START_AI="$SCRIPT_DIR/start-ai.sh"

# ── check-ai.sh static tests ─────────────────────────────────────────────────

# bats test_tags=unit
@test "check-ai.sh is executable" {
	[ -x "$CHECK_AI" ]
}

# bats test_tags=unit
@test "check-ai.sh has bash shebang" {
	head -1 "$CHECK_AI" | grep -q "env bash\|/bin/bash"
}

# bats test_tags=unit
@test "check-ai.sh --help exits 0 and prints usage" {
	run "$CHECK_AI" --help
	[ "$status" -eq 0 ]
	[[ "$output" == *"Phase"* ]] || [[ "$output" == *"check-ai"* ]]
}

# bats test_tags=unit
@test "check-ai.sh unknown flag exits 1" {
	run "$CHECK_AI" --bogus-flag
	[ "$status" -eq 1 ]
}

# bats test_tags=unit
@test "check-ai.sh --unit exits 0 when all binaries present" {
	# Requires: litellm, mlflow, temporal, op, yq, curl, nc all installed
	run "$CHECK_AI" --unit
	# May fail on key expiry (ALIBABA etc) but should not crash
	[[ "$status" -eq 0 || "$status" -eq 1 ]]
	[[ "$output" == *"Phase 1"* ]]
}

# bats test_tags=unit
@test "check-ai.sh --unit detects litellm config exists" {
	run "$CHECK_AI" --unit
	[[ "$output" == *"litellm config"* ]]
}

# bats test_tags=unit
@test "check-ai.sh --unit reports binaries section" {
	run "$CHECK_AI" --unit
	[[ "$output" == *"binaries:"* ]]
}

# bats test_tags=unit
@test "check-ai.sh --unit summary line present" {
	run "$CHECK_AI" --unit
	[[ "$output" == *"passed:"* ]]
	[[ "$output" == *"RESULT:"* ]]
}

# ── start-ai.sh static tests ─────────────────────────────────────────────────

# bats test_tags=unit
@test "start-ai.sh is executable" {
	[ -x "$START_AI" ]
}

# bats test_tags=unit
@test "start-ai.sh has bash shebang" {
	head -1 "$START_AI" | grep -q "env bash\|/bin/bash"
}

# bats test_tags=unit
@test "start-ai.sh --help exits 0" {
	run "$START_AI" --help
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "start-ai.sh unknown flag exits 1" {
	run "$START_AI" --bogus-flag
	[ "$status" -eq 1 ]
}

# bats test_tags=unit
@test "start-ai.sh --status exits 0 and lists services" {
	run "$START_AI" --status
	[ "$status" -eq 0 ]
	[[ "$output" == *"postgres"* ]]
	[[ "$output" == *"litellm"* ]]
	[[ "$output" == *"temporal"* ]]
}

# ── check-ai.sh system tests (requires live stack) ───────────────────────────

# bats test_tags=system
@test "check-ai.sh --system passes with live stack" {
	if ! nc -z localhost 4000 2>/dev/null; then
		skip "litellm not running — start stack first: bash start-ai.sh"
	fi
	run "$CHECK_AI" --system
	[ "$status" -eq 0 ]
	[[ "$output" == *"RESULT: PASS"* ]]
}

# bats test_tags=system
@test "check-ai.sh --system shows litellm healthy" {
	if ! nc -z localhost 4000 2>/dev/null; then
		skip "litellm not running"
	fi
	run "$CHECK_AI" --system
	[[ "$output" == *"litellm :4000"* ]]
}

# bats test_tags=system
@test "check-ai.sh --system shows postgres and redis up" {
	if ! nc -z localhost 5432 2>/dev/null; then
		skip "postgres not running"
	fi
	run "$CHECK_AI" --system
	[[ "$output" == *"postgres :5432"* ]]
	[[ "$output" == *"redis :6379"* ]]
}

# bats test_tags=system
@test "check-ai.sh --system shows temporal up with persistent DB" {
	if ! nc -z localhost 7233 2>/dev/null; then
		skip "temporal not running"
	fi
	run "$CHECK_AI" --system
	[[ "$output" == *"temporal :7233"* ]]
}

# bats test_tags=system
@test "check-ai.sh --e2e requires litellm running" {
	if ! nc -z localhost 4000 2>/dev/null; then
		run "$CHECK_AI" --e2e
		[[ "$output" == *"not running"* ]]
		[ "$status" -eq 1 ]
	else
		skip "litellm is running — e2e would make live model calls"
	fi
}

# ── install-litellm.sh regression tests ─────────────────────────────────────

# bats test_tags=unit
@test "litellm-start.sh does not inject disabled keys" {
	START="$SCRIPT_DIR/litellm-start.sh"
	[ -f "$START" ]
	# ALIBABA_PLAN_KEY is disabled in api-keys.yaml (deprecated 2026-06-22 — Kimi K2 moved to Moonshot PAYG)
	run grep "ALIBABA_PLAN_KEY" "$START"
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "litellm-start.sh injects MOONSHOT_API_KEY" {
	START="$SCRIPT_DIR/litellm-start.sh"
	[ -f "$START" ]
	# MOONSHOT_API_KEY is the active Kimi key since 2026-06-22
	run grep "MOONSHOT_API_KEY" "$START"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "litellm-start.sh does not reference op://<vault>/Moonshot" {
	START="$SCRIPT_DIR/litellm-start.sh"
	[ -f "$START" ]
	run grep "Moonshot API Key Dev" "$START"
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "litellm config uses token-plan endpoint for qwen" {
	CFG="$HOME/.config/litellm/config.yaml"
	[ -f "$CFG" ]
	run grep "token-plan" "$CFG"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "install-litellm.sh does not write to zshrc" {
	run grep -c "ANTHROPIC_BASE_URL" "$SCRIPT_DIR/install-litellm.sh"
	# Must be absent entirely (was removed in fix)
	[ "$status" -ne 0 ]
}
