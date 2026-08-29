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
