#!/usr/bin/env bash
# compass-arena-all-models.sh — round-trip every model litellm currently reports,
# via the compass.sh-started litellm proxy. Classifies each as pass/skip/fail and
# writes a JSON summary. Used by tests/compass.bats (e2e-full tier) and standalone.
#
# Usage: compass-arena-all-models.sh [--base-url URL] [--output PATH]
set -euo pipefail

BASE_URL="${LITELLM_BASE_URL:-http://127.0.0.1:4000}"
OUTPUT="${OUTPUT:-/dev/stdout}"
# Individual models flap for reasons unrelated to compass.sh/litellm health
# (LM Studio not running locally, a provider's quota exhausted, an upstream
# alias deprecated) — a systemic break (litellm itself down, auth broken)
# drags the pass rate well below this; a few stale/local aliases don't.
MIN_PASS_RATE="${MIN_PASS_RATE:-80}"
while [[ $# -gt 0 ]]; do
	case "$1" in
	--base-url)
		BASE_URL="$2"
		shift 2
		;;
	--output)
		OUTPUT="$2"
		shift 2
		;;
	--min-pass-rate)
		MIN_PASS_RATE="$2"
		shift 2
		;;
	*)
		echo "Unknown arg: $1" >&2
		exit 1
		;;
	esac
done

: "${LITELLM_MASTER_KEY:?LITELLM_MASTER_KEY must be set}"

MODELS=$(curl -s -m 10 "$BASE_URL/v1/models" -H "Authorization: Bearer $LITELLM_MASTER_KEY" | jq -r '.data[].id')

RESULTS="[]"
while IFS= read -r model; do
	[[ -z "$model" ]] && continue
	# Image-generation aliases don't speak the chat-completions contract.
	[[ "$model" == *image* ]] && {
		RESULTS=$(echo "$RESULTS" | jq --arg m "$model" '. + [{model:$m, verdict:"skip", reason:"image model"}]')
		continue
	}
	# lls/* (local llama-server GGUF fallbacks on :8081) aren't part of the
	# standard stack compass.sh starts — only lms/* (LM Studio) is. Skip
	# rather than fail so this test doesn't flap when llama-server isn't up.
	[[ "$model" == lls/* ]] && {
		RESULTS=$(echo "$RESULTS" | jq --arg m "$model" '. + [{model:$m, verdict:"skip", reason:"lls/* not part of standard stack"}]')
		continue
	}
	RESPONSE=$(curl -sS -m 20 -w '\n{"http_status":%{http_code}}' \
		-X POST "$BASE_URL/v1/chat/completions" \
		-H "Authorization: Bearer $LITELLM_MASTER_KEY" \
		-H "Content-Type: application/json" \
		-d "$(jq -n --arg m "$model" '{model:$m,max_tokens:5,messages:[{role:"user",content:"say pong"}]}')" \
		2>&1 || true)
	STATUS=$(echo "$RESPONSE" | tail -1 | jq -r '.http_status // "0"' 2>/dev/null || echo "0")
	BODY=$(echo "$RESPONSE" | sed '$d')

	if [[ "$STATUS" == "200" ]]; then
		VERDICT="pass"
		REASON=""
	elif [[ "$STATUS" == "429" ]]; then
		VERDICT="skip"
		REASON="rate limited"
	elif echo "$BODY" | grep -qi "missing credentials\|no.*api.*key\|not.*configured"; then
		VERDICT="skip"
		REASON="no credentials configured for this backend"
	else
		VERDICT="fail"
		REASON="http_status=$STATUS"
	fi
	RESULTS=$(echo "$RESULTS" | jq --arg m "$model" --arg v "$VERDICT" --arg r "$REASON" \
		'. + [{model:$m, verdict:$v, reason:$r}]')
done <<<"$MODELS"

echo "$RESULTS" | jq '.' >"$OUTPUT"

PASS=$(echo "$RESULTS" | jq '[.[] | select(.verdict=="pass")] | length')
SKIP=$(echo "$RESULTS" | jq '[.[] | select(.verdict=="skip")] | length')
FAIL=$(echo "$RESULTS" | jq '[.[] | select(.verdict=="fail")] | length')
TOTAL=$(echo "$MODELS" | wc -l | tr -d ' ')
# Pass rate is measured against attempted (pass+fail) models — skips (rate
# limit, no credentials) are excluded since they're not attempts that could
# have passed or failed.
ATTEMPTED=$((PASS + FAIL))
PASS_RATE=100
[[ "$ATTEMPTED" -gt 0 ]] && PASS_RATE=$((PASS * 100 / ATTEMPTED))
echo "pass=$PASS skip=$SKIP fail=$FAIL total=$TOTAL pass_rate=${PASS_RATE}% (threshold ${MIN_PASS_RATE}%)" >&2
if [[ "$FAIL" -gt 0 ]]; then
	echo "$RESULTS" | jq -r '.[] | select(.verdict=="fail") | "  FAIL \(.model): \(.reason)"' >&2
fi
[[ "$PASS_RATE" -ge "$MIN_PASS_RATE" ]]
