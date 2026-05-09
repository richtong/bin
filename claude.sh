#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
# Runs Claude Code with LiteLLM proxy (always on) and optional model selection.
#   claude.sh               — Anthropic Max plan (default, via LiteLLM caching)
#   claude.sh -c kimi-k2.6  — select a cloud model from LiteLLM config
#   claude.sh -l lms-gemma-4-e4b  — select a local (LM Studio) model
#   claude.sh -c codex      — Codex plan via CLIProxyAPI
#   claude.sh -h            — show all available models
#
# LiteLLM always-on: caching, fallback chains, format-translation, MLflow observability.
# Max plan: LiteLLM passes OAuth Authorization header unchanged (mixed auth mode).
# Do NOT set ANTHROPIC_API_KEY in the config — it would override Max OAuth.
# See: docs.litellm.ai/docs/tutorials/claude_code_max_subscription
#
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

LITELLM_CONFIG="${LITELLM_CONFIG:-$HOME/.config/litellm/config.yaml}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
MLFLOW_DIR="${MLFLOW_DIR:-$HOME/.local/share/mlflow}"
CLOUD_MODEL="${CLOUD_MODEL:-}" # -c: cloud model_name from LiteLLM config
LOCAL_MODEL="${LOCAL_MODEL:-}" # -l: local (LM Studio) model_name from LiteLLM config

# ── Helper: list models from LiteLLM config via API or config parse ──────────
_list_models() {
	local prefix="${1:-}" # optional filter prefix (e.g. "lms-" for local models)
	# Try LiteLLM /models API first (only works if already running)
	local api_models=""
	if pgrep -f "litellm.*$LITELLM_PORT" >/dev/null 2>&1; then
		api_models=$(curl -sf "http://localhost:$LITELLM_PORT/models" 2>/dev/null |
			python3 -c "import json,sys; d=json.load(sys.stdin); [print(m['id']) for m in d.get('data',[])]" 2>/dev/null || true)
	fi
	# Fall back to parsing config.yaml
	if [[ -z "$api_models" && -f "$LITELLM_CONFIG" ]]; then
		api_models=$(python3 -c "
import yaml
with open('$LITELLM_CONFIG') as f:
    cfg = yaml.safe_load(f)
models = sorted(set(m['model_name'] for m in cfg.get('model_list', [])))
for m in models: print(m)
" 2>/dev/null || true)
	fi
	if [[ -n "$prefix" ]]; then
		echo "$api_models" | grep "^${prefix}" || true
	else
		echo "$api_models"
	fi
}

OPTIND=1
while getopts "hdvc:l:s" opt; do
	case "$opt" in
	h)
		# Read models from LiteLLM config, annotate with billing type
		ALL_MODELS=$(_list_models)
		CLOUD_MODELS=$(echo "$ALL_MODELS" | grep -v "^lms-" | while IFS= read -r m; do
			case "$m" in
			claude-*) echo "  $m  [PLAN — Max subscription]" ;;
			kimi-*) echo "  $m  [CODING PLAN — \$19/mo]" ;;
			glm-*) echo "  $m  [CODING PLAN — ~\$10/mo]" ;;
			qwen3*) echo "  $m  [CODING PLAN — \$50/mo]" ;;
			minimax-*) echo "  $m  [PLAN]" ;;
			gemini-*) echo "  $m  [PAYG / free flash tier]" ;;
			routellm) echo "  $m  [auto-routes weak→strong based on difficulty]" ;;
			codex*) echo "  $m  [PLAN — via CLIProxyAPI + codex login]" ;;
			*proxy*) echo "  $m  [PLAN — via CLIProxyAPI]" ;;
			*) echo "  $m" ;;
			esac
		done || true)
		LOCAL_MODELS=$(echo "$ALL_MODELS" | grep "^lms-" | sed 's/^/  /' || true)

		cat <<-EOF
			Run Claude Code with LiteLLM (always on) and optional model selection.
			usage: $SCRIPTNAME [ flags ] -- [ claude options ]
			   All arguments after -- are passed to claude.
			flags:
				-h         help (shows available models)
				-d         $($DEBUGGING && echo "no ")debugging
				-v         $($VERBOSE && echo "not ")verbose
				-c MODEL   select cloud model (see list below)
				-l MODEL   select local model — LM Studio (see list below)
				-s         show sidecar service status

			Examples:
			  $SCRIPTNAME                     # Anthropic Max plan (default, via LiteLLM caching)
			  $SCRIPTNAME -c kimi-k2.6        # Kimi K2 Coding Plan (\$19/mo flat rate)
			  $SCRIPTNAME -c glm-5.1          # GLM Coding Plan (~\$10/mo)
			  $SCRIPTNAME -c gemini-2.5-flash # Gemini flash (PAYG)
			  $SCRIPTNAME -c routellm         # Auto-route by difficulty (kimi weak, claude strong)
			  $SCRIPTNAME -c codex            # ChatGPT/Codex plan (CLIProxyAPI)
			  $SCRIPTNAME -l lms-gemma-4-e4b  # LM Studio local model (FREE)

			Cloud models (from $LITELLM_CONFIG):
			${CLOUD_MODELS:-  (none — run install-ai.sh to generate config)}

			Local models — LM Studio (lms-*) (from $LITELLM_CONFIG):
			${LOCAL_MODELS:-  (none — add lms-* entries to config, or run install-ai.sh)}

			CLIProxyAPI models (plan proxy — wraps CLI auth as OpenAI API):
			  -c codex        ChatGPT/Codex plan via \`codex\` CLI (codex login)
			  -c gemini-proxy Google Gemini plan via \`gemini\` CLI (gemini auth login)
			  Install: brew install cliproxyapi && cliproxyapi start

			RouteLLM (automatic difficulty routing):
			  -c routellm     routes easy prompts to kimi-k2.6, hard prompts to claude-sonnet-4-6
			  Config: ~/.config/routellm/config.yaml (written by install-ai.sh)
			  Requires RouteLLM server: python -m routellm.server --port 6060

			Billing types:
			  CODING PLAN = monthly flat rate (best for code-heavy sessions, cheaper than PAYG)
			  PLAN        = OAuth plan login (claude /login, gemini auth login, codex login)
			  PAYG        = pay-as-you-go API tokens
			  FREE        = zero marginal cost (local or provider free tier)

			Required env vars per provider (set via 1Password / install-1password.sh):
			  ANTHROPIC_API_KEY     claude-* models
			  MOONSHOT_API_KEY      kimi-* models (Coding Plan)
			  GEMINI_API_KEY        gemini-* models
			  Z_AI_API_KEY          glm-* models (Coding Plan)
			  MINIMAX_API_KEY       minimax-* models
			  QWEN_CODING_API_KEY   qwen3* models (Coding Plan)
			  LM_STUDIO_API_TOKEN   lms-* models (usually not required)
			  (CLIProxyAPI uses existing CLI auth — no separate API key needed)

			Sidecar startup is idempotent — running this twice does not start duplicate processes.

		EOF
		exit 0
		;;
	d)
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	c)
		CLOUD_MODEL="$OPTARG"
		;;
	l)
		LOCAL_MODEL="$OPTARG"
		;;
	s)
		echo "LiteLLM :$LITELLM_PORT: $(nc -z localhost "$LITELLM_PORT" 2>/dev/null && echo running || echo stopped)"
		echo "MLflow   :$MLFLOW_PORT: $(nc -z localhost "$MLFLOW_PORT" 2>/dev/null && echo running || echo stopped)"
		echo "CLIProxyAPI: $(pgrep -f "cliproxyapi" >/dev/null 2>&1 && echo running || echo stopped)"
		echo "LM Studio: $(pgrep -x "LM Studio" >/dev/null 2>&1 && echo running || echo stopped)"
		exit 0
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-util.sh

if $VERBOSE && (($# > 0)); then
	log_verbose "Passing arguments to claude: $*"
fi

# ── Install check ───────────────────────────────────────────────────────────
# litellm and mlflow are Python tools — install via uv/uvx, not brew
if ! command -v litellm >/dev/null 2>&1 && ! uvx litellm --version >/dev/null 2>&1; then
	log_warning "litellm not found — run: uv tool install 'litellm[proxy]'"
fi
if ! command -v mlflow >/dev/null 2>&1 && ! uvx mlflow --version >/dev/null 2>&1; then
	log_warning "mlflow not found — run: uv tool install mlflow"
fi

# ── Sidecar: MLflow tracking server — always started ──────────────────────
_mlflow_listening() {
	nc -z localhost "$MLFLOW_PORT" >/dev/null 2>&1
}
if _mlflow_listening; then
	log_verbose "MLflow already listening on :$MLFLOW_PORT"
elif ! command -v mlflow >/dev/null 2>&1 && ! uvx mlflow --version >/dev/null 2>&1; then
	log_warning "mlflow not found — run: uv tool install mlflow"
else
	MLFLOW_CMD=$(command -v mlflow 2>/dev/null || echo "uvx mlflow")
	mkdir -p "$MLFLOW_DIR"
	log_verbose "Starting MLflow on :$MLFLOW_PORT"
	$MLFLOW_CMD server --port "$MLFLOW_PORT" \
		--backend-store-uri "sqlite:///$MLFLOW_DIR/mlflow.db" \
		--default-artifact-root "$MLFLOW_DIR/artifacts" \
		>>"${TMPDIR:-/tmp}/mlflow.log" 2>&1 &
	for _i in 1 2 3; do
		sleep 2
		_mlflow_listening && break
	done
	if ! _mlflow_listening; then
		log_warning "MLflow failed to start — check ${TMPDIR:-/tmp}/mlflow.log"
	fi
fi

# ── Sidecar: LiteLLM proxy — always started ────────────────────────────────
_litellm_listening() {
	nc -z localhost "$LITELLM_PORT" >/dev/null 2>&1
}
if _litellm_listening; then
	log_verbose "LiteLLM already listening on :$LITELLM_PORT"
elif [[ ! -f "$LITELLM_CONFIG" ]]; then
	log_warning "LiteLLM config not found: $LITELLM_CONFIG — run install-ai.sh"
	log_warning "Continuing without LiteLLM — no caching or fallback chains"
else
	# Kill any stale processes that aren't actually serving
	pkill -f "litellm.*$LITELLM_PORT" 2>/dev/null || true
	log_verbose "Starting LiteLLM on :$LITELLM_PORT"
	litellm --config "$LITELLM_CONFIG" --port "$LITELLM_PORT" \
		>>"${TMPDIR:-/tmp}/litellm.log" 2>&1 &
	# Wait up to 10s for the port to open
	for _i in 1 2 3 4 5; do
		sleep 2
		_litellm_listening && break
	done
	if ! _litellm_listening; then
		log_warning "LiteLLM failed to start — check ${TMPDIR:-/tmp}/litellm.log"
	fi
fi

if _litellm_listening; then
	export ANTHROPIC_BASE_URL="http://localhost:$LITELLM_PORT"
fi

# ── Model selection ────────────────────────────────────────────────────────
# LiteLLM routes by model_name in the config. Claude Code selects via CLAUDE_MODEL.
# For CLIProxyAPI models (codex, gemini-proxy), warn if proxy isn't running.
if [[ -n "$CLOUD_MODEL" ]]; then
	export CLAUDE_MODEL="$CLOUD_MODEL"
	log_verbose "Model: $CLOUD_MODEL (cloud, via LiteLLM)"
	if [[ "$CLOUD_MODEL" == *proxy* || "$CLOUD_MODEL" == "codex" ]]; then
		if ! pgrep -f "cliproxyapi" >/dev/null 2>&1; then
			log_warning "CLIProxyAPI not running — needed for $CLOUD_MODEL"
			log_warning "Install: brew install cliproxyapi  then: cliproxyapi start"
		fi
	fi
elif [[ -n "$LOCAL_MODEL" ]]; then
	export CLAUDE_MODEL="$LOCAL_MODEL"
	log_verbose "Model: $LOCAL_MODEL (local / LM Studio, via LiteLLM)"
	# Open LM Studio on macOS so the local server is available
	if in_os mac && ! pgrep -x "LM Studio" >/dev/null 2>&1; then
		log_verbose "Opening LM Studio for local model serving"
		open -a "LM Studio" 2>/dev/null || log_warning "LM Studio not installed"
	fi
fi
# (no flag) = Anthropic default via LiteLLM caching — Max plan OAuth flows through

CLAUDE_MEM_ROOT="$HOME/.claude/plugins/cache/thedotmack/claude-mem"

# claude-mem context injection settings
export CLAUDE_MEM_CONTEXT_OBSERVATIONS="${CLAUDE_MEM_CONTEXT_OBSERVATIONS:-0}"
export CLAUDE_MEM_CONTEXT_FULL_COUNT="${CLAUDE_MEM_CONTEXT_FULL_COUNT:-0}"
export CLAUDE_MEM_CONTEXT_SESSION_COUNT="${CLAUDE_MEM_CONTEXT_SESSION_COUNT:-0}"
export CLAUDE_MEM_CONTEXT_SHOW_LAST_SUMMARY="${CLAUDE_MEM_CONTEXT_SHOW_LAST_SUMMARY:-false}"
export CLAUDE_MEM_CONTEXT_SHOW_TERMINAL_OUTPUT="${CLAUDE_MEM_CONTEXT_SHOW_TERMINAL_OUTPUT:-false}"

claude "$@"

# Cleanup: kill claude-mem daemon if no other Claude sessions remain
if [[ -d "$CLAUDE_MEM_ROOT" ]] && ! pgrep -x claude >/dev/null 2>&1; then
	log_verbose "No remaining Claude sessions, stopping claude-mem daemon"
	pkill -f "worker-service.cjs --daemon" 2>/dev/null || true
	pkill -f "chroma-mcp.*claude-mem" 2>/dev/null || true
fi
