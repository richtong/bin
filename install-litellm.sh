#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install and configure LiteLLM proxy (brew formula + config; Pattern C).
##
## Owns everything that must happen ONCE at install time:
##   1. Seeds ~/.config/litellm/config.yaml from repo template
##   2. Merges provider model_list entries (PROVIDERS list)
##   3. Adds lls/* llama-server entries (from LM Studio GGUF models)
##   4. Ensures PostgreSQL DB exists (spend tracking + Prisma)
##   5. Installs litellm via tne-ai/tne-tap brew formula + Prisma db push (stamped)
##   6. Writes start-litellm.sh from api-keys.yaml
##
## litellm is NOT a brew service (r-cto-ops92 Pattern C): it needs interactive
## 1Password secrets that a launchd agent cannot resolve at login. It is launched
## foreground by start-ai.sh → start-litellm.sh from a shell whose .envrc has
## resolved op:// via op inject (r-cto-dev154).
##
## After running, `make litellm` in include.ai.mk is a thin start-only wrapper.
##
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

PROVIDERS="${PROVIDERS:-claude,claude-opus,claude-haiku,codex,gemini,kimi,qwen,qwen-flash,qwen-max,glm,deepseek,sambanova}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
TNE_REPO="${TNE_REPO:-${WS_DIR:-$HOME/ws}/git/src/sys/tne-plugins}"
LITELLM_DB="${LITELLM_DB:-litellm}"
PRISMA_STAMP="${PRISMA_STAMP:-$HOME/.local/share/make-ai/.stamp-prisma-generated}"

OPTIND=1
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install and configure LiteLLM proxy (brew formula, config, Prisma)
			usage: $SCRIPTNAME [ flags ]
			flags:
			       -h help
			       -d $($DEBUGGING && echo "no ")debugging
			       -v $($VERBOSE && echo "not ")verbose
			       -f $($FORCE && echo "do not ")force reinstall even if config already exists
		EOF
		exit 0
		;;
	d)
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;&
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh lib-ai.sh

# ── 1. Seed config ────────────────────────────────────────────────────────────
log_verbose "install-litellm: configuring LiteLLM proxy"
if ! command -v yq >/dev/null 2>&1; then
	log_warning "yq not found — skipping litellm config generation (install yq first)"
	exit 0
fi
if [[ ! -d "$TNE_REPO" ]]; then
	log_warning "TNE_REPO=$TNE_REPO not found — skipping litellm config generation"
	exit 0
fi

mkdir -p "$HOME/.config/litellm"
LITELLM_CFG="$HOME/.config/litellm/config.yaml"

if [[ ! -f "$LITELLM_CFG" && -f "$TNE_REPO/litellm_config.yaml" ]]; then
	cp "$TNE_REPO/litellm_config.yaml" "$LITELLM_CFG"
	log_verbose "Seeded $LITELLM_CFG from repo template"
fi

config_set_yaml "$LITELLM_CFG" '.general_settings' '{}'
config_set_yaml "$LITELLM_CFG" '.general_settings.port' "${LITELLM_PORT:-4000}"
# master_key/database_url must be wired via os.environ/ refs in the yaml itself —
# a bare `export DATABASE_URL=...` before launch does not enable litellm's DB-backed
# key auth. Without master_key resolved, every request (incl. /v1/models) falls
# through to DB-backed virtual-key auth, which then fails with "No connected db"
# once Prisma was never initialized either. Discovered in production: litellm
# stayed "up" and serving /v1/models fine but 400'd every /v1/chat/completions call.
config_set_yaml "$LITELLM_CFG" '.general_settings.master_key' '"os.environ/LITELLM_MASTER_KEY"'
config_set_yaml "$LITELLM_CFG" '.general_settings.database_url' '"os.environ/DATABASE_URL"'
# Client-header forwarding is enabled per model group (Claude only) further down, via
# litellm_settings.model_group_settings. Never enable it globally: forwarding sends the
# caller's Authorization header to every provider (DeepSeek, MiniMax, GLM, ...), which
# rejects it and exposes the token to third parties. The old key written here,
# litellm_settings.forward_client_headers_to_llm_api, is not read by LiteLLM at all (the
# global flag lives under general_settings), so remove it from existing configs.
config_edit_yaml "$LITELLM_CFG" 'del(.litellm_settings.forward_client_headers_to_llm_api)'
config_set_yaml "$LITELLM_CFG" '.litellm_settings.drop_params' 'true'
config_set_yaml "$LITELLM_CFG" '.litellm_settings.success_callback[0]' '"mlflow"'
config_set_yaml "$LITELLM_CFG" '.litellm_settings.mlflow_tracking_uri' "\"http://localhost:${MLFLOW_PORT}\""
config_set_yaml "$LITELLM_CFG" '.litellm_settings.mlflow_experiment_name' '"ai-usage"'

# ── 2. Provider model_list entries ────────────────────────────────────────────
ai_resolve_model_names

# Source model-cache.env written by sync-model.sh — makes hardcoded fallbacks self-healing.
# On first install (before sync has run) the file won't exist; hardcoded strings are the seed.
MODEL_CACHE="${MODEL_CACHE:-$HOME/.config/litellm/model-cache.env}"
# shellcheck disable=SC1090
[[ -f "$MODEL_CACHE" ]] && source "$MODEL_CACHE"

# Hardcoded strings below are last-resort seeds only — sync-model.sh overwrites model-cache.env
# on every successful run, so these should never be stale in practice.
_QWEN="${AI_MODEL_DASHSCOPE_LATEST:-qwen3.6-plus}"
_QWEN_FLASH="${AI_MODEL_DASHSCOPE_FLASH:-qwen3.6-flash}"
_QWEN_MAX="${AI_MODEL_DASHSCOPE_MAX:-qwen3.7-max}"
_KIMI="${AI_MODEL_KIMI_LATEST:-kimi-k2.6}"
_GLM="${AI_MODEL_Z_AI_LATEST:-glm-5.2}"
_GLM_FLASH="${AI_MODEL_Z_AI_FLASH:-glm-4.7-flash}"
_MINIMAX="${AI_MODEL_MINIMAX_LATEST:-MiniMax-M3}"
_GEMINI="${AI_MODEL_GEMINI_LATEST:-gemini-2.5-flash}"
log_verbose "resolved models: qwen=$_QWEN qwen-flash=$_QWEN_FLASH qwen-max=$_QWEN_MAX kimi=$_KIMI glm=$_GLM minimax=$_MINIMAX gemini=$_GEMINI"

declare -A _LITELLM_PROVIDERS=(
	# Qwen: Alibaba MaaS Team Edition Token Plan (ALIBABA_PLAN_KEY, sk-sp-* format).
	# Key and endpoint are coupled — do NOT use DASHSCOPE_API_KEY here (401).
	# Model names are discovered live from the endpoint; versioned defaults used as fallback.
	[qwen]="{\"model_name\":\"qwen-plus\",\"litellm_params\":{\"model\":\"openai/${_QWEN}\",\"api_base\":\"https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1\",\"api_key\":\"os.environ/ALIBABA_PLAN_KEY\"}}"
	["qwen-flash"]="{\"model_name\":\"qwen-flash\",\"litellm_params\":{\"model\":\"openai/${_QWEN_FLASH}\",\"api_base\":\"https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1\",\"api_key\":\"os.environ/ALIBABA_PLAN_KEY\"}}"
	["qwen-max"]="{\"model_name\":\"qwen-max\",\"litellm_params\":{\"model\":\"openai/${_QWEN_MAX}\",\"api_base\":\"https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1\",\"api_key\":\"os.environ/ALIBABA_PLAN_KEY\"}}"
	[kimi]="{\"model_name\":\"${_KIMI,,}\",\"litellm_params\":{\"model\":\"anthropic/${_KIMI}\",\"api_base\":\"https://api.moonshot.ai/anthropic\",\"api_key\":\"os.environ/MOONSHOT_API_KEY\"}}"
	[glm]="{\"model_name\":\"${_GLM,,}\",\"litellm_params\":{\"model\":\"anthropic/${_GLM}\",\"api_base\":\"https://api.z.ai/api/anthropic\",\"api_key\":\"os.environ/Z_AI_PLAN_KEY\"}}"
	["glm-flash"]="{\"model_name\":\"glm-flash\",\"litellm_params\":{\"model\":\"anthropic/${_GLM_FLASH}\",\"api_base\":\"https://api.z.ai/api/anthropic\",\"api_key\":\"os.environ/Z_AI_PLAN_KEY\"}}"
	# MiniMax: Anthropic-compat endpoint (api.minimax.io/anthropic). M3 is the current flagship.
	[minimax]="{\"model_name\":\"${_MINIMAX,,}\",\"litellm_params\":{\"model\":\"anthropic/${_MINIMAX}\",\"api_base\":\"https://api.minimax.io/anthropic\",\"api_key\":\"os.environ/MINIMAX_PLAN_KEY\"}}"
	[gemini]="{\"model_name\":\"${_GEMINI,,}\",\"litellm_params\":{\"model\":\"gemini/${_GEMINI}\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	# Claude Max OAuth passthrough — no api_key; model_group_settings.forward_client_headers_to_llm_api
	# (set below for these three entries only) forwards the caller's Claude Max/Pro subscription token instead of PAYG billing.
	[claude]='{"model_name":"claude-sonnet-5","litellm_params":{"model":"anthropic/claude-sonnet-5"}}'
	["claude-opus"]='{"model_name":"claude-opus-4-8","litellm_params":{"model":"anthropic/claude-opus-4-8"}}'
	["claude-haiku"]='{"model_name":"claude-haiku-4-5","litellm_params":{"model":"anthropic/claude-haiku-4-5"}}'
	[codex]='{"model_name":"gpt-5.5","litellm_params":{"model":"openai/gpt-5.5","api_base":"http://localhost:8317","api_key":"os.environ/CLIPROXYAPI_KEY"}}'
	[ollama]='{"model_name":"ollama-local","litellm_params":{"model":"ollama/devstral","api_base":"http://localhost:11434"}}'
	# DeepSeek: native Anthropic-compat API (PAYG). Not via SambaNova.
	[deepseek]='{"model_name":"deepseek-v3","litellm_params":{"model":"anthropic/deepseek-chat","api_base":"https://api.deepseek.com/anthropic","api_key":"os.environ/DEEPSEEK_API_KEY"}}'
	# SambaNova: fast open-model inference (separate provider, not a DeepSeek alias)
	[sambanova]='{"model_name":"sambanova-llama","litellm_params":{"model":"sambanova/Meta-Llama-3.3-70B-Instruct","api_key":"os.environ/SAMBANOVA_API_KEY"}}'
)

IFS=',' read -ra _PROVIDER_LIST <<<"$PROVIDERS"
_CLAUDE_FORWARD_MODELS=()
for _p in "${_PROVIDER_LIST[@]}"; do
	_p="${_p// /}"
	if [[ -n "${_LITELLM_PROVIDERS[$_p]:-}" ]]; then
		config_upsert_yaml "$LITELLM_CFG" .model_list model_name "${_LITELLM_PROVIDERS[$_p]}"
		log_verbose "litellm_config.yaml: upserted provider $_p"
		# Claude Max OAuth passthrough entries carry no api_key — only these need the
		# caller's token forwarded.
		case "$_p" in
		claude | claude-opus | claude-haiku)
			_CLAUDE_FORWARD_MODELS+=("$(jq -r '.model_name' <<<"${_LITELLM_PROVIDERS[$_p]}")")
			;;
		esac
	fi
done
# Rewrite (not append) so renamed/retired Claude models don't linger in the list.
_forward_json=$(printf '%s\n' "${_CLAUDE_FORWARD_MODELS[@]}" | jq -R . | jq -sc 'map(select(length > 0))')
config_edit_yaml "$LITELLM_CFG" ".litellm_settings.model_group_settings.forward_client_headers_to_llm_api = ${_forward_json}"
log_verbose "litellm_config.yaml: forward_client_headers_to_llm_api scoped to ${_forward_json}"

# routellm's model-name protocol is "router-<router>-<threshold>" (exactly
# 3 dash-separated fields — routellm/controller.py's _parse_model_name does
# a hard `model.split("-", 2)` then float()s the 3rd field), NOT the model
# names themselves — those are supplied separately via start-routellm.sh's
# --strong-model/--weak-model CLI flags. Must match ROUTELLM_ROUTER/THRESHOLD
# in start-routellm.sh. Default router is `bert` (local HuggingFace
# classifier, no runtime OpenAI dependency) — see start-routellm.sh for why
# `mf`/`sw_ranking` are not viable without a real OpenAI API key.
ROUTELLM_ROUTER="bert"
ROUTELLM_THRESHOLD="0.5"
_ROUTELLM_ENTRY="{\"model_name\":\"routellm\",\"litellm_params\":{\"model\":\"openai/router-${ROUTELLM_ROUTER}-${ROUTELLM_THRESHOLD}\",\"api_base\":\"http://localhost:6060/v1\",\"api_key\":\"dummy\"}}"
config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_ROUTELLM_ENTRY"
log_verbose "litellm_config.yaml: upserted routellm"

ROUTELLM_CFG="$HOME/.config/routellm/config.yaml"
mkdir -p "$(dirname "$ROUTELLM_CFG")"
if [[ ! -f "$ROUTELLM_CFG" ]]; then
	# NB: routellm.Controller loads this file as a FLAT {router_name: {kwargs}}
	# dict and passes config.get(router, {}) straight into that router class's
	# constructor as **kwargs (see GPT_4_AUGMENTED_CONFIG in controller.py) —
	# it must NOT be wrapped in extra "routers:"/"server:" keys, and it must
	# only contain kwargs MatrixFactorizationRouter.__init__ actually accepts
	# (checkpoint_path, strong_model, weak_model, hidden_size, ...). "threshold"
	# is NOT a constructor kwarg (it's per-request, via the router-mf-<n> model
	# name above), so it must not be included here. The mf router's own
	# strong_model/weak_model kwargs (if set) must be names from its pretrained
	# embedding vocabulary (routers/matrix_factorization/model.py MODEL_IDS,
	# e.g. "gpt-4-1106-preview") — NOT our real routing targets, so leave them
	# at their (pretrained-compatible) defaults; the ACTUAL routing targets
	# (claude-sonnet-5 / kimi-k2.6) are supplied separately via
	# start-routellm.sh's --strong-model/--weak-model CLI flags to Controller.
	cat >"$ROUTELLM_CFG" <<-'ROUTELLM_EOF'
		bert:
		  checkpoint_path: routellm/bert_gpt4_augmented
	ROUTELLM_EOF
	log_verbose "RouteLLM config written to $ROUTELLM_CFG"
fi

# ── 3. lls/* llama-server entries from LM Studio GGUF models ─────────────────
LLS_PRESETS="$HOME/.config/litellm/llama-presets.ini"
LLS_PORT="${LLS_PORT:-8081}"
LLS_CTX=100000
LMS_CACHE="$HOME/.cache/lm-studio/models"
mkdir -p "$(dirname "$LLS_PRESETS")"

if ! command -v lms >/dev/null 2>&1; then
	log_warning "lms CLI not found — skipping llama-server setup (install LM Studio)"
else
	_lms_json=$(lms ls --json 2>/dev/null | jq '[.[] | select(.type=="llm" and .format=="gguf")]')
	_lls_fallback_models=()
	_lls_first_model=""

	while IFS=$'\t' read -r model_key _ _ path; do
		_gguf_file=$(find "$LMS_CACHE" -name "*.gguf" -path "*${path}*" 2>/dev/null | head -1)
		[[ -z "$_gguf_file" ]] && {
			log_warning "lls: no GGUF for $model_key — skipping"
			continue
		}
		_gguf_basename=$(basename "$_gguf_file" .gguf)

		if ! grep -qF "[$_gguf_basename]" "$LLS_PRESETS" 2>/dev/null; then
			cat >>"$LLS_PRESETS" <<-EOF

				[$_gguf_basename]
				model = $_gguf_file
				ctx-size = $LLS_CTX
				flash-attn = on
				cache-type-k = q8_0
				cache-type-v = q8_0
			EOF
		fi

		_lls_name="lls/${model_key}"
		_entry='{"model_name":"'"$_lls_name"'","litellm_params":{"model":"openai/'"$_gguf_basename"'","api_base":"http://localhost:'"$LLS_PORT"'/v1","api_key":"none","extra_body":{"cache_prompt":true}}}'
		config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_entry"
		_lls_fallback_models+=("$_lls_name")
		[[ -z "$_lls_first_model" ]] && _lls_first_model="$_gguf_basename"
	done < <(echo "$_lms_json" | jq -r '.[] | [.modelKey, .selectedVariant, .quantization.name, .path] | @tsv')

	if [[ -n "$_lls_first_model" ]]; then
		_auto_entry='{"model_name":"lls/auto","litellm_params":{"model":"openai/'"$_lls_first_model"'","api_base":"http://localhost:'"$LLS_PORT"'/v1","api_key":"none","extra_body":{"cache_prompt":true}}}'
		config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_auto_entry"
	fi

	config_set_yaml "$LITELLM_CFG" '.router_settings.routing_strategy' '"simple-shuffle"'
	if [[ "$(yq '.router_settings.fallbacks' "$LITELLM_CFG")" == "null" ]] &&
		[[ ${#_lls_fallback_models[@]} -gt 0 ]]; then
		_fallback_json=$(printf '%s\n' "${_lls_fallback_models[@]}" | jq -R . | jq -sc '{"lls/auto": .}' | jq -c '[.]')
		yq -i '.router_settings.fallbacks = '"$_fallback_json" "$LITELLM_CFG"
	fi
fi
log_verbose "litellm_config.yaml written to $LITELLM_CFG"

# ── 4. Ensure PostgreSQL DB exists (needed for spend tracking + Prisma) ──────
# Idempotent: skip if DB already exists.
if command -v psql >/dev/null 2>&1; then
	_pg_timeout=15
	until pg_isready -q 2>/dev/null || [[ _pg_timeout -le 0 ]]; do
		brew services start postgresql@17 2>/dev/null || brew services start postgresql 2>/dev/null || true
		sleep 1
		((_pg_timeout--))
	done
	if pg_isready -q 2>/dev/null; then
		if psql -lqt 2>/dev/null | grep -q "^\s*${LITELLM_DB}\s*|"; then
			log_verbose "PostgreSQL DB '$LITELLM_DB' already exists"
		else
			if createdb "$LITELLM_DB" 2>/dev/null; then
				log_verbose "Created PostgreSQL DB '$LITELLM_DB'"
			else
				log_warning "createdb $LITELLM_DB failed — spend tracking will be disabled"
			fi
		fi
	else
		log_warning "PostgreSQL not running — skipping DB creation (spend tracking disabled)"
	fi
else
	log_warning "psql not found — skipping DB creation (install postgresql via brew)"
fi

# ── 5. Install litellm via brew + Prisma db push (stamped) ───────────────────
# r-cto-dev104 Law VII: litellm is installed from the tne-ai/tne-tap Homebrew
# formula, never pipx (a pipx litellm on a newer Python shadowed the brew binary
# and broke the proxy). The formula installs litellm[proxy] + prisma + mlflow
# into its own libexec venv and runs `prisma generate` in post_install, so we
# only need `prisma db push` here to create the spend-tracking DB schema.
if ! command -v brew >/dev/null 2>&1; then
	log_warning "brew not found — cannot install litellm (install Homebrew first)"
else
	brew tap tne-ai/tne-tap git@github.com:tne-ai/homebrew-tne-tap 2>/dev/null || true
	brew trust tne-ai/tne-tap 2>/dev/null || true
	if ! brew list --formula 2>/dev/null | grep -qx litellm; then
		log_verbose "installing litellm via brew (tne-ai/tne-tap)"
		brew install tne-ai/tne-tap/litellm || log_warning "litellm brew install failed"
	fi
fi

# WHY the brew venv: litellm uses Prisma Client Python inside its brew libexec
# venv. Always use that venv's prisma — never a system/pipx one.
_litellm_cellar="$(brew --cellar litellm 2>/dev/null)/$(brew list --versions litellm 2>/dev/null | awk '{print $2}')"
_venv="$_litellm_cellar/libexec/venv"
if [[ -x "$_venv/bin/prisma" ]]; then
	_schema=$(echo "$_venv"/lib/python*/site-packages/litellm/proxy/schema.prisma)
	if [[ -f "$_schema" ]]; then
		_schema_hash=$(md5 -q "$_schema" 2>/dev/null || md5sum "$_schema" 2>/dev/null | awk '{print $1}')
		if [[ "$(cat "$PRISMA_STAMP" 2>/dev/null)" != "$_schema_hash" ]]; then
			log_verbose "prisma db push (schema changed or first run)"
			# generate is done by the formula post_install; ensure it, then push the DB.
			PATH="$_venv/bin:$PATH" "$_venv/bin/python" -m prisma generate --schema "$_schema" || true
			DATABASE_URL="${DATABASE_URL:-postgresql://$USER@localhost/$LITELLM_DB}" \
				PATH="$_venv/bin:$PATH" "$_venv/bin/prisma" db push --schema "$_schema" --accept-data-loss
			mkdir -p "$(dirname "$PRISMA_STAMP")" && echo "$_schema_hash" >"$PRISMA_STAMP"
			log_verbose "Prisma stamp updated"
		else
			log_verbose "Prisma schema unchanged — skipping"
		fi
	else
		log_warning "Prisma schema not found in brew venv — litellm may not be installed"
	fi
else
	log_warning "litellm brew venv prisma not found — skipping Prisma DB setup"
fi

# ── 5b. Write start-litellm.sh from api-keys.yaml (single source of truth) ──────
# r-coo92: op inject inline — op:// URIs live in versioned script, not on-disk env file.
API_KEYS_YAML="${API_KEYS_YAML:-${WS_DIR:-$HOME/ws}/git/src/lib/api-keys.yaml}"
LITELLM_START="${SCRIPT_DIR}/start-litellm.sh"
if [[ -f "$API_KEYS_YAML" ]] && command -v yq >/dev/null 2>&1; then
	_inject_block=$(yq 'to_entries | .[] | select(.value.litellm == true and .value.disabled != true) |
		"export " + .key + "=\"op://" + (.value.op_vault // "DevOps") + "/" + .value.op_item + "/" + (.value.op_field // "api key") + "\""
		' "$API_KEYS_YAML" 2>/dev/null)
	_port="${LITELLM_PORT:-4000}"
	cat >"$LITELLM_START" <<-SCRIPT_EOF
		#!/usr/bin/env bash
		# start-litellm.sh — start LiteLLM with secrets from 1Password
		# Auto-generated by install-litellm.sh from api-keys.yaml — re-run to refresh.
		# r-coo92: op inject for non-interactive services; op:// URIs are pointers, not secrets.
		set -euo pipefail
		LITELLM_PORT="\${LITELLM_PORT:-$_port}"
		LITELLM_CFG="\${LITELLM_CFG:-\$HOME/.config/litellm/config.yaml}"
		LOG="\${TNE_LOG_DIR:-\$HOME/ws/logs}/litellm.log"
		mkdir -p "\$(dirname "\$LOG")"
		eval "\$(printf '%s\n' '$_inject_block' | op inject)"
		exec litellm --config "\$LITELLM_CFG" --port "\$LITELLM_PORT" --host 127.0.0.1 >>"\$LOG" 2>&1
	SCRIPT_EOF
	chmod +x "$LITELLM_START"
	log_verbose "Generated $LITELLM_START"
else
	log_warning "api-keys.yaml or yq not found — start-litellm.sh not updated"
fi

# ── 6. Service lifecycle — foreground via start-ai.sh (r-cto-ops92 Pattern C) ─
# litellm is NOT a brew service: it needs interactive 1Password secrets a
# launchd agent cannot resolve at login. It runs foreground from start-ai.sh →
# start-litellm.sh, whose .envrc resolves op:// via op inject (r-cto-dev154).
LOG_DIR="${TNE_LOG_DIR:-${WS_DIR:-$HOME/ws}/logs}"
mkdir -p "$LOG_DIR"
log_verbose "litellm runs foreground — start with: bash start-ai.sh (or make ai)"

# ── 8. Post-install verification ──────────────────────────────────────────────
log_verbose "install-litellm.sh: running post-install checks"
_ok=true
_check_service() {
	local name=$1 port=$2 url=${3:-}
	if [[ -n "$url" ]]; then
		if curl -sf "$url" >/dev/null 2>&1; then
			log_verbose "✅ $name :$port — healthy"
		else
			log_warning "❌ $name :$port — not responding at $url"
			_ok=false
		fi
	elif nc -z localhost "$port" 2>/dev/null; then
		log_verbose "✅ $name :$port — reachable"
	else
		log_warning "❌ $name :$port — not reachable"
		_ok=false
	fi
}

_check_service "litellm" "${LITELLM_PORT:-4000}" "http://localhost:${LITELLM_PORT:-4000}/health/readiness"
_check_service "mlflow" "${MLFLOW_PORT:-5001}" "http://localhost:${MLFLOW_PORT:-5001}/health"
_check_service "postgres" "${POSTGRES_PORT:-5432}"
_check_service "redis" "${REDIS_PORT:-6379}"
_check_service "temporal" "${TEMPORAL_PORT:-7233}"

# DB connectivity check (spend tracking)
if pg_isready -q 2>/dev/null; then
	if psql -lqt 2>/dev/null | grep -q "^\s*${LITELLM_DB}\s*|"; then
		log_verbose "✅ postgres DB '$LITELLM_DB' — exists (spend tracking enabled)"
	else
		log_warning "❌ postgres DB '$LITELLM_DB' — missing (spend tracking disabled)"
		_ok=false
	fi
fi

if $_ok; then
	log_verbose "install-litellm.sh: all checks passed"
else
	log_warning "install-litellm.sh: some services not ready — run 'make ai' to start missing services"
fi

log_verbose "install-litellm.sh complete — config: $LITELLM_CFG, service: ai.tne.litellm"
