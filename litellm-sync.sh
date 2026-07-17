#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Sync LiteLLM model_list with live provider catalogs.
##
## Called by start-ai.sh on every start (7-day cache makes it a no-op when fresh).
## Also callable directly: litellm-sync.sh [-f] [-l] [-s providers]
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

MODE="${MODE:-sync}"                                                     # sync | list | force
MODELS_EXCLUDE="${MODELS_EXCLUDE:-(?i)(llama|meta-llama|falcon|gemini)}" # regex — models matching this are never added via cliproxyapi (gemini: subscription ended 2026-06-18)
PROVIDERS="${PROVIDERS:-claude,codex,gemini,kimi,qwen,glm,deepseek,sambanova}"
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

# ── 1. Three-level model resolution ──────────────────────────────────────────
# Level 1 — pattern match against live /models endpoint.
# _discover_model URL KEY_VAR PATTERN — queries URL, greps by PATTERN, returns newest.
# Prints the model ID; returns 1 on any failure so callers can fall back silently.
_discover_model() {
	local url="$1" key_var="$2" pattern="$3"
	local key="${!key_var:-}"
	[[ -z "$key" ]] && return 1
	local id
	id=$(curl -sf --max-time 5 "$url" -H "Authorization: Bearer $key" |
		python3 -c "import sys,json; [print(m['id']) for m in json.load(sys.stdin).get('data',[])]" 2>/dev/null |
		grep -E "$pattern" | sort | tail -1) || return 1
	[[ -n "$id" ]] && echo "$id" || return 1
}

# Anthropic-compat variant: uses x-api-key header + models list from .models[] or .data[].
_discover_model_anthropic() {
	local url="$1" key_var="$2" pattern="$3"
	local key="${!key_var:-}"
	[[ -z "$key" ]] && return 1
	local id
	id=$(curl -sf --max-time 5 "$url" \
		-H "x-api-key: $key" \
		-H "anthropic-version: 2023-06-01" |
		python3 -c "import sys,json; d=json.load(sys.stdin); [print(m['id']) for m in d.get('models', d.get('data',[]))]" 2>/dev/null |
		grep -E "$pattern" | sort | tail -1) || return 1
	[[ -n "$id" ]] && echo "$id" || return 1
}

# General provider discovery loop: reads api-keys.yaml for entries with discover_all: true.
# Supports bearer | query | none auth. Upserts all discovered+filtered models into litellm config.
# Called as Section 5 after the hardcoded _LITELLM_PROVIDERS upsert — adds net-new models only.
_discover_all_providers() {
	local api_keys="${LIB_DIR:-$HOME/ws/git/src/lib}/api-keys.yaml"
	[[ ! -f "$api_keys" ]] && return

	local key_name
	while IFS= read -r key_name; do
		[[ -z "$key_name" || "$key_name" == "null" ]] && continue

		local discover_all
		discover_all=$(yq ".${key_name}.discover_all // false" "$api_keys" 2>/dev/null)
		[[ "$discover_all" != "true" ]] && continue

		local models_url auth optional_flag
		models_url=$(yq ".${key_name}.models_url // \"\"" "$api_keys" 2>/dev/null)
		[[ -z "$models_url" || "$models_url" == "null" ]] && continue
		auth=$(yq ".${key_name}.models_auth // \"bearer\"" "$api_keys" 2>/dev/null)
		optional_flag=$(yq ".${key_name}.optional // false" "$api_keys" 2>/dev/null)

		local key_val=""
		if [[ "$auth" != "none" ]]; then
			key_val="${!key_name:-}"
			if [[ -z "$key_val" ]]; then
				[[ "$optional_flag" == "true" ]] && continue
				log_warning "litellm-sync: $key_name not set — skipping discover_all"
				continue
			fi
		fi

		local model_ids=""
		if [[ "$auth" == "bearer" ]]; then
			model_ids=$(curl -sf --max-time 10 "$models_url" \
				-H "Authorization: Bearer $key_val" |
				python3 -c "import sys,json; d=json.load(sys.stdin); [print(m.get('id') or m.get('name','').replace('models/','')) for m in d.get('data',d.get('models',[]))]" 2>/dev/null) || true
		elif [[ "$auth" == "query" ]]; then
			local auth_param
			auth_param=$(yq ".${key_name}.models_auth_param // \"key\"" "$api_keys" 2>/dev/null)
			model_ids=$(curl -sf --max-time 10 "${models_url}?${auth_param}=${key_val}" |
				python3 -c "import sys,json; d=json.load(sys.stdin); [print(m.get('id') or m.get('name','').replace('models/','')) for m in d.get('data',d.get('models',[]))]" 2>/dev/null) || true
		elif [[ "$auth" == "none" ]]; then
			model_ids=$(curl -sf --max-time 5 "$models_url" |
				python3 -c "import sys,json; d=json.load(sys.stdin); [print(m.get('id') or m.get('name','').replace('models/','')) for m in d.get('data',d.get('models',[]))]" 2>/dev/null) || true
		fi

		if [[ -z "$model_ids" ]]; then
			[[ "$optional_flag" == "true" ]] && {
				log_verbose "litellm-sync: $key_name — not reachable, skipping"
				continue
			}
			log_warning "litellm-sync: $key_name discover_all failed"
			continue
		fi

		local litellm_prefix name_prefix litellm_base key_env pattern
		litellm_prefix=$(yq ".${key_name}.litellm_model_prefix // \"openai/\"" "$api_keys" 2>/dev/null)
		name_prefix=$(yq ".${key_name}.litellm_name_prefix // \"\"" "$api_keys" 2>/dev/null)
		litellm_base=$(yq ".${key_name}.litellm_base // \"\"" "$api_keys" 2>/dev/null)
		key_env=$(yq ".${key_name}.litellm_key_env // \"${key_name}\"" "$api_keys" 2>/dev/null)
		pattern=$(yq ".${key_name}.models_pattern // \"\"" "$api_keys" 2>/dev/null)

		local filtered_ids=""
		if [[ -n "$pattern" && "$pattern" != "null" ]]; then
			filtered_ids=$(echo "$model_ids" | grep -E "$pattern" || true)
		else
			filtered_ids="$model_ids"
		fi
		[[ -z "$filtered_ids" ]] && {
			log_verbose "litellm-sync: $key_name — no models matched pattern '$pattern'"
			continue
		}

		local count=0
		while IFS= read -r mid; do
			[[ -z "$mid" ]] && continue
			local params="{\"model\":\"${litellm_prefix}${mid}\""
			[[ -n "$litellm_base" && "$litellm_base" != "null" ]] && params+=",\"api_base\":\"${litellm_base}\""
			[[ "$auth" != "none" ]] && params+=",\"api_key\":\"os.environ/${key_env}\""
			params+="}"
			local entry="{\"model_name\":\"${name_prefix}${mid}\",\"litellm_params\":${params}}"
			config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$entry"
			count=$((count + 1))
		done <<<"$filtered_ids"

		log_verbose "litellm-sync: $key_name — upserted $count models"
	done < <(yq 'keys | .[]' "$api_keys" 2>/dev/null | grep -v "^#")
}

# Google Generative Language API variant: key-auth, returns .models[] not .data[].
_discover_gemini_models() {
	local key="${GEMINI_API_KEY:-${GOOGLE_API_KEY:-}}"
	[[ -z "$key" ]] && return 1
	curl -sf --max-time 10 \
		"https://generativelanguage.googleapis.com/v1beta/models?key=$key" |
		python3 -c "
import sys, json
data = json.load(sys.stdin)
for m in data.get('models', []):
    if 'generateContent' in m.get('supportedGenerationMethods', []):
        name = m['name'].replace('models/', '')
        print(name)
" 2>/dev/null | grep -E '^gemini-' | grep -v 'preview-tts\|image\|tts\|computer-use' | sort
}

# Level 2 — LLM judge: read llm.yaml to find cheapest available model, invoke it
# to classify the tier. Validates result against live model list.
_llm_judge_tier() {
	local key_name="$1" model_list="$2" tier="$3"
	local llm_yaml="${LIB_DIR:-$HOME/ws/git/src/lib}/llm.yaml"
	[[ ! -f "$llm_yaml" ]] && {
		log_verbose "litellm-sync: llm.yaml not found, skipping judge"
		return 1
	}

	# Find first cost-leader model in llm.yaml whose key is set
	local judge_model="" judge_kind="" judge_base="" judge_key_env=""
	while IFS= read -r mname; do
		local jkind jkenv
		jkind=$(yq ".models.\"${mname}\".route.kind" "$llm_yaml" 2>/dev/null)
		jkenv=$(yq ".models.\"${mname}\".route.auth_token_env" "$llm_yaml" 2>/dev/null)
		[[ "$jkenv" == "null" || -z "${!jkenv:-}" ]] && continue
		judge_model=$(yq ".models.\"${mname}\".route.model_id" "$llm_yaml" 2>/dev/null)
		judge_base=$(yq ".models.\"${mname}\".route.base_url" "$llm_yaml" 2>/dev/null)
		judge_kind="$jkind"
		judge_key_env="$jkenv"
		break
	done < <(yq '.models | to_entries | .[] | select(.value.tier == "cost-leader") | .key' "$llm_yaml" 2>/dev/null)

	[[ -z "$judge_model" || "$judge_model" == "null" ]] && {
		log_verbose "litellm-sync: no cost-leader judge available"
		return 1
	}
	log_verbose "litellm-sync: using judge $judge_model ($judge_kind) for $key_name.$tier"

	local prompt="Provider key: $key_name. Available model IDs (one per line): $model_list. Which model ID is the '$tier' tier? Reply with only the exact model ID, nothing else."
	local result=""

	if [[ "$judge_kind" == "native" ]]; then
		result=$(claude -p --model "$judge_model" "$prompt" 2>/dev/null | tr -d '[:space:]') || true
	elif [[ "$judge_kind" == "vendor_anthropic" ]]; then
		local key="${!judge_key_env}"
		local base="${judge_base%/messages}"
		result=$(curl -sf --max-time 15 "$base/messages" \
			-H "Content-Type: application/json" \
			-H "x-api-key: $key" \
			-H "anthropic-version: 2023-06-01" \
			-d "{\"model\":\"$judge_model\",\"max_tokens\":32,\"messages\":[{\"role\":\"user\",\"content\":\"$prompt\"}]}" |
			python3 -c "import sys,json; print(json.load(sys.stdin)['content'][0]['text'].strip())" 2>/dev/null) || true
	fi

	# Validate: result must be one of the listed model IDs
	if [[ -n "$result" ]] && echo "$model_list" | grep -qxF "$result"; then
		echo "$result"
		return 0
	fi
	return 1
}

# On judge success, update the default in api-keys.yaml so next run has a better seed.
_learn_default() {
	local api_keys="$1" key_name="$2" tier="$3" model_id="$4"
	yq -i ".${key_name}.tiers.${tier}.default = \"${model_id}\"" "$api_keys" 2>/dev/null || true
	log_verbose "litellm-sync: learned default $key_name.$tier=$model_id"
}

# Data-driven resolution loop: for each provider key in api-keys.yaml that has
# tiers defined, try pattern → judge → default for each tier.
_resolve_provider_tiers() {
	local api_keys="${LIB_DIR:-$HOME/ws/git/src/lib}/api-keys.yaml"
	[[ ! -f "$api_keys" ]] && {
		log_verbose "litellm-sync: api-keys.yaml not found, using env defaults"
		return
	}

	local key_name
	while IFS= read -r key_name; do
		local key_val="${!key_name:-}"
		[[ -z "$key_val" ]] && continue

		local models_url models_auth models_pattern
		models_url=$(yq ".${key_name}.models_url // \"\"" "$api_keys" 2>/dev/null)
		[[ -z "$models_url" || "$models_url" == "null" ]] && continue
		models_auth=$(yq ".${key_name}.models_auth // \"bearer\"" "$api_keys" 2>/dev/null)
		models_pattern=$(yq ".${key_name}.models_pattern // \"\"" "$api_keys" 2>/dev/null)

		# Fetch model list once per provider — auth header varies by provider
		local model_ids=""
		case "${models_auth}" in
		x-api-key)
			model_ids=$(curl -sf --max-time 5 "$models_url" -H "x-api-key: $key_val" |
				python3 -c "import sys,json; [print(m['id']) for m in json.load(sys.stdin).get('data',[])]" 2>/dev/null) || true
			;;
		query)
			local param
			param=$(yq ".${key_name}.models_auth_param // \"key\"" "$api_keys" 2>/dev/null)
			model_ids=$(curl -sf --max-time 5 "${models_url}?${param}=${key_val}" |
				python3 -c "import sys,json; [print(m['name'].split('/')[-1]) for m in json.load(sys.stdin).get('models',[])]" 2>/dev/null) || true
			;;
		*) # bearer (default)
			model_ids=$(curl -sf --max-time 5 "$models_url" -H "Authorization: Bearer $key_val" |
				python3 -c "import sys,json; [print(m['id']) for m in json.load(sys.stdin).get('data',[])]" 2>/dev/null) || true
			;;
		esac

		# Apply models_pattern filter if set
		if [[ -n "$model_ids" && -n "$models_pattern" && "$models_pattern" != "null" ]]; then
			model_ids=$(echo "$model_ids" | grep -E "$models_pattern" || true)
		fi

		# Collect all sibling tier keywords for empty-keyword (base) tier resolution
		local sibling_keywords=()
		local t kw
		while IFS= read -r t; do
			kw=$(yq ".${key_name}.tiers.${t}.keyword // \"\"" "$api_keys" 2>/dev/null)
			[[ -n "$kw" && "$kw" != "null" ]] && sibling_keywords+=("$kw")
		done < <(yq ".${key_name}.tiers | keys | .[]" "$api_keys" 2>/dev/null | grep -v "null")

		# Resolve each tier entry, then each attribute entry (same logic)
		_resolve_entries() {
			local section="$1" # "tiers.TIERNAME" or "attributes[N]"
			local alias def keyword
			alias=$(yq ".${key_name}.${section}.litellm_alias // \"\"" "$api_keys" 2>/dev/null)
			def=$(yq ".${key_name}.${section}.default // \"\"" "$api_keys" 2>/dev/null)
			keyword=$(yq ".${key_name}.${section}.keyword // \"\"" "$api_keys" 2>/dev/null)
			[[ -z "$alias" || "$alias" == "null" ]] && return

			local chosen="$def"
			local source="default"

			if [[ -n "$model_ids" ]]; then
				local candidates="$model_ids"
				if [[ -n "$keyword" && "$keyword" != "null" ]]; then
					# keyword filter: substring match (case-insensitive)
					candidates=$(echo "$model_ids" | grep -i "$keyword" || true)
				else
					# empty keyword = base/default model: exclude all sibling tier keywords
					for skw in "${sibling_keywords[@]}"; do
						candidates=$(echo "$candidates" | grep -iv "$skw" || true)
					done
				fi
				local matched
				matched=$(echo "$candidates" | sort | tail -1) || true
				if [[ -n "$matched" ]]; then
					chosen="$matched"
					source="keyword"
				elif [[ -n "$model_ids" ]]; then
					log_verbose "litellm-sync: keyword miss for $key_name ${section} — trying judge"
					local judged
					judged=$(_llm_judge_tier "$key_name" "$model_ids" "$alias") || true
					if [[ -n "$judged" ]]; then
						chosen="$judged"
						source="judge"
					fi
				fi
			fi

			log_verbose "litellm-sync: $alias=$chosen ($source)"
			local var_name
			var_name="_TIER_$(echo "$alias" | tr '[:lower:]-' '[:upper:]_')"
			printf -v "$var_name" '%s' "$chosen"
		}

		while IFS= read -r tier; do
			_resolve_entries "tiers.${tier}"
		done < <(yq ".${key_name}.tiers | keys | .[]" "$api_keys" 2>/dev/null | grep -v "null")

		local idx=0
		while IFS= read -r _; do
			_resolve_entries "attributes[${idx}]"
			((idx++)) || true
		done < <(yq ".${key_name}.attributes // [] | .[]" "$api_keys" 2>/dev/null | grep -v "^---")

		_apply_tier_fallback "$key_name" "$api_keys"
	done < <(yq 'keys | .[]' "$api_keys" 2>/dev/null | grep -v "^#")
}

# Nearest-available tier fallback (see api-keys.yaml header comment).
# Not every provider defines all four tiers (flash|std|pro|ultra). For any
# canonical tier a provider omits, walk DOWN toward flash for the nearest
# filled tier below; if none exists below, walk UP toward ultra instead.
# Synthesizes a `_TIER_<PREFIX>_<TIER>` var (alias pattern <prefix>-<tier>)
# so callers can look up any of the four tiers for any provider uniformly.
_apply_tier_fallback() {
	local key_name="$1" api_keys="$2"
	local order=(flash std pro ultra)

	local -a defined=()
	local prefix="" t alias
	for t in "${order[@]}"; do
		alias=$(yq ".${key_name}.tiers.${t}.litellm_alias // \"\"" "$api_keys" 2>/dev/null)
		if [[ -n "$alias" && "$alias" != "null" ]]; then
			defined+=("$t")
			[[ -z "$prefix" ]] && prefix="${alias%-*}"
		fi
	done
	[[ ${#defined[@]} -eq 0 || ${#defined[@]} -eq 4 ]] && return

	local i tier already nearest j nearest_alias nearest_var val fallback_var
	for i in "${!order[@]}"; do
		tier="${order[$i]}"
		already=$(yq ".${key_name}.tiers.${tier}.litellm_alias // \"\"" "$api_keys" 2>/dev/null)
		[[ -n "$already" && "$already" != "null" ]] && continue

		nearest=""
		for ((j = i - 1; j >= 0; j--)); do
			if [[ " ${defined[*]} " == *" ${order[$j]} "* ]]; then
				nearest="${order[$j]}"
				break
			fi
		done
		if [[ -z "$nearest" ]]; then
			for ((j = i + 1; j < 4; j++)); do
				if [[ " ${defined[*]} " == *" ${order[$j]} "* ]]; then
					nearest="${order[$j]}"
					break
				fi
			done
		fi
		[[ -z "$nearest" ]] && continue

		nearest_alias=$(yq ".${key_name}.tiers.${nearest}.litellm_alias // \"\"" "$api_keys" 2>/dev/null)
		nearest_var="_TIER_$(echo "$nearest_alias" | tr '[:lower:]-' '[:upper:]_')"
		val="${!nearest_var:-}"
		[[ -z "$val" ]] && continue

		fallback_var="_TIER_$(echo "${prefix}-${tier}" | tr '[:lower:]-' '[:upper:]_')"
		printf -v "$fallback_var" '%s' "$val"
		log_verbose "litellm-sync: tier fallback $key_name.$tier unfilled — using $nearest ($val) as ${prefix}-${tier}"
	done
}

log_verbose "litellm-sync: resolving provider model names"
ai_resolve_model_names

# Level 3 — versioned defaults (last resort; normally overridden by model-cache.env or live discovery)
# model-cache.env is written by this script on every successful run and sourced by litellm-install.sh
MODEL_CACHE="${MODEL_CACHE:-$HOME/.config/litellm/model-cache.env}"
# shellcheck disable=SC1090
[[ -f "$MODEL_CACHE" ]] && source "$MODEL_CACHE"

_QWEN="${AI_MODEL_DASHSCOPE_LATEST:-qwen3.6-plus}"
_QWEN_FLASH="${AI_MODEL_DASHSCOPE_FLASH:-qwen3.6-flash}"
_QWEN_MAX="${AI_MODEL_DASHSCOPE_MAX:-qwen3.7-max}"
_KIMI="${AI_MODEL_KIMI_LATEST:-kimi-k2.6}"
_GLM="${AI_MODEL_Z_AI_LATEST:-glm-5.2}"
_GLM_FLASH="${AI_MODEL_Z_AI_FLASH:-}" # empty: Z.ai has no flash tier; only write entry if discovered
_MINIMAX="${AI_MODEL_MINIMAX_LATEST:-MiniMax-M3}"
_GEMINI="${AI_MODEL_GEMINI_LATEST:-gemini-2.5-flash}"

# Run data-driven tier resolution (populates _TIER_* vars from api-keys.yaml)
_resolve_provider_tiers

# Apply _TIER_* vars if set; fall back to pattern match then versioned defaults.
_QWEN_URL="https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1/models"
_KIMI_URL="https://api.moonshot.ai/v1/models"
_GLM_URL="https://api.z.ai/api/anthropic/v1/models" # Anthropic-compat endpoint; needs x-api-key
_MINIMAX_URL="https://api.minimax.io/v1/models"

if [[ -z "${_TIER_QWEN_PLUS:-}" ]]; then
	_m=$(_discover_model "$_QWEN_URL" ALIBABA_PLAN_KEY "^qwen[0-9].*-plus$") && _QWEN="$_m" && log_verbose "litellm-sync: qwen-plus=$_QWEN (pattern)"
else
	_QWEN="${_TIER_QWEN_PLUS}"
	log_verbose "litellm-sync: qwen-plus=$_QWEN (tier)"
fi
if [[ -z "${_TIER_QWEN_FLASH:-}" ]]; then
	_m=$(_discover_model "$_QWEN_URL" ALIBABA_PLAN_KEY "^qwen[0-9].*-flash$") && _QWEN_FLASH="$_m" && log_verbose "litellm-sync: qwen-flash=$_QWEN_FLASH (pattern)"
else
	_QWEN_FLASH="${_TIER_QWEN_FLASH}"
	log_verbose "litellm-sync: qwen-flash=$_QWEN_FLASH (tier)"
fi
if [[ -z "${_TIER_QWEN_MAX:-}" ]]; then
	_m=$(_discover_model "$_QWEN_URL" ALIBABA_PLAN_KEY "^qwen[0-9].*-max$") && _QWEN_MAX="$_m" && log_verbose "litellm-sync: qwen-max=$_QWEN_MAX (pattern)"
else
	_QWEN_MAX="${_TIER_QWEN_MAX}"
	log_verbose "litellm-sync: qwen-max=$_QWEN_MAX (tier)"
fi
if [[ -z "${_TIER_KIMI:-}" ]]; then
	_m=$(_discover_model "$_KIMI_URL" MOONSHOT_API_KEY "^kimi-k[0-9]") && _KIMI="$_m" && log_verbose "litellm-sync: kimi=$_KIMI (pattern)"
else
	_KIMI="${_TIER_KIMI}"
	log_verbose "litellm-sync: kimi=$_KIMI (tier)"
fi
if [[ -z "${_TIER_MINIMAX:-}" ]]; then
	_m=$(_discover_model "$_MINIMAX_URL" MINIMAX_PLAN_KEY "^MiniMax-M[0-9]") && _MINIMAX="$_m" && log_verbose "litellm-sync: minimax=$_MINIMAX (pattern)"
else
	_MINIMAX="${_TIER_MINIMAX}"
	log_verbose "litellm-sync: minimax=$_MINIMAX (tier)"
fi
# GLM uses Anthropic-compat /models endpoint (x-api-key header, not Bearer)
_m=$(_discover_model_anthropic "$_GLM_URL" Z_AI_PLAN_KEY "^glm-[0-9]+\.[0-9]+$") && _GLM="$_m" && log_verbose "litellm-sync: glm=$_GLM (pattern)"
_m=$(_discover_model_anthropic "$_GLM_URL" Z_AI_PLAN_KEY "^glm-[0-9].*-flash$") && _GLM_FLASH="$_m" && log_verbose "litellm-sync: glm-flash=$_GLM_FLASH (pattern)"

if [[ "$MODE" == "list" ]]; then
	echo "==> Provider model names (discovered or defaults)"
	echo "  qwen-plus:  $_QWEN"
	echo "  qwen-flash: $_QWEN_FLASH"
	echo "  qwen-max:   $_QWEN_MAX"
	echo "  kimi:       $_KIMI"
	echo "  glm:        $_GLM"
	echo "  glm-flash:  $_GLM_FLASH"
	echo "  minimax:    $_MINIMAX"
	echo "  gemini:     $_GEMINI"
	echo ""

	echo "==> In $LITELLM_CFG"
	yq '.model_list[].model_name' "$LITELLM_CFG" 2>/dev/null |
		grep -v '^lms/' | grep -v '^lls/' | grep -v '^routellm' | sed 's/^/  /'
	echo ""

	echo "==> CLIProxyAPI :$CLIPROXYAPI_PORT (codex subscription — gemini excluded post 2026-06-18)"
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

# ── 2a. Write model-cache.env — litellm-install.sh sources this so hardcoded
#        fallbacks are never stale in practice. Written on every sync run.
mkdir -p "$(dirname "$MODEL_CACHE")"
cat >"$MODEL_CACHE" <<EOF
# Auto-generated by litellm-sync.sh — do not edit by hand.
AI_MODEL_DASHSCOPE_LATEST=${_QWEN}
AI_MODEL_DASHSCOPE_FLASH=${_QWEN_FLASH}
AI_MODEL_DASHSCOPE_MAX=${_QWEN_MAX}
AI_MODEL_KIMI_LATEST=${_KIMI}
AI_MODEL_Z_AI_LATEST=${_GLM}
AI_MODEL_Z_AI_FLASH=${_GLM_FLASH}
AI_MODEL_MINIMAX_LATEST=${_MINIMAX}
AI_MODEL_GEMINI_LATEST=${_GEMINI}
EOF
log_verbose "litellm-sync: wrote $MODEL_CACHE"

# ── 2. Upsert latest model names into litellm config ──────────────────────────
# Use _TIER_* vars (from api-keys.yaml resolution) when set; fall back to
# the _QWEN/_KIMI/_MINIMAX vars already resolved above.
declare -A _LITELLM_PROVIDERS=(
	# Qwen: Alibaba MaaS Team Edition Token Plan — key and endpoint are coupled.
	[qwen]="{\"model_name\":\"qwen-plus\",\"litellm_params\":{\"model\":\"openai/${_TIER_QWEN_PLUS:-$_QWEN}\",\"api_base\":\"https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1\",\"api_key\":\"os.environ/ALIBABA_PLAN_KEY\"}}"
	["qwen-flash"]="{\"model_name\":\"qwen-flash\",\"litellm_params\":{\"model\":\"openai/${_TIER_QWEN_FLASH:-$_QWEN_FLASH}\",\"api_base\":\"https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1\",\"api_key\":\"os.environ/ALIBABA_PLAN_KEY\"}}"
	["qwen-max"]="{\"model_name\":\"qwen-max\",\"litellm_params\":{\"model\":\"openai/${_TIER_QWEN_MAX:-$_QWEN_MAX}\",\"api_base\":\"https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1\",\"api_key\":\"os.environ/ALIBABA_PLAN_KEY\"}}"
	[kimi]="{\"model_name\":\"${_TIER_KIMI:-${_KIMI,,}}\",\"litellm_params\":{\"model\":\"anthropic/${_TIER_KIMI:-$_KIMI}\",\"api_base\":\"https://api.moonshot.ai/anthropic\",\"api_key\":\"os.environ/MOONSHOT_API_KEY\"}}"
	[glm]="{\"model_name\":\"${_GLM,,}\",\"litellm_params\":{\"model\":\"anthropic/${_GLM}\",\"api_base\":\"https://api.z.ai/api/anthropic\",\"api_key\":\"os.environ/Z_AI_PLAN_KEY\"}}"
	[minimax]="{\"model_name\":\"${_TIER_MINIMAX:-${_MINIMAX,,}}\",\"litellm_params\":{\"model\":\"anthropic/${_TIER_MINIMAX:-$_MINIMAX}\",\"api_base\":\"https://api.minimax.io/anthropic\",\"api_key\":\"os.environ/MINIMAX_PLAN_KEY\"}}"
	# Gemini: direct API (subscription plan ended 2026-06-18; all models available via GEMINI_API_KEY)
	[gemini]="{\"model_name\":\"${_GEMINI,,}\",\"litellm_params\":{\"model\":\"gemini/${_GEMINI}\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	["gemini-flash-lite"]="{\"model_name\":\"gemini-2.5-flash-lite\",\"litellm_params\":{\"model\":\"gemini/gemini-2.5-flash-lite\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	["gemini-pro"]="{\"model_name\":\"gemini-2.5-pro\",\"litellm_params\":{\"model\":\"gemini/gemini-2.5-pro\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	["gemini-3-flash"]="{\"model_name\":\"gemini-3-flash-preview\",\"litellm_params\":{\"model\":\"gemini/gemini-3-flash-preview\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	# gemini-3-pro-preview deprecated by Google 2026 — omitted
	["gemini-3.1-flash-lite"]="{\"model_name\":\"gemini-3.1-flash-lite-preview\",\"litellm_params\":{\"model\":\"gemini/gemini-3.1-flash-lite-preview\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	["gemini-3.1-pro"]="{\"model_name\":\"gemini-3.1-pro\",\"litellm_params\":{\"model\":\"gemini/gemini-3.1-pro-preview\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	["gemini-3.1-pro-preview"]="{\"model_name\":\"gemini-3.1-pro-preview\",\"litellm_params\":{\"model\":\"gemini/gemini-3.1-pro-preview\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	[claude]='{"model_name":"claude-sonnet-4-6","litellm_params":{"model":"anthropic/claude-sonnet-4-6","api_key":"os.environ/CLAUDE_CODE_OAUTH_TOKEN"}}'
	[codex]='{"model_name":"gpt-5.5","litellm_params":{"model":"openai/gpt-5.5","api_base":"http://localhost:8317","api_key":"os.environ/CLIPROXYAPI_KEY"}}'
	[ollama]='{"model_name":"ollama-local","litellm_params":{"model":"ollama/devstral","api_base":"http://localhost:11434"}}'
	# DeepSeek: native Anthropic-compat API (PAYG, api.deepseek.com/anthropic). Separate from SambaNova.
	[deepseek]='{"model_name":"deepseek-v3","litellm_params":{"model":"anthropic/deepseek-chat","api_base":"https://api.deepseek.com/anthropic","api_key":"os.environ/DEEPSEEK_API_KEY"}}'
	# SambaNova: fast inference for open models — separate provider, not a DeepSeek alias
	[sambanova]='{"model_name":"sambanova-llama","litellm_params":{"model":"sambanova/Meta-Llama-3.3-70B-Instruct","api_key":"os.environ/SAMBANOVA_API_KEY"}}'
)
# Z.ai has no flash-tier models; only add glm-flash if discovery found one
[[ -n "$_GLM_FLASH" ]] && _LITELLM_PROVIDERS["glm-flash"]="{\"model_name\":\"glm-flash\",\"litellm_params\":{\"model\":\"anthropic/${_GLM_FLASH}\",\"api_base\":\"https://api.z.ai/api/anthropic\",\"api_key\":\"os.environ/Z_AI_PLAN_KEY\"}}"

IFS=',' read -ra _PROVIDER_LIST <<<"$PROVIDERS"
for _p in "${_PROVIDER_LIST[@]}"; do
	_p="${_p// /}"
	if [[ -n "${_LITELLM_PROVIDERS[$_p]:-}" ]]; then
		config_upsert_yaml "$LITELLM_CFG" .model_list model_name "${_LITELLM_PROVIDERS[$_p]}"
		log_verbose "litellm_config.yaml: upserted provider $_p"
	fi
done

# Prune stale versioned model entries from config.yaml.
# The upsert loop above only adds/updates — it never removes — so each sync can
# accumulate old entries whenever a discovered model_name changes (e.g. glm-5.1 →
# glm-5.2, kimi-k2.5 → kimi-k2.6).
#
# Strategy: for every entry we just upserted, derive a "namespace prefix" by
# stripping the trailing version segment (the last hyphen-delimited token that
# starts with a digit). Any config entry sharing that prefix but not in the
# current active set gets removed.
#
# Stable aliases (qwen-plus, qwen-flash, deepseek-v3, etc.) have no trailing
# version segment, so their prefix == full name and the filter is a no-op for them.
_active_names=()
for _p in "${_PROVIDER_LIST[@]}"; do
	_p="${_p// /}"
	[[ -z "${_LITELLM_PROVIDERS[$_p]:-}" ]] && continue
	_name=$(python3 -c "import sys,json; print(json.loads(sys.argv[1])['model_name'])" \
		"${_LITELLM_PROVIDERS[$_p]}" 2>/dev/null) || continue
	_active_names+=("$_name")
done
python3 - "$LITELLM_CFG" "${_active_names[@]}" <<'PYEOF'
import re, sys, yaml, pathlib

cfg_path = sys.argv[1]
active = sys.argv[2:]
active_set = set(active)


def versioned_prefix(name):
    """Strip trailing version segment(s) from a model_name.
    e.g. 'glm-5.2' → 'glm-', 'kimi-k2.6' → 'kimi-k', 'qwen-plus' → None (stable)
    A segment is 'versioned' when it starts with a digit or matches N.N."""
    parts = name.split("-")
    i = len(parts) - 1
    while i > 0 and re.match(r"^\d", parts[i]):
        i -= 1
    if i == len(parts) - 1:
        return None  # no version segment found — stable alias, skip
    return "-".join(parts[: i + 1]) + "-"


# Build prefix → active keep-set for every versioned model we manage
prune_map = {}
for name in active:
    pfx = versioned_prefix(name)
    if pfx:
        prune_map.setdefault(pfx, set()).add(name)

if not prune_map:
    sys.exit(0)

cfg = yaml.safe_load(pathlib.Path(cfg_path).read_text()) or {}
before = len(cfg.get("model_list", []))


def should_keep(m):
    name = str(m.get("model_name", ""))
    for prefix, keep_set in prune_map.items():
        if name.startswith(prefix):
            return name in keep_set
    return True


cfg["model_list"] = [m for m in cfg.get("model_list", []) if should_keep(m)]
after = len(cfg["model_list"])
if before != after:
    pathlib.Path(cfg_path).write_text(yaml.dump(cfg, default_flow_style=False, allow_unicode=True))
    print(f"litellm-sync: pruned {before - after} stale versioned entries", file=sys.stderr)
PYEOF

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

# ── 4. Sync Gemini models (Google AI Studio — GEMINI_API_KEY) ─────────────────
# Query generativelanguage.googleapis.com/v1beta/models for live model list.
# Adds gemini/ prefix for litellm routing. Fallback: keep existing config entries.
if [[ -n "${GEMINI_API_KEY:-${GOOGLE_API_KEY:-}}" ]]; then
	log_verbose "install-litellm-sync: syncing Gemini models from Google API"
	_gemini_models=$(_discover_gemini_models 2>/dev/null || true)
	if [[ -n "$_gemini_models" ]]; then
		echo "$_gemini_models" | python3 -c "
import sys, subprocess, json
cfg = '${LITELLM_CFG}'
existing = set(subprocess.check_output(['yq', '.model_list[].model_name', cfg], text=True).split())
new = [mid for mid in sys.stdin.read().splitlines() if mid and mid not in existing]
for mid in new:
    entry = json.dumps({'model_name': mid, 'litellm_params': {'model': 'gemini/' + mid, 'api_key': 'os.environ/GEMINI_API_KEY'}})
    subprocess.run(['yq', '-i', '.model_list += [' + entry + ']', cfg])
print('  gemini: added ' + ', '.join(new) if new else '  gemini: already in sync')
" 2>/dev/null || log_warning "Gemini sync python step failed"
	else
		log_verbose "Gemini API query failed — keeping existing config entries"
	fi
else
	log_verbose "GEMINI_API_KEY not set — skipping Gemini model sync"
fi

# ── 5. General provider discovery (driven by api-keys.yaml discover_all: true) ─
# Covers SambaNova, DeepSeek, LM Studio, Ollama and any future providers.
# Runs after Sections 2-4 so it only upserts net-new models not already in config.
_discover_all_providers

log_verbose "install-litellm-sync: model sync complete"
echo "→ Restart LiteLLM to activate new entries: launchctl kickstart -k gui/\$(id -u)/ai.tne.litellm"
