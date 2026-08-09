#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start RouteLLM difficulty-routing server.
## Ported from lib/include.ai.mk routellm target.
##
## Usage: start-routellm.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPTNAME="${BASH_SOURCE[0]}"
SCRIPTNAME="$(basename "$SCRIPTNAME")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
ROUTELLM_PORT="${ROUTELLM_PORT:-6060}"
ROUTELLM_CFG="${ROUTELLM_CFG:-$HOME/.config/routellm/config.yaml}"
LITELLM_BASE_URL="${LITELLM_BASE_URL:-http://localhost:4000/v1}"
# Per r-coo92 Principle VIII: scripts must assume secrets are pre-resolved in
# env by .envrc/launchd. Never call `op read`/`op signin` directly here.
LITELLM_MASTER_KEY="${LITELLM_MASTER_KEY:-}"
ROUTELLM_ROUTER="${ROUTELLM_ROUTER:-bert}"
WS_DIR="${WS_DIR:-$HOME/ws}"
TNE_LOG_DIR="${TNE_LOG_DIR:-$WS_DIR/logs}"
VERBOSE="${VERBOSE:-false}"

while [[ $# -gt 0 ]]; do
	case "$1" in
	-v) VERBOSE=true ;;
	-h | --help)
		grep "^##" "$0" | sed 's/^## \{0,1\}//'
		exit 0
		;;
	*)
		echo "Unknown flag: $1" >&2
		exit 1
		;;
	esac
	shift
done

# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
log() { if $VERBOSE; then echo "  $*"; fi; }

if nc -z localhost "$ROUTELLM_PORT" 2>/dev/null; then
	log "routellm already running on :$ROUTELLM_PORT"
	exit 0
fi

if [[ -z "$LITELLM_MASTER_KEY" || "$LITELLM_MASTER_KEY" == op://* ]]; then
	echo "WARN: LITELLM_MASTER_KEY not resolved — routellm will start but can't reach litellm's backend models until it's set" >&2
fi

mkdir -p "$TNE_LOG_DIR"
log "Starting routellm on :$ROUTELLM_PORT..."

# routellm's Controller takes routers/strong-model/weak-model/base-url/api-key
# only as CLI flags — the YAML --config file is loaded as a FLAT
# {router_name: {kwargs}} dict passed straight into that router's constructor
# (e.g. mf needs checkpoint_path; see GPT_4_AUGMENTED_CONFIG in controller.py).
# It does NOT supply the actual routing targets, so those are passed
# explicitly here (env-overridable) or it silently falls back to
# router=random + OpenAI's public gpt-4/mixtral models.
_strong_model="${ROUTELLM_STRONG_MODEL:-openai/claude-sonnet-5}"
_weak_model="${ROUTELLM_WEAK_MODEL:-openai/kimi-k2.6}"

# NB: "routellm.server" is not an installable package/tool — the real entry
# point is the `routellm.openai_server` module, run via `python -m` inside
# the routellm[serve] environment (uvx has no console_script for this pkg).
#
# routellm's similarity_weighted router module eagerly constructs a plain
# openai.OpenAI() client at import time regardless of which router is
# selected, which raises immediately if OPENAI_API_KEY is unset. Default
# router is `bert` (local HuggingFace classifier — no runtime API calls).
# `mf`/`sw_ranking` are NOT viable without a real OpenAI key: they call
# OPENAI_CLIENT.embeddings.create() with a hardcoded "text-embedding-3-small"
# model on every request to score prompt difficulty, and that call fails
# hard even if redirected via OPENAI_BASE_URL, since LiteLLM has no model
# registered under that literal name.
#
# strong/weak model names need an explicit provider prefix (openai/) since
# they're proxied through LiteLLM's own OpenAI-compatible /v1 endpoint via
# --base-url — without a prefix, LiteLLM's get_llm_provider() can't infer a
# provider for arbitrary model aliases like "kimi-k2.6" and raises
# BadRequestError: LLM Provider NOT provided.
setsid bash -c "OPENAI_API_KEY='${OPENAI_API_KEY:-dummy-unused-routellm-satisfies-sdk-import}' uvx --from 'routellm[serve]' python -m routellm.openai_server \
	--config '$ROUTELLM_CFG' --port $ROUTELLM_PORT \
	--routers $ROUTELLM_ROUTER --strong-model '$_strong_model' --weak-model '$_weak_model' \
	--base-url '$LITELLM_BASE_URL' --api-key '$LITELLM_MASTER_KEY' \
	</dev/null >>$TNE_LOG_DIR/routellm.log 2>&1" &>/dev/null &

# First run downloads the matrix-factorization router weights from
# Hugging Face, which can take well over 20s — allow up to 3 minutes.
timeout=180
until nc -z localhost "$ROUTELLM_PORT" 2>/dev/null; do
	sleep 1
	timeout=$((timeout - 1))
	[[ $timeout -gt 0 ]] || {
		echo "routellm did not start within 180s — check $TNE_LOG_DIR/routellm.log" >&2
		exit 1
	}
done
log "routellm ready on :$ROUTELLM_PORT"
