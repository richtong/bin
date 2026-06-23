#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Sync LiteLLM model_list with live provider catalogs.
##
## Owns everything that `make ai-sync` and `make ai-latest-models` do,
## extracted so both install-ai.sh and include.ai.mk can call it.
##
## Modes (default: sync):
##   sync   — query provider APIs, upsert new models into LITELLM_CFG (7-day cached)
##   list   — print models available from each provider and what is in LITELLM_CFG
##   force  — sync bypassing the 7-day cache (always queries live APIs)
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

MODE="${MODE:-sync}"                                              # sync | list | force
MODELS_EXCLUDE="${MODELS_EXCLUDE:-(?i)(llama|meta-llama|falcon)}" # regex — models matching this are never added
PROVIDERS="${PROVIDERS:-claude,codex,gemini,kimi,qwen,glm,sambanova}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
CLIPROXYAPI_PORT="${CLIPROXYAPI_PORT:-8317}"
TNE_REPO="${TNE_REPO:-${WS_DIR:-$HOME/ws}/git/src/sys/tne-plugins}"

OPTIND=1
while getopts "hdvflFs:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Sync LiteLLM model_list with live provider catalogs.
			usage: $SCRIPTNAME [ flags ]
			flags:
			       -h help
			       -d $($DEBUGGING && echo "no ")debugging
			       -v $($VERBOSE && echo "not ")verbose
			       -f $($FORCE && echo "do not ")force refresh (bypass 7-day cache)
			       -l list available models only (no config changes)
			       -s <providers>  comma-separated provider list (default: $PROVIDERS)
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
		FORCE=true
		MODE=force
		;;
	l)
		MODE=list
		;;
	s)
		PROVIDERS="$OPTARG"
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

LITELLM_CFG="${LITELLM_CFG:-$HOME/.config/litellm/config.yaml}"

if [[ ! -f "$LITELLM_CFG" ]]; then
	log_warning "LITELLM_CFG not found: $LITELLM_CFG — run litellm-install.sh first"
	exit 1
fi
if ! command -v yq >/dev/null 2>&1; then
	log_warning "yq not found — skipping model sync"
	exit 1
fi

# ── MODE=list / MODE=force ────────────────────────────────────────────────────
if [[ "$MODE" == "force" ]]; then
	AI_MODEL_CACHE_TTL_DAYS=0
	export AI_MODEL_CACHE_TTL_DAYS
	log_verbose "install-litellm-sync: forcing live provider queries (cache bypass)"
fi

# ── 1. Query provider APIs for latest model names (cached 7 days) ─────────────
log_verbose "install-litellm-sync: resolving provider model names"
ai_resolve_model_names

_QWEN="${AI_MODEL_DASHSCOPE_LATEST:-qwen-plus}"
_QWEN_FLASH="${AI_MODEL_DASHSCOPE_FLASH:-qwen-flash}"
_KIMI="${AI_MODEL_KIMI_LATEST:-kimi-k2.6}"
_GLM="${AI_MODEL_Z_AI_LATEST:-glm-4.7}"
_GLM_FLASH="${AI_MODEL_Z_AI_FLASH:-glm-4.5-flash}"
_MINIMAX="${AI_MODEL_MINIMAX_LATEST:-MiniMax-M2.7}"
_GEMINI="${AI_MODEL_GEMINI_LATEST:-gemini-2.5-flash}"

if [[ "$MODE" == "list" ]]; then
	echo "==> Provider model names (resolved)"
	echo "  qwen:    $_QWEN"
	echo "  kimi:    $_KIMI"
	echo "  glm:     $_GLM"
	echo "  minimax: $_MINIMAX"
	echo "  gemini:  $_GEMINI"
	echo ""

	echo "==> In $LITELLM_CFG"
	yq '.model_list[].model_name' "$LITELLM_CFG" 2>/dev/null |
		grep -v '^lms/' | grep -v '^lls/' | grep -v '^routellm' | sed 's/^/  /'
	echo ""

	echo "==> CLIProxyAPI :$CLIPROXYAPI_PORT (gemini/codex subscriptions)"
	if nc -z localhost "$CLIPROXYAPI_PORT" 2>/dev/null && [[ -n "${CLIPROXYAPI_KEY:-}" ]]; then
		curl -sf "http://localhost:$CLIPROXYAPI_PORT/v1/models" \
			-H "Authorization: Bearer ${CLIPROXYAPI_KEY}" |
			python3 -c 'import sys,json; [print("  ",m["id"]) for m in sorted(json.load(sys.stdin)["data"],key=lambda x:x["id"])]' \
				2>/dev/null || echo "  (query failed)"
	else
		echo "  (skipped — cliproxyapi not running or CLIPROXYAPI_KEY not set)"
	fi
	exit 0
fi

# ── 2. Upsert latest model names into litellm config ──────────────────────────
declare -A _LITELLM_PROVIDERS=(
	# Anthropic-compat alt: dashscope-intl.aliyuncs.com/apps/anthropic/v1
	[qwen]="{\"model_name\":\"${_QWEN,,}\",\"litellm_params\":{\"model\":\"anthropic/${_QWEN}\",\"api_base\":\"https://dashscope-intl.aliyuncs.com/apps/anthropic\",\"api_key\":\"os.environ/DASHSCOPE_API_KEY\"}}"
	["qwen-flash"]="{\"model_name\":\"qwen-flash\",\"litellm_params\":{\"model\":\"anthropic/qwen-flash\",\"api_base\":\"https://dashscope-intl.aliyuncs.com/apps/anthropic\",\"api_key\":\"os.environ/DASHSCOPE_API_KEY\"}}"
	[kimi]="{\"model_name\":\"${_KIMI,,}\",\"litellm_params\":{\"model\":\"anthropic/${_KIMI}\",\"api_base\":\"https://api.moonshot.ai/anthropic\",\"api_key\":\"os.environ/MOONSHOT_API_KEY\"}}"
	[glm]="{\"model_name\":\"${_GLM,,}\",\"litellm_params\":{\"model\":\"anthropic/${_GLM}\",\"api_base\":\"https://api.z.ai/api/anthropic\",\"api_key\":\"os.environ/Z_AI_PLAN_KEY\"}}"
	["glm-flash"]="{\"model_name\":\"glm-flash\",\"litellm_params\":{\"model\":\"anthropic/glm-4.5-flash\",\"api_base\":\"https://api.z.ai/api/anthropic\",\"api_key\":\"os.environ/Z_AI_PLAN_KEY\"}}"
	# Anthropic-compat: api.minimax.io/anthropic/v1/messages (M2.x models only)
	[minimax]="{\"model_name\":\"${_MINIMAX,,}\",\"litellm_params\":{\"model\":\"anthropic/${_MINIMAX}\",\"api_base\":\"https://api.minimax.io/anthropic\",\"api_key\":\"os.environ/MINIMAX_PLAN_KEY\"}}"
	[gemini]="{\"model_name\":\"${_GEMINI,,}\",\"litellm_params\":{\"model\":\"gemini/${_GEMINI}\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	[claude]='{"model_name":"claude-sonnet-4-6","litellm_params":{"model":"anthropic/claude-sonnet-4-6","api_key":"os.environ/ANTHROPIC_API_KEY"}}'
	[codex]='{"model_name":"gpt-5.5","litellm_params":{"model":"openai/gpt-5.5","api_base":"http://localhost:8317","api_key":"os.environ/CLIPROXYAPI_KEY"}}'
	[ollama]='{"model_name":"ollama-local","litellm_params":{"model":"ollama/devstral","api_base":"http://localhost:11434"}}'
	[sambanova]='{"model_name":"deepseek-v3","litellm_params":{"model":"sambanova/DeepSeek-V3-0324","api_key":"os.environ/SAMBANOVA_API_KEY"}}'
)

IFS=',' read -ra _PROVIDER_LIST <<<"$PROVIDERS"
for _p in "${_PROVIDER_LIST[@]}"; do
	_p="${_p// /}"
	if [[ -n "${_LITELLM_PROVIDERS[$_p]:-}" ]]; then
		config_upsert_yaml "$LITELLM_CFG" .model_list model_name "${_LITELLM_PROVIDERS[$_p]}"
		log_verbose "litellm_config.yaml: upserted provider $_p"
	fi
done

# ── 3. Sync CLIProxyAPI models (gemini/codex subscription plans) ──────────────
if nc -z localhost "$CLIPROXYAPI_PORT" 2>/dev/null && [[ -n "${CLIPROXYAPI_KEY:-}" ]]; then
	log_verbose "install-litellm-sync: syncing CLIProxyAPI :$CLIPROXYAPI_PORT"
	_resp=$(curl -s -w "\n%{http_code}" "http://localhost:$CLIPROXYAPI_PORT/v1/models" \
		-H "Authorization: Bearer $CLIPROXYAPI_KEY")
	_code=$(echo "$_resp" | tail -1)
	_body=$(echo "$_resp" | sed '$d')
	if [[ "$_code" == "200" ]]; then
		echo "$_body" | python3 -c "
import sys, json, subprocess, re
data = json.load(sys.stdin)
cfg = '${LITELLM_CFG}'
port = '${CLIPROXYAPI_PORT}'
exclude_pat = r'${MODELS_EXCLUDE}'
existing = set(subprocess.check_output(['yq', '.model_list[].model_name', cfg], text=True).split())
new = [m['id'] for m in sorted(data['data'], key=lambda x: x['id'])
       if m['id'] not in existing and not (exclude_pat and re.search(exclude_pat, m['id']))]
for mid in new:
    entry = json.dumps({'model_name': mid, 'litellm_params': {'model': 'openai/' + mid,
        'api_base': 'http://localhost:' + port, 'api_key': 'os.environ/CLIPROXYAPI_KEY'}})
    subprocess.run(['yq', '-i', '.model_list += [' + entry + ']', cfg])
print('  cliproxyapi: added ' + ', '.join(new) if new else '  cliproxyapi: already in sync')
" 2>/dev/null || log_warning "CLIProxyAPI sync python step failed"
	else
		log_warning "CLIProxyAPI returned HTTP $_code — skipping"
	fi
else
	log_verbose "CLIProxyAPI not running or key not set — skipping provider sync"
fi

log_verbose "install-litellm-sync: model sync complete"
echo "→ Restart LiteLLM to activate new entries: launchctl kickstart -k gui/\$(id -u)/ai.tne.litellm"
