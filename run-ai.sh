#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Launch an AI coding assistant (claude/codex/aider) routed through LiteLLM.
## Ported from lib/include.ai.mk ai-run / ai-p targets.
##
## Usage:
##   ai-run.sh [--model MODEL] [--batch PROMPT] [HARNESS_ARGS...]
##
##   HARNESS   AI coding assistant CLI (default: claude). Override: HARNESS=codex
##   MODEL     LiteLLM model_name from ~/.config/litellm/config.yaml
##             Empty = Claude Max OAuth passthrough (default).
##             Run check-ai.sh --models to list all available models.
##   --batch   Run claude -p (single batch invocation) with PROMPT.
##             Equivalent to: make ai-p PROMPT='...' MODEL=...
##
## Examples:
##   ai-run.sh                              # claude via Max plan (default)
##   ai-run.sh --model kimi-k2.6           # Kimi via Alibaba MaaS Team Edition (PLAN)
##   ai-run.sh --model gemini-2.5-flash    # Gemini via CLIProxyAPI
##   ai-run.sh --batch "summarize foo.md" --model deepseek-v4-pro
##   HARNESS=codex ai-run.sh               # Codex CLI via ChatGPT plan
##
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}

LITELLM_PORT="${LITELLM_PORT:-4000}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
LLS_PORT="${LLS_PORT:-8081}"
HARNESS="${HARNESS:-claude}"
MODEL="${MODEL:-}"
BATCH_PROMPT=""
BATCH_ARGS="${AI_P_ARGS:-}"

while [[ $# -gt 0 ]]; do
	case "$1" in
	--model)
		MODEL="$2"
		shift
		;;
	--batch)
		BATCH_PROMPT="$2"
		shift
		;;
	-h | --help)
		grep "^##" "$0" | sed 's/^## \{0,1\}//'
		exit 0
		;;
	*) break ;;
	esac
	shift
done

# ── Preflight: LiteLLM must be up ─────────────────────────────────────────────
if ! curl -sf "http://localhost:$LITELLM_PORT/health/readiness" >/dev/null 2>&1; then
	echo "LiteLLM not ready on :$LITELLM_PORT — run: start-ai.sh" >&2
	exit 1
fi

# ── Preflight: lls/ models need llama-server ──────────────────────────────────
if [[ "$MODEL" == lls/* ]]; then
	nc -z localhost "$LLS_PORT" 2>/dev/null ||
		{
			echo "llama-server not running on :$LLS_PORT — run: make lls-start" >&2
			exit 1
		}
fi

# ── Preflight: lms/ models — load into LM Studio ─────────────────────────────
if [[ "$MODEL" == lms/* ]]; then
	lms load "${MODEL#lms/}" --gpu max 2>/dev/null ||
		echo "⚠️  lms load failed — model may already be loaded"
fi

# ── Build env ─────────────────────────────────────────────────────────────────
declare -a ENV_VARS=(
	"ANTHROPIC_BASE_URL=http://localhost:$LITELLM_PORT"
	"OPENAI_BASE_URL=http://localhost:$LITELLM_PORT"
	"TNE_SESSION_MODEL=$MODEL"
	"CLAUDE_CODE_ENABLE_TELEMETRY=1"
	"OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf"
	"OTEL_EXPORTER_OTLP_ENDPOINT=http://localhost:$MLFLOW_PORT"
	'OTEL_EXPORTER_OTLP_HEADERS=x-mlflow-experiment-id=2'
)
[[ -n "$MODEL" ]] && ENV_VARS+=("ANTHROPIC_CUSTOM_MODEL_OPTION=$MODEL")

# ── Launch ────────────────────────────────────────────────────────────────────
if [[ -n "$BATCH_PROMPT" ]]; then
	# shellcheck disable=SC2086
	env -u ANTHROPIC_MAX "${ENV_VARS[@]}" \
		claude -p ${BATCH_ARGS:+"$BATCH_ARGS"} ${MODEL:+--model "$MODEL"} "$BATCH_PROMPT"
else
	# shellcheck disable=SC2086
	env -u CLAUDECODE -u ANTHROPIC_MAX "${ENV_VARS[@]}" \
		"$HARNESS" ${MODEL:+--model "$MODEL"} "$@"
fi
