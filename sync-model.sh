#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Sync LiteLLM model_list with cloud provider catalogs AND local proxies
## (LM Studio, llama-server, and future local providers).
##
## Called by start-ai.sh on every start (7-day cache makes the cloud half a
## no-op when fresh; start-ai.sh passes -n so local downloads never run there).
## Also callable directly: sync-model.sh [-f] [-l] [-L] [-n] [-s providers]
##
## Modes (default: sync):
##   sync   — query provider APIs, upsert new models into LITELLM_CFG (7-day cached)
##   list   — print models available from each provider and what is in LITELLM_CFG
##   force  — sync bypassing the 7-day cache (always queries live APIs)
##
## Scope: by default this runs BOTH the cloud sync (section 1-5 below) AND the
## local-provider sync (LM Studio lms/*, llama-server lls/*). -L narrows scope
## to local providers only. Local providers are registered via small
## per-provider functions (_sync_local_lms, _sync_local_lls,
## _download_local_lms) called from a dispatch section near the bottom — add a
## new local provider (e.g. Ollama) by adding one more _sync_local_<name> /
## _download_local_<name> pair and a line in the dispatch section, not by
## rewriting this file.
##
## Local downloads (LM Studio model weights via `lms get`) run by default —
## pass -n/--no-download to only register what's already present without
## pulling new weights. This folds in install-lmstudio-model.sh's original
## tiered catalog + `lms load --estimate-only` hardware-fit check, extended
## one level further: model SELECTION is now a live catalog lookup too (see
## _download_local_lms below for why we don't hand-maintain exact model+quant
## keys — the same "never drifts stale" rationale as the --estimate-only fit
## check, just applied to picking the model, not just judging whether it fits).
##
## Default local family autodiscovery is curated to MODEL_FAMILIES_CANONICAL
## (qwen, gemma, nvidia/nemotron) — see that array near the top of the script for the single
## source of truth (also referenced/aligned with the cloud-provider PROVIDERS
## list where family identity overlaps, e.g. qwen). gpt-oss was removed.
## `lms get <term> -y` is NOT forced to --mlx by default: it already picks
## the best-fit variant for this machine's hardware (PREFER_MLX/-g forces
## MLX if you want it). Downloads respect DISK_FREE_MIN_GB (default 20GB) —
## the loop stops once free space would drop below that floor, independent
## of the DISK_MAX %-used ceiling. When a family resolves to a newer model
## than what's on disk, the superseded version is evicted automatically
## unless KEEP_OLD_VERSIONS/-k is set (lms has no CLI delete verb, so
## eviction means unload — see _lms_evict_superseded).
##
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
if ((BASH_VERSINFO[0] < 5)); then
	echo "$SCRIPTNAME: requires bash 5.0+ (found ${BASH_VERSION}) — macOS system /bin/bash is 3.2; install via 'brew install bash'" >&2
	exit 1
fi
# Real script location — deliberately NOT $SCRIPT_DIR below: tests override
# SCRIPT_DIR to a fixture dir with a stub include.sh, but lib/lib-network.sh
# always ships alongside this file, so resolve it from BASH_SOURCE directly.
_REAL_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/lib-network.sh
source "$_REAL_SCRIPT_DIR/lib/lib-network.sh"
SCRIPT_DIR=${SCRIPT_DIR:=$_REAL_SCRIPT_DIR}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
# LM Studio's server requires a Bearer token (any non-empty string — not
# validated); default it here so discover_all's bearer-auth curl succeeds
# even when this script runs standalone, outside start-litellm.sh's export.
export LM_STUDIO_API_TOKEN="${LM_STUDIO_API_TOKEN:-lm-studio}"
export FLAGS="${FLAGS:-""}"

MODE="${MODE:-sync}"                                                     # sync | list | force
MODELS_EXCLUDE="${MODELS_EXCLUDE:-(?i)(llama|meta-llama|falcon|gemini)}" # regex — models matching this are never added via cliproxyapi (gemini: subscription ended 2026-06-18)
PROVIDERS="${PROVIDERS:-claude-haiku,claude-sonnet,claude-opus,claude-fable,gemini,kimi,qwen,glm,deepseek,sambanova,nemotron-flash,nemotron-pro,nemotron-ultra}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
CLIPROXYAPI_PORT="${CLIPROXYAPI_PORT:-8317}"
LMS_PORT="${LMS_PORT:-1234}"
TNE_LOG_DIR="${TNE_LOG_DIR:-${WS_DIR:-$HOME/ws}/logs}"
START_CLIPROXYAPI="${START_CLIPROXYAPI:-$SCRIPT_DIR/start-cliproxyapi.sh}"
START_LMS_SERVER="${START_LMS_SERVER:-$SCRIPT_DIR/start-lms-server.sh}"
# Ollama discovery is opt-in: unlike LM Studio/CLIProxyAPI, sync-model.sh has
# no start-ollama.sh to self-start it, and it's not part of the default
# backend set — probing it every run just adds a dead "not reachable" log
# line for anyone who doesn't run it. Set OLLAMA_ENABLED=true to opt back in.
OLLAMA_ENABLED="${OLLAMA_ENABLED:-false}"
TNE_REPO="${TNE_REPO:-${WS_DIR:-$HOME/ws}/git/src/sys/tne-plugins}"
MODEL_TIERS_FILE="${MODEL_TIERS_FILE:-$SCRIPT_DIR/model-tiers.yaml}" # p-cto5 benchmark hints — see file header
MODEL_TIERS_HINT_TTL_DAYS="${MODEL_TIERS_HINT_TTL_DAYS:-45}"         # stale hints are ignored, not just deprioritized

# ── local-provider scope + download flags (new in sync-model.sh) ──────────────
LOCAL_ONLY="${LOCAL_ONLY:-false}"         # -L: skip cloud sync, run local providers only
DOWNLOAD="${DOWNLOAD:-true}"              # -n: register already-downloaded local models only
DOWNLOAD_FORCE="${DOWNLOAD_FORCE:-false}" # -F: force local download even over DISK_MAX/DISK_FREE_MIN_GB (was install-lmstudio-model.sh's -f)
DISK_MAX="${DISK_MAX:-80}"
DISK_FREE_MIN_GB="${DISK_FREE_MIN_GB:-20}"         # minimum free disk space (GB) to always leave free; local downloads stop once free space would drop below this (separate from the DISK_MAX %-used ceiling above), -F overrides
EVICT_TO_FREE_SPACE="${EVICT_TO_FREE_SPACE:-true}" # -e: proactively evict (unload) models to try to clear DISK_MAX/DISK_FREE_MIN_GB before skipping a download outright (default on; see _lms_free_space_for_download)
DELETE_MODEL_FILES="${DELETE_MODEL_FILES:-true}"   # -D: actually rm -rf an evicted/removed model's on-disk weights (lms unload only unloads, it never frees disk — see _lms_delete_from_disk); default on, -D falls back to unload-only
SHOW_SIZE="${SHOW_SIZE:-true}"
REMOVE_OBSOLETE_AND_OLD="${REMOVE_OBSOLETE_AND_OLD:-true}"
AUTOMATIC_BY_MEMORY="${AUTOMATIC_BY_MEMORY:-true}"
MEMORY_RESERVED="${MEMORY_RESERVED:-0}"
PREFER_MLX="${PREFER_MLX:-false}"               # force MLX (Apple Silicon native) over `lms get`'s own hardware-based preselection; -g flips on. Default off: `lms get <term> -y` already picks the best variant for this machine.
KEEP_OLD_VERSIONS="${KEEP_OLD_VERSIONS:-false}" # -k: keep superseded family model versions instead of evicting them once a newer resolved download for that family fits
ACTION="${ACTION:-get}"                         # get downloads+verifies fit; rm unloads (lms has no disk-delete verb)
LMS_MODELS_DIR="${LMS_MODELS_DIR:-"$HOME/.cache/lm-studio/models"}"
LM_STUDIO_API_BASE="${LM_STUDIO_API_BASE:-"http://localhost:1234/v1"}"

# ── canonical model-family list — single source of truth for "the base
# families we always want the latest of". Used directly by the LM Studio
# local-autodiscovery download step (_lms_download_families/_lms_resolve_family
# below). The cloud-provider sync path (_sync_cloud_providers) resolves tiers
# per PROVIDERS via API-driven tier resolution (_resolve_provider_tiers), a
# different mechanism (live API tier lookup vs. catalog-search term), but
# shares family identity with this list for the providers that overlap
# (qwen). Do not hand-add a second "families we care about" list elsewhere —
# extend PROVIDERS/api-keys.yaml for cloud tiering and
# MODEL_FAMILIES_CANONICAL/MODEL_FAMILIES_EXTENDED here for local weight
# autodiscovery.
MODEL_FAMILIES_CANONICAL=(
	qwen            # qwen/qwen3.6-* / qwen3-coder-* family — also a cloud provider (PROVIDERS)
	gemma           # google/gemma-* family — confirmed live: "gemma" ranks google/gemma-4-12b-qat, -26b-a4b-qat, etc.
	nvidia/nemotron # nvidia/nemotron-* family (qualified: bare "nemotron" is more ambiguous) — confirmed live
)
# Extended/optional families — not downloaded by default (curated down to
# just qwen+gemma+nemotron to bound default disk usage; see DISK_FREE_MIN_GB above).
# Opt back into the broader set with:
#   MODEL_FAMILIES="${MODEL_FAMILIES_CANONICAL[*]} ${MODEL_FAMILIES_EXTENDED[*]}"
# shellcheck disable=SC2034 # documented opt-in reference, not used directly — see MODEL_FAMILIES override above
MODEL_FAMILIES_EXTENDED=(
	glm     # zai-org/glm-* family — also a cloud provider (PROVIDERS)
	minimax # minimax/* family — also a cloud provider (PROVIDERS)
)
# NOTE: gpt-oss/openai/gpt-oss intentionally dropped — no longer autodiscovered.

# INCLUDE_LOCAL_LMS: master on/off for the LM Studio family-autodiscovery
# download step. The old -0..-5 size-tier flags are gone: they gated which
# hand-maintained exact-model-key tier arrays to include, but with family-term
# autodiscovery (see MODEL_FAMILIES below) the actual model size isn't known
# until `lms get <term> -y` resolves it live against the catalog, so a
# pre-download size filter is no longer meaningful — the post-download
# `lms load --estimate-only` fit-check (_lms_fits) is now the sole, authoritative
# size/fit gate, same as the script's existing philosophy for judging fit.
INCLUDE_LOCAL_LMS="${INCLUDE_LOCAL_LMS:-true}"

OPTIND=1
while getopts "hdvfFlLs:nagzrx:u0keD" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Sync LiteLLM model_list with cloud provider catalogs and local proxies.
			usage: $SCRIPTNAME [ flags ]
			flags:
			       -h help
			       -d $($DEBUGGING && echo "no ")debugging
			       -v $($VERBOSE && echo "not ")verbose
			       -f $($FORCE && echo "do not ")force refresh (bypass 7-day cloud cache)
			       -l list available models only (no config changes)
			       -s <providers>  comma-separated cloud provider list (default: $PROVIDERS)

			       local-provider scope + download (LM Studio / llama-server)
			       -L $($LOCAL_ONLY && echo "do not ")restrict to local providers only (skip cloud sync)
			       -n $($DOWNLOAD && echo "do not " || echo "")download local model weights (default: download)
			       -F $($DOWNLOAD_FORCE && echo "do not ")force local download even over DISK_MAX=$DISK_MAX% or DISK_FREE_MIN_GB=${DISK_FREE_MIN_GB}GB
			       -a $($AUTOMATIC_BY_MEMORY && echo "do not ")skip all local families when system memory is too small (<8GB)
			       -g $($PREFER_MLX && echo "do not " || echo "")force MLX format instead of \`lms get\`'s own hardware-based
			          preselection (default: off — let lms pick the best variant for this machine)
			       -z $($SHOW_SIZE && echo "do not ")show size of local models after sync
			       -r $($REMOVE_OBSOLETE_AND_OLD && echo "do not ")unload obsolete local models (lms cannot delete from disk)
			       -x <dir> LM Studio model cache dir (info only; default: $LMS_MODELS_DIR)
			       -u toggle local download action get/rm (default: $ACTION)
			       -0 $($INCLUDE_LOCAL_LMS && echo "do not ")include LM Studio family-autodiscovery models at all
			          (size tiering removed: model size is only known after \`lms get <family> -y\`
			          resolves live against the catalog, so \`lms load --estimate-only\` per family
			          is now the sole fit gate — see MODEL_FAMILIES_CANONICAL / _download_local_lms)
			       -k $($KEEP_OLD_VERSIONS && echo "do not " || echo "")keep superseded family model versions instead of
			          evicting them once a newer resolved download for that family fits (default: evict old
			          versions; lms has no CLI delete verb, so eviction means unload — see _lms_evict_superseded)

			       families autodiscovered by default (MODEL_FAMILIES_CANONICAL): ${MODEL_FAMILIES_CANONICAL[*]}
			       DISK_FREE_MIN_GB=$DISK_FREE_MIN_GB minimum free disk space (GB) always left free; the
			          autodiscovery download loop checks this before each download and skips/stops once
			          crossed (separate from the DISK_MAX=$DISK_MAX% used-ceiling above)
			       -e $($EVICT_TO_FREE_SPACE && echo "do not " || echo "")proactively evict models to try to
			          clear DISK_MAX/DISK_FREE_MIN_GB before skipping a download (default: evict; -e disables,
			          restoring old skip-only behavior — see _lms_free_space_for_download)
			       -D $($DELETE_MODEL_FILES && echo "do not " || echo "")actually delete an evicted/removed
			          model's weights from disk after unloading (default: delete; lms unload alone never
			          frees disk space — see _lms_delete_from_disk; -D falls back to unload-only)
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
	F)
		DOWNLOAD_FORCE="$($DOWNLOAD_FORCE && echo false || echo true)"
		;;
	l)
		MODE=list
		;;
	L)
		LOCAL_ONLY="$($LOCAL_ONLY && echo false || echo true)"
		;;
	s)
		PROVIDERS="$OPTARG"
		;;
	n)
		DOWNLOAD="$($DOWNLOAD && echo false || echo true)"
		;;
	a)
		AUTOMATIC_BY_MEMORY="$($AUTOMATIC_BY_MEMORY && echo false || echo true)"
		;;
	g)
		PREFER_MLX="$($PREFER_MLX && echo false || echo true)"
		;;
	z)
		SHOW_SIZE="$($SHOW_SIZE && echo false || echo true)"
		;;
	r)
		REMOVE_OBSOLETE_AND_OLD="$($REMOVE_OBSOLETE_AND_OLD && echo false || echo true)"
		;;
	x)
		LMS_MODELS_DIR="$OPTARG"
		;;
	u)
		ACTION="$([[ $ACTION == get ]] && echo rm || echo get)"
		if [[ $ACTION == rm ]]; then
			echo "Unloading models you must specify the exact ones -a is off"
			AUTOMATIC_BY_MEMORY=false
		fi
		;;
	0)
		INCLUDE_LOCAL_LMS="$($INCLUDE_LOCAL_LMS && echo false || echo true)"
		;;
	k)
		KEEP_OLD_VERSIONS="$($KEEP_OLD_VERSIONS && echo false || echo true)"
		;;
	e)
		EVICT_TO_FREE_SPACE="$($EVICT_TO_FREE_SPACE && echo false || echo true)"
		;;
	D)
		DELETE_MODEL_FILES="$($DELETE_MODEL_FILES && echo false || echo true)"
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
	log_warning "LITELLM_CFG not found: $LITELLM_CFG — run install-litellm.sh first"
	exit 1
fi
if ! command -v yq >/dev/null 2>&1; then
	log_warning "yq not found — skipping model sync"
	exit 1
fi

# ── self-start local backends ──────────────────────────────────────────────
# sync-model.sh is runnable standalone (not only as a compass.sh sub-step),
# so it can't just assume cliproxyapi/lms-server are already up — it starts
# them itself, mirroring compass.sh's port_open-then-start-*.sh pattern, then
# gives each a few seconds to come up before the reachability probes below.
_ensure_backend_started() {
	local port="$1" start_script="$2" name="$3"
	port_open "$port" && return 0
	[[ -x "$start_script" ]] || return 1
	mkdir -p "$TNE_LOG_DIR"
	log_verbose "model-sync: $name not running — starting via $start_script"
	setsid bash -c "'$start_script' &>>'$TNE_LOG_DIR/$name.log'" &>/dev/null &
	local waited=0
	while ! port_open "$port" && ((waited < 15)); do
		sleep 1
		((waited++))
	done
	port_open "$port"
}

# ── Newest-candidate picker (r-cai-fleet120-no-tech-debt: replaces a
#    lexicographic `sort | tail -1`, which silently mis-picks the moment a
#    provider ships a two-digit minor version, e.g. "qwen3.10" < "qwen3.8"
#    as plain strings). Not using `sort -V` because macOS ships BSD sort,
#    which has no -V flag (that's GNU-only) — assuming it would work here
#    would break on every dev machine. Not using a semver library either:
#    provider model IDs aren't strict MAJOR.MINOR.PATCH (e.g.
#    "qwen3.8-a3b-instruct-2508", "gemini-2.5-flash-preview-09-2025"), so a
#    real semver parser would just fail to parse most of them. Instead,
#    extract every digit run per candidate and compare as a tuple of ints —
#    correct for the actual "pick the newest" question without requiring
#    the IDs to conform to any versioning spec.
_pick_newest() {
	python3 -c '
import sys, re

def version_key(line):
    return ([int(n) for n in re.findall(r"\d+", line)], line)

lines = [l for l in sys.stdin.read().splitlines() if l.strip()]
if lines:
    print(max(lines, key=version_key))
'
}

# ── Benchmark-informed tier hint lookup (model-tiers.yaml) ────────────────────
# Optional accelerant over the keyword/_pick_newest heuristic: if
# p-cto5-rank-ccr-models has recently benchmarked a provider+tier and the
# picked model is still live, prefer its judgment. Never a hard dependency —
# callers must still fall back to the heuristic on any miss (stale hint,
# provider/tier not covered, file absent, or the hinted model has since
# disappeared from the provider's live list).
_tier_hint() {
	local key_name="$1" tier="$2" model_ids="$3"
	[[ -f "$MODEL_TIERS_FILE" ]] || return 1

	local hinted benchmarked_at
	hinted=$(yq ".${key_name}.${tier}.model // \"\"" "$MODEL_TIERS_FILE" 2>/dev/null)
	[[ -z "$hinted" || "$hinted" == "null" ]] && return 1
	benchmarked_at=$(yq ".${key_name}.${tier}.benchmarked_at // \"\"" "$MODEL_TIERS_FILE" 2>/dev/null)

	# TTL check — a hint older than MODEL_TIERS_HINT_TTL_DAYS is ignored so a
	# p-cto5 run that never happens again doesn't pin a pick forever.
	if [[ -n "$benchmarked_at" && "$benchmarked_at" != "null" ]]; then
		local age_days
		age_days=$(python3 -c "
import sys
from datetime import date
try:
    y, m, d = (int(x) for x in '$benchmarked_at'.split('-'))
    print((date.today() - date(y, m, d)).days)
except Exception:
    print(999999)
" 2>/dev/null) || age_days=999999
		if ((age_days > MODEL_TIERS_HINT_TTL_DAYS)); then
			log_verbose "model-sync: $key_name.$tier hint stale (${age_days}d old) — ignoring"
			return 1
		fi
	fi

	# Liveness check — never trust a hint the provider no longer serves.
	if [[ -n "$model_ids" ]] && ! echo "$model_ids" | grep -qxF "$hinted"; then
		log_verbose "model-sync: $key_name.$tier hint '$hinted' no longer live — ignoring"
		return 1
	fi

	echo "$hinted"
}

# ── Cloud-provider sync (unchanged from litellm-sync.sh, wrapped in a function
#    so -L/--local can skip it entirely) ───────────────────────────────────────
_sync_cloud_providers() {

	# ── MODE=list / MODE=force ────────────────────────────────────────────────────
	if [[ "$MODE" == "force" ]]; then
		AI_MODEL_CACHE_TTL_DAYS=0
		export AI_MODEL_CACHE_TTL_DAYS
		log_verbose "model-sync: forcing live provider queries (cache bypass)"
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
			grep -E "$pattern" | _pick_newest) || return 1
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
			grep -E "$pattern" | _pick_newest) || return 1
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

			if [[ "$key_name" == "OLLAMA_BASE_URL" && "$OLLAMA_ENABLED" != "true" ]]; then
				log_verbose "model-sync: OLLAMA_BASE_URL — Ollama disabled by default, skipping (set OLLAMA_ENABLED=true to opt in)"
				continue
			fi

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
					log_warning "model-sync: $key_name not set — skipping discover_all"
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
					log_verbose "model-sync: $key_name — not reachable, skipping"
					continue
				}
				log_warning "model-sync: $key_name discover_all failed"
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
				log_verbose "model-sync: $key_name — no models matched pattern '$pattern'"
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

			log_verbose "model-sync: $key_name — upserted $count models"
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
			log_verbose "model-sync: llm.yaml not found, skipping judge"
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
			log_verbose "model-sync: no cost-leader judge available"
			return 1
		}
		log_verbose "model-sync: using judge $judge_model ($judge_kind) for $key_name.$tier"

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
		log_verbose "model-sync: learned default $key_name.$tier=$model_id"
	}

	# Data-driven resolution loop: for each provider key in api-keys.yaml that has
	# tiers defined, try pattern → judge → default for each tier.
	_resolve_provider_tiers() {
		local api_keys="${LIB_DIR:-$HOME/ws/git/src/lib}/api-keys.yaml"
		[[ ! -f "$api_keys" ]] && {
			log_verbose "model-sync: api-keys.yaml not found, using env defaults"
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

				# Benchmark hint (model-tiers.yaml) takes precedence over the
				# keyword/_pick_newest heuristic when fresh and still live —
				# only applies to canonical tiers (section="tiers.<name>"),
				# not attributes[N] entries, since model-tiers.yaml is keyed
				# by tier name.
				if [[ "$section" == tiers.* ]]; then
					local hint
					hint=$(_tier_hint "$key_name" "${section#tiers.}" "$model_ids") || true
					if [[ -n "$hint" ]]; then
						chosen="$hint"
						source="p-cto5-hint"
					fi
				fi

				if [[ "$source" != "p-cto5-hint" && -n "$model_ids" ]]; then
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
					# Always exclude ":<variant>" suffixed ids (":free", ":batch", etc).
					# ":free" models are subject to provider data-retention/training
					# policies that 404 under a restrictive account privacy setting;
					# ":batch" is an async-only endpoint unusable for sync chat calls.
					# _pick_newest below would otherwise prefer these, since their
					# numeric digit runs can outrank the bare model id's.
					candidates=$(echo "$candidates" | grep -v ':[a-z]*$' || true)
					local matched
					matched=$(echo "$candidates" | _pick_newest) || true
					if [[ -n "$matched" ]]; then
						chosen="$matched"
						source="keyword"
					elif [[ -n "$model_ids" ]]; then
						log_verbose "model-sync: keyword miss for $key_name ${section} — trying judge"
						local judged
						judged=$(_llm_judge_tier "$key_name" "$model_ids" "$alias") || true
						if [[ -n "$judged" ]]; then
							chosen="$judged"
							source="judge"
						fi
					fi
				fi

				log_verbose "model-sync: $alias=$chosen ($source)"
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
			log_verbose "model-sync: tier fallback $key_name.$tier unfilled — using $nearest ($val) as ${prefix}-${tier}"
		done
	}

	log_verbose "model-sync: resolving provider model names"
	ai_resolve_model_names

	# Level 3 — versioned defaults (last resort; normally overridden by model-cache.env or live discovery)
	# model-cache.env is written by this script on every successful run and sourced by install-litellm.sh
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
		_m=$(_discover_model "$_QWEN_URL" ALIBABA_PLAN_KEY "^qwen[0-9].*-plus$") && _QWEN="$_m" && log_verbose "model-sync: qwen-plus=$_QWEN (pattern)"
	else
		_QWEN="${_TIER_QWEN_PLUS}"
		log_verbose "model-sync: qwen-plus=$_QWEN (tier)"
	fi
	if [[ -z "${_TIER_QWEN_FLASH:-}" ]]; then
		_m=$(_discover_model "$_QWEN_URL" ALIBABA_PLAN_KEY "^qwen[0-9].*-flash$") && _QWEN_FLASH="$_m" && log_verbose "model-sync: qwen-flash=$_QWEN_FLASH (pattern)"
	else
		_QWEN_FLASH="${_TIER_QWEN_FLASH}"
		log_verbose "model-sync: qwen-flash=$_QWEN_FLASH (tier)"
	fi
	if [[ -z "${_TIER_QWEN_MAX:-}" ]]; then
		_m=$(_discover_model "$_QWEN_URL" ALIBABA_PLAN_KEY "^qwen[0-9].*-max$") && _QWEN_MAX="$_m" && log_verbose "model-sync: qwen-max=$_QWEN_MAX (pattern)"
	else
		_QWEN_MAX="${_TIER_QWEN_MAX}"
		log_verbose "model-sync: qwen-max=$_QWEN_MAX (tier)"
	fi
	if [[ -z "${_TIER_KIMI:-}" ]]; then
		_m=$(_discover_model "$_KIMI_URL" MOONSHOT_API_KEY "^kimi-k[0-9]") && _KIMI="$_m" && log_verbose "model-sync: kimi=$_KIMI (pattern)"
	else
		_KIMI="${_TIER_KIMI}"
		log_verbose "model-sync: kimi=$_KIMI (tier)"
	fi
	if [[ -z "${_TIER_MINIMAX:-}" ]]; then
		_m=$(_discover_model "$_MINIMAX_URL" MINIMAX_PLAN_KEY "^MiniMax-M[0-9]") && _MINIMAX="$_m" && log_verbose "model-sync: minimax=$_MINIMAX (pattern)"
	else
		_MINIMAX="${_TIER_MINIMAX}"
		log_verbose "model-sync: minimax=$_MINIMAX (tier)"
	fi
	# GLM uses Anthropic-compat /models endpoint (x-api-key header, not Bearer)
	_m=$(_discover_model_anthropic "$_GLM_URL" Z_AI_PLAN_KEY "^glm-[0-9]+\.[0-9]+$") && _GLM="$_m" && log_verbose "model-sync: glm=$_GLM (pattern)"
	_m=$(_discover_model_anthropic "$_GLM_URL" Z_AI_PLAN_KEY "^glm-[0-9].*-flash$") && _GLM_FLASH="$_m" && log_verbose "model-sync: glm-flash=$_GLM_FLASH (pattern)"

	# SambaNova: fast-inference platform for open-weight models — its value is
	# speed, not a novel model. Runs last (after every other provider above has
	# resolved) and cross-references their picks: if SambaNova happens to serve
	# the same open-weight family another provider already selected as its
	# strongest model this run, route that family through SambaNova's faster
	# endpoint instead of picking from SambaNova's catalog in isolation.
	_SAMBANOVA_URL="https://api.sambanova.ai/v1/models"
	_SAMBANOVA="Meta-Llama-3.3-70B-Instruct" # last-resort static default
	# SambaNova's own API returns no created/date field (confirmed: sn_metadata
	# is always {}), and vendor version numbers aren't comparable across
	# families (MiniMax "M3" vs DeepSeek "V3.2" use unrelated schemes, so
	# _pick_newest's digit-tuple comparison is meaningless between them). So
	# "latest" here is tracked by OUR OWN observation history instead: the
	# first sync run that ever sees a given model id timestamps it in
	# MODEL_FIRST_SEEN, and later runs treat the most-recently-first-seen
	# candidate as the newest release.
	_MODEL_FIRST_SEEN="${MODEL_FIRST_SEEN:-$HOME/.config/litellm/model-first-seen.json}"
	if [[ -n "${SAMBANOVA_API_KEY:-}" ]]; then
		_sambanova_ids=$(curl -sf --max-time 5 "$_SAMBANOVA_URL" -H "Authorization: Bearer $SAMBANOVA_API_KEY" |
			python3 -c "import sys,json; [print(m['id']) for m in json.load(sys.stdin).get('data',[])]" 2>/dev/null) || true
		# Always exclude ":<variant>" suffixed ids, same rationale as the
		# keyword-tier resolver above.
		_sambanova_ids=$(echo "$_sambanova_ids" | grep -v ':[a-z]*$' || true)
		if [[ -n "$_sambanova_ids" ]]; then
			mkdir -p "$(dirname "$_MODEL_FIRST_SEEN")"
			[[ -f "$_MODEL_FIRST_SEEN" ]] || echo '{}' >"$_MODEL_FIRST_SEEN"
			_now_iso=$(date -u +%Y-%m-%dT%H:%M:%SZ)
			SAMBANOVA_IDS="$_sambanova_ids" MODEL_FIRST_SEEN_PATH="$_MODEL_FIRST_SEEN" NOW_ISO="$_now_iso" python3 -c "
import json, os
path = os.environ['MODEL_FIRST_SEEN_PATH']
now = os.environ['NOW_ISO']
ids = os.environ['SAMBANOVA_IDS'].strip().splitlines()
with open(path) as f:
    seen = json.load(f)
changed = False
for mid in ids:
    mid = mid.strip()
    if mid and mid not in seen:
        seen[mid] = now
        changed = True
if changed:
    with open(path, 'w') as f:
        json.dump(seen, f, indent=2, sort_keys=True)
"
			# Open-weight families already resolved by other providers this run.
			_open_family_keywords=(deepseek minimax qwen kimi glm)
			_sambanova_candidates=""
			for _fam in "${_open_family_keywords[@]}"; do
				_match=$(echo "$_sambanova_ids" | grep -i "$_fam" || true)
				[[ -n "$_match" ]] && _sambanova_candidates="${_sambanova_candidates}${_sambanova_candidates:+$'\n'}${_match}"
			done
			if [[ -n "$_sambanova_candidates" ]]; then
				_m=$(echo "$_sambanova_candidates" | sort -u | MODEL_FIRST_SEEN_PATH="$_MODEL_FIRST_SEEN" python3 -c "
import json, os, sys
path = os.environ['MODEL_FIRST_SEEN_PATH']
with open(path) as f:
    seen = json.load(f)
ids = [l.strip() for l in sys.stdin if l.strip()]
ids.sort(key=lambda i: (seen.get(i, ''), i))
print(ids[-1] if ids else '')
") || true
				[[ -n "$_m" ]] && _SAMBANOVA="$_m" && log_verbose "model-sync: sambanova=$_SAMBANOVA (cross-referenced open model, latest first-seen)"
			fi
		fi
	fi

	if [[ "$MODE" == "list" ]]; then
		echo "==> Provider model names (discovered or defaults)"
		echo "  qwen-plus:  $_QWEN"
		echo "  qwen-flash: $_QWEN_FLASH"
		echo "  qwen-max:   $_QWEN_MAX"
		echo "  kimi:       $_KIMI"
		echo "  glm:        $_GLM"
		echo "  glm-flash:  $_GLM_FLASH"
		echo "  minimax:    $_MINIMAX"
		echo "  sambanova:  $_SAMBANOVA"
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
		return 0
	fi

	# ── 2a. Write model-cache.env — install-litellm.sh sources this so hardcoded
	#        fallbacks are never stale in practice. Written on every sync run.
	mkdir -p "$(dirname "$MODEL_CACHE")"
	cat >"$MODEL_CACHE" <<EOF
# Auto-generated by sync-model.sh — do not edit by hand.
AI_MODEL_DASHSCOPE_LATEST=${_QWEN}
AI_MODEL_DASHSCOPE_FLASH=${_QWEN_FLASH}
AI_MODEL_DASHSCOPE_MAX=${_QWEN_MAX}
AI_MODEL_KIMI_LATEST=${_KIMI}
AI_MODEL_Z_AI_LATEST=${_GLM}
AI_MODEL_Z_AI_FLASH=${_GLM_FLASH}
AI_MODEL_MINIMAX_LATEST=${_MINIMAX}
AI_MODEL_GEMINI_LATEST=${_GEMINI}
EOF
	log_verbose "model-sync: wrote $MODEL_CACHE"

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
		# Claude Max plan via OAuth — no live /v1/models discovery available under
		# OAuth, so tiers are static, kept in sync by hand with the
		# ANTHROPIC_API_KEY_REAL defaults in lib/api-keys.yaml (flash/std/pro/ultra).
		["claude-haiku"]='{"model_name":"claude-haiku","litellm_params":{"model":"anthropic/claude-haiku-4-5","api_key":"os.environ/CLAUDE_CODE_OAUTH_TOKEN"}}'
		["claude-sonnet"]='{"model_name":"claude-sonnet","litellm_params":{"model":"anthropic/claude-sonnet-5","api_key":"os.environ/CLAUDE_CODE_OAUTH_TOKEN"}}'
		["claude-opus"]='{"model_name":"claude-opus","litellm_params":{"model":"anthropic/claude-opus-4-8","api_key":"os.environ/CLAUDE_CODE_OAUTH_TOKEN"}}'
		["claude-fable"]='{"model_name":"claude-fable","litellm_params":{"model":"anthropic/claude-fable-5","api_key":"os.environ/CLAUDE_CODE_OAUTH_TOKEN"}}'
		# codex: no anchor — all models sourced from CLIProxyAPI /v1/models in step 3
		# DeepSeek: native Anthropic-compat API (PAYG, api.deepseek.com/anthropic). Separate from SambaNova.
		[deepseek]='{"model_name":"deepseek-v3","litellm_params":{"model":"anthropic/deepseek-chat","api_base":"https://api.deepseek.com/anthropic","api_key":"os.environ/DEEPSEEK_API_KEY"}}'
		# SambaNova: fast inference for open models — separate provider, not a DeepSeek alias.
		# Model is dynamically discovered above (cross-referenced against other open-weight picks).
		[sambanova]="{\"model_name\":\"sambanova-${_SAMBANOVA,,}\",\"litellm_params\":{\"model\":\"sambanova/${_SAMBANOVA}\",\"api_key\":\"os.environ/SAMBANOVA_API_KEY\"}}"
	)
	# Z.ai has no flash-tier models; only add glm-flash if discovery found one
	[[ -n "$_GLM_FLASH" ]] && _LITELLM_PROVIDERS["glm-flash"]="{\"model_name\":\"glm-flash\",\"litellm_params\":{\"model\":\"anthropic/${_GLM_FLASH}\",\"api_base\":\"https://api.z.ai/api/anthropic\",\"api_key\":\"os.environ/Z_AI_PLAN_KEY\"}}"
	# nvidia/nemotron via OpenRouter -- size tiers: nano->flash, super->pro, ultra->ultra.
	# _TIER_NEMOTRON_* is only set when api-keys.yaml resolves a nemotron-<tier> alias
	# (see the data-driven tier resolution loop above); only add an entry when that
	# resolution actually found a model, so we never write a broken empty "openai/"
	# model_name into litellm's config.yaml.
	[[ -n "${_TIER_NEMOTRON_FLASH:-}" ]] && _LITELLM_PROVIDERS["nemotron-flash"]="{\"model_name\":\"nemotron-flash\",\"litellm_params\":{\"model\":\"openai/${_TIER_NEMOTRON_FLASH}\",\"api_base\":\"https://openrouter.ai/api/v1\",\"api_key\":\"os.environ/OPENROUTER_API_KEY\"}}"
	[[ -n "${_TIER_NEMOTRON_PRO:-}" ]] && _LITELLM_PROVIDERS["nemotron-pro"]="{\"model_name\":\"nemotron-pro\",\"litellm_params\":{\"model\":\"openai/${_TIER_NEMOTRON_PRO}\",\"api_base\":\"https://openrouter.ai/api/v1\",\"api_key\":\"os.environ/OPENROUTER_API_KEY\"}}"
	[[ -n "${_TIER_NEMOTRON_ULTRA:-}" ]] && _LITELLM_PROVIDERS["nemotron-ultra"]="{\"model_name\":\"nemotron-ultra\",\"litellm_params\":{\"model\":\"openai/${_TIER_NEMOTRON_ULTRA}\",\"api_base\":\"https://openrouter.ai/api/v1\",\"api_key\":\"os.environ/OPENROUTER_API_KEY\"}}"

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
	uv run --quiet --with pyyaml python - "$LITELLM_CFG" "${_active_names[@]}" <<'PYEOF'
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
    print(f"model-sync: pruned {before - after} stale versioned entries", file=sys.stderr)
PYEOF

	# ── 3. Sync CLIProxyAPI models (gemini/codex subscription plans) ──────────────
	if [[ -n "${CLIPROXYAPI_KEY:-}" ]]; then
		_ensure_backend_started "$CLIPROXYAPI_PORT" "$START_CLIPROXYAPI" cliproxyapi || true
	fi
	if nc -z localhost "$CLIPROXYAPI_PORT" 2>/dev/null && [[ -n "${CLIPROXYAPI_KEY:-}" ]]; then
		log_verbose "model-sync: syncing CLIProxyAPI :$CLIPROXYAPI_PORT"
		_resp=$(curl -s -w "\n%{http_code}" "http://localhost:$CLIPROXYAPI_PORT/v1/models" \
			-H "Authorization: Bearer $CLIPROXYAPI_KEY")
		_code=$(echo "$_resp" | tail -1)
		_body=$(echo "$_resp" | sed '$d')
		if [[ "$_code" == "200" ]]; then
			echo "$_body" | uv run --quiet --with pyyaml python -c "
import sys, json, subprocess, re, yaml, pathlib
data = json.load(sys.stdin)
cfg_path = '${LITELLM_CFG}'
api_base = 'http://localhost:${CLIPROXYAPI_PORT}'
exclude_pat = r'${MODELS_EXCLUDE}'
existing = set(subprocess.check_output(['yq', '.model_list[].model_name', cfg_path], text=True).split())
live = set(m['id'] for m in data['data'])
new = [m['id'] for m in sorted(data['data'], key=lambda x: x['id'])
       if m['id'] not in existing and not (exclude_pat and re.search(exclude_pat, m['id']))]
for mid in new:
    entry = json.dumps({'model_name': mid, 'litellm_params': {'model': 'openai/' + mid,
        'api_base': api_base, 'api_key': 'os.environ/CLIPROXYAPI_KEY',
        'custom_llm_provider': 'openai'}})
    subprocess.run(['yq', '-i', '.model_list += [' + entry + ']', cfg_path])
print('  cliproxyapi: added ' + ', '.join(new) if new else '  cliproxyapi: already in sync')

# Prune stale CLIProxyAPI entries — the add-only loop above never removes
# entries whose upstream model has been renamed/retired (e.g. gpt-5.5
# superseded by gpt-5.6-*), so an entry can outlive its own backend forever.
# Scope the prune to entries actually routed through this CLIProxyAPI port
# (api_base match) so this never touches cloud/local entries owned by other
# sync steps below.
cfg = yaml.safe_load(pathlib.Path(cfg_path).read_text()) or {}
before = len(cfg.get('model_list', []))
def should_keep(m):
    lp = m.get('litellm_params', {}) or {}
    if lp.get('api_base') != api_base:
        return True
    return m.get('model_name') in live
cfg['model_list'] = [m for m in cfg.get('model_list', []) if should_keep(m)]
after = len(cfg['model_list'])
if before != after:
    pathlib.Path(cfg_path).write_text(yaml.dump(cfg, default_flow_style=False, allow_unicode=True))
    print(f'  cliproxyapi: pruned {before - after} stale entries', file=sys.stderr)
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
		log_verbose "model-sync: syncing Gemini models from Google API"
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

	log_verbose "model-sync: cloud provider sync complete"
} # end _sync_cloud_providers

# ══════════════════════════════════════════════════════════════════════════════
# ── Local-provider sync (folded in from sync-lms.sh, sync-lls.sh, and the
#    download/hardware-fit logic of install-lmstudio-model.sh) ─────────────────
# ══════════════════════════════════════════════════════════════════════════════
#
# One function-per-provider, called from the dispatch section at the bottom.
# A third local provider (e.g. Ollama) can be added later by writing a
# _sync_local_<name> (and, if it downloads weights, a _download_local_<name>)
# function and adding one line to the dispatch section — no rewrite needed.

# ── LM Studio download + hardware-fit catalog (ported from
#    install-lmstudio-model.sh) ────────────────────────────────────────────────
#
# Family SEARCH TERMS, not exact model+quant keys. `lms get <term> -y` — when
# <term> isn't itself an exact model key — searches LM Studio's live catalog
# and, with -y, auto-approves the current top staff-pick match (and the
# hardware-preselected download variant) for that term. That means we never
# hand-edit an exact version string again: LM Studio's catalog ships a newer
# "gemma"/"qwen"/etc build, and the very next sync picks it up automatically.
# This is the same "never drifts stale" rationale as the `lms load
# --estimate-only` fit check below, just applied one level up the pipeline —
# to WHICH model gets downloaded, not just whether it fits once downloaded.
#
# We deliberately do NOT pre-size these into XSMALL..MEGA tiers the way the
# old exact-key arrays were: a single family term (e.g. "qwen") legitimately
# spans many sizes, and which size `-y` resolves to is a live catalog decision
# we can't know ahead of time. The post-download `lms load --estimate-only`
# fit-check (_lms_fits) is the real, authoritative gate — same design
# philosophy the script already uses for judging fit, extended to also decide
# whether a family's resolved pick is worth keeping loaded at all.
# MODEL_FAMILIES defaults to the single-source-of-truth MODEL_FAMILIES_CANONICAL
# (qwen, gemma, nvidia/nemotron; defined near the top of the script). Override with a
# space-separated string to opt into the broader MODEL_FAMILIES_EXTENDED set
# (nvidia/nemotron, glm, minimax), e.g.:
#   MODEL_FAMILIES="${MODEL_FAMILIES_CANONICAL[*]} ${MODEL_FAMILIES_EXTENDED[*]}" sync-model.sh
if [[ -n "${MODEL_FAMILIES:-}" ]]; then
	read -ra MODEL_FAMILIES <<<"$MODEL_FAMILIES"
else
	MODEL_FAMILIES=("${MODEL_FAMILIES_CANONICAL[@]}")
fi

# baseline models always installed regardless of INCLUDE_LOCAL_LMS
MODEL_BASELINE=(
	text-embedding-nomic-embed-text-v1.5 # embedding, 84.11 MB — exact key, embeddings aren't tiered
)
MODEL_CONTEXT_DEFAULT=8192
# Desired context length (tokens) used as the -c argument to `lms load
# --estimate-only` when checking a family-resolved download's fit. One
# default for all families (rather than per-tier) since we don't know a
# family's resolved size ahead of the download; it's a target, not a
# guarantee — the estimate call is the actual gate. 51200 (50K) is the floor
# we want local coding models usable at — below that, agentic coding
# sessions blow the context window too fast to be worth the disk/RAM.
MODEL_FAMILY_CONTEXT_DEFAULT="${MODEL_FAMILY_CONTEXT_DEFAULT:-51200}"

# models known to be obsolete/superseded; unloaded (not deleted, lms has no
# disk-delete CLI verb — see _download_local_lms note) when -r is set
MODEL_REMOVE=()

# usage: _lms_fits model-key context-length
# Runs the authoritative fit check. Requires the model to already be
# downloaded (lms load --estimate-only errors "Model not found"/"No model
# found that matches model key ..." with exit 1 otherwise — that is a hard
# error, not a fit verdict, and is treated as "does not fit").
# lms load --estimate-only always exits 0 when the model resolves, whether
# or not it fits, so the verdict comes only from the last non-blank line of
# output, which is one of:
#   "Estimate: This model may be loaded based on your resource guardrails settings."
#   "Estimate: This model will be loaded based on your resource guardrails settings."
#   "Estimate: This model will fail to load based on your resource guardrails settings."
_lms_fits() {
	local model="$1" context="$2" out rc verdict
	out="$(lms load "$model" -c "$context" --estimate-only -y 2>&1)"
	rc=$?
	if ((rc != 0)); then
		log_verbose "lms load --estimate-only $model failed (rc=$rc): $out"
		return 1
	fi
	verdict="$(echo "$out" | grep -v '^[[:space:]]*$' | tail -n 1)"
	log_verbose "lms estimate verdict for $model @ ${context} tokens: $verdict"
	[[ $verdict == *"will fail"* ]] && return 1
	[[ $verdict == *"may be loaded"* || $verdict == *"will be loaded"* ]] && return 0
	log_warning "unrecognized lms estimate verdict for $model: $verdict"
	return 1
}

# usage: _lms_downloaded model-key
_lms_downloaded() {
	lms ls --json 2>/dev/null | jq -e --arg m "$1" '.[] | select(.modelKey == $m or .path == $m)' >/dev/null 2>&1
}

# usage: _lms_disk_free_gb — free space in GB on the filesystem holding
# LMS_MODELS_DIR (falls back to $HOME if the dir doesn't exist yet, e.g. on
# a machine where LM Studio hasn't downloaded anything). Distinct from
# util_disk_used (percent-used of PWD's filesystem, gated by DISK_MAX) — this
# is an absolute free-space floor (DISK_FREE_MIN_GB).
_lms_disk_free_gb() {
	local target="$LMS_MODELS_DIR"
	[[ -d "$target" ]] || target="$HOME"
	df -k "$target" 2>/dev/null | awk 'NR==2 {print int($4/1024/1024)}'
}

# usage: _lms_under_cap disk_used disk_free_gb — true if disk_used%/disk_free_gb
# are within DISK_MAX/DISK_FREE_MIN_GB (empty disk_free_gb is treated as
# "unknown, don't gate on it", same tolerance the existing skip checks use).
_lms_under_cap() {
	local disk_used="$1" disk_free_gb="$2"
	((disk_used <= DISK_MAX)) || return 1
	[[ -z "$disk_free_gb" ]] && return 0
	((disk_free_gb >= DISK_FREE_MIN_GB))
}

# usage: _lms_free_space_for_download
# Proactive eviction pass, run BEFORE a download is skipped for being over
# DISK_MAX/DISK_FREE_MIN_GB (opt out with EVICT_TO_FREE_SPACE=false / -e).
# Without this, "always get latest" stalls forever once disk fills up:
# eviction of a family's OLD version only happens after a NEW version for
# that family downloads successfully (see _lms_evict_superseded), but a
# download never even starts once over the cap — so the two guards
# deadlock. This breaks the deadlock by evicting *before* attempting the
# download.
#
# "Evict" means the same thing it means everywhere else in this script
# (_lms_evict_superseded, _lms_action's rm branch): `lms unload` — lms has
# no CLI verb to delete a downloaded model from disk (confirmed via `lms
# --help`), so this reclaims disk space only insofar as LM Studio itself
# prunes unloaded weights; it is otherwise advisory, and every eviction here
# logs lms's own "unloaded but not deleted from disk" caveat via
# _lms_action rm.
#
# Ordering (largest sizeBytes freed first within each tier, per
# `lms ls --json`):
#   (a) local models whose family is NOT in MODEL_FAMILIES_CANONICAL — the
#       old hardcoded-tier extras (nemotron/glm/minimax/...) that fell out
#       of the curated qwen+gemma+nemotron default. Most clearly "no longer wanted"
#       under the new curation policy, so evicted first.
#   (b) if still over the cap, redundant duplicate variants *within* a
#       canonical family: for each MODEL_FAMILIES_CANONICAL term, the
#       on-disk variant with the highest _lms_variant_value_score is kept
#       (mtime is only the tiebreaker when scores are equal — see that
#       function for the coding-biased scoring: total-param size in the
#       20-40B "sweet spot" for local coding models, MoE/limited-activation
#       naming (-aNb, e.g. qwen3.6-35b-a3b, gemma-4-26b-a4b), and
#       quantization-aware-training (-qat) variants all score above a plain
#       dense/full-precision model of the same family). Every other on-disk
#       variant matching that term is an eviction candidate. A family is
#       never fully emptied — if only one variant is on disk it is always
#       kept.
# Stops as soon as the projected disk_used%/disk_free_gb clears the
# threshold. Runs exactly one pass — never loops — so callers that are
# still over the cap afterward fall back to the pre-existing skip-with-warning
# behavior.
# usage: _lms_variant_value_score model-key
# Coding-biased "is this variant worth keeping over another" score, used by
# _lms_free_space_for_download's tier (b) to pick which on-disk variant of a
# canonical family to KEEP (higher score wins; mtime is only the tiebreaker).
# Heuristic, from the model-key naming convention observed live in `lms ls`
# (e.g. qwen/qwen3.6-35b-a3b, google/gemma-4-26b-a4b-qat):
#   +4 total parameter count is in the 20-40B "sweet spot" for a local
#      coding model (big enough to be useful, small enough to run well) —
#      parsed as the "-<N>b" segment that precedes any "-a<N>b" MoE suffix
#      and/or "-qat" suffix, e.g. the "26" in "-26b-a4b-qat".
#   +2 MoE / limited-activation naming ("-a<N>b", e.g. "-a3b", "-a4b") —
#      an MoE model with few active params per token is cheaper to run at
#      inference than a dense model of the same total size, so prefer it.
#   +1 quantization-aware-training variant ("-qat") — QAT recovers more
#      quality at a given quant level than post-hoc quantization of the
#      same weights, so prefer it over a non-QAT build of the same model.
# A model can match more than one bonus (e.g. "-26b-a4b-qat" scores
# 4+2+1=7); no size/MoE/QAT signal in the name (e.g. "qwen3-coder-next",
# "nemotron-3-nano-omni") scores 0, same as a plain dense/full-size build.
_lms_variant_value_score() {
	local key="$1" score=0 total=""
	if [[ "$key" =~ -([0-9]+)b(-a[0-9]+b)?(-qat)?($|-) ]]; then
		total="${BASH_REMATCH[1]}"
		((total >= 20 && total <= 40)) && score=$((score + 4))
	fi
	[[ "$key" =~ -a[0-9]+b($|-) ]] && score=$((score + 2))
	[[ "$key" =~ -qat($|-) ]] && score=$((score + 1))
	echo "$score"
}

_lms_free_space_for_download() {
	command -v jq >/dev/null 2>&1 || return 1
	command -v lms >/dev/null 2>&1 || return 1

	local disk_used disk_free_gb
	disk_used="$(util_disk_used)"
	disk_free_gb="$(_lms_disk_free_gb)"
	_lms_under_cap "$disk_used" "$disk_free_gb" && return 0

	log_verbose "_lms_free_space_for_download: over cap (disk_used=${disk_used}% max=${DISK_MAX}%, disk_free_gb=${disk_free_gb}GB min=${DISK_FREE_MIN_GB}GB) — attempting proactive eviction (EVICT_TO_FREE_SPACE=true, -e to disable)"

	local canonical_pattern
	canonical_pattern="$(
		IFS='|'
		echo "${MODEL_FAMILIES_CANONICAL[*]}"
	)"

	# Tier (a): non-canonical families, largest sizeBytes first.
	local size key candidates
	candidates="$(lms ls --json 2>/dev/null | jq -r --arg p "$canonical_pattern" \
		'.[] | select((.modelKey | test($p; "i")) | not) | "\(.sizeBytes // 0)\t\(.modelKey)"' 2>/dev/null | sort -rn)"
	while IFS=$'\t' read -r size key; do
		[[ -z "$key" ]] && continue
		log_verbose "evict-to-free-space (a): evicting non-canonical model $key (~$((size / 1024 / 1024 / 1024))GB freed) — not in MODEL_FAMILIES_CANONICAL (${MODEL_FAMILIES_CANONICAL[*]})"
		_lms_action rm "$key"
		disk_used="$(util_disk_used)"
		disk_free_gb="$(_lms_disk_free_gb)"
		log_verbose "evict-to-free-space: running total after $key: disk_used=${disk_used}% (max ${DISK_MAX}%), disk_free_gb=${disk_free_gb}GB (min ${DISK_FREE_MIN_GB}GB)"
		_lms_under_cap "$disk_used" "$disk_free_gb" && return 0
	done <<<"$candidates"

	# Tier (b): redundant duplicate variants within canonical families.
	local term
	for term in "${MODEL_FAMILIES_CANONICAL[@]}"; do
		local keep_key="" keep_score=-1 keep_mtime=-1 mkey mpath mscore mtime
		while IFS=$'\t' read -r mkey mpath; do
			[[ -z "$mkey" ]] && continue
			mscore="$(_lms_variant_value_score "$mkey")"
			mtime=0
			if [[ -e "$LMS_MODELS_DIR/$mpath" ]]; then
				mtime="$(stat -f%m "$LMS_MODELS_DIR/$mpath" 2>/dev/null || stat -c%Y "$LMS_MODELS_DIR/$mpath" 2>/dev/null || echo 0)"
			fi
			if ((mscore > keep_score || (mscore == keep_score && mtime > keep_mtime))); then
				keep_score=$mscore
				keep_mtime=$mtime
				keep_key=$mkey
			fi
		done < <(lms ls --json 2>/dev/null | jq -r --arg t "$term" '.[] | select(.modelKey | test($t; "i")) | "\(.modelKey)\t\(.path)"' 2>/dev/null)
		[[ -z "$keep_key" ]] && continue # no on-disk variant for this family

		candidates="$(lms ls --json 2>/dev/null | jq -r --arg t "$term" --arg keep "$keep_key" \
			'.[] | select(.modelKey | test($t; "i")) | select(.modelKey != $keep) | "\(.sizeBytes // 0)\t\(.modelKey)"' 2>/dev/null | sort -rn)"
		while IFS=$'\t' read -r size key; do
			[[ -z "$key" ]] && continue
			log_verbose "evict-to-free-space (b): evicting redundant '$term' variant $key (~$((size / 1024 / 1024 / 1024))GB freed), keeping best-value $keep_key (score=$keep_score)"
			_lms_action rm "$key"
			disk_used="$(util_disk_used)"
			disk_free_gb="$(_lms_disk_free_gb)"
			log_verbose "evict-to-free-space: running total after $key: disk_used=${disk_used}% (max ${DISK_MAX}%), disk_free_gb=${disk_free_gb}GB (min ${DISK_FREE_MIN_GB}GB)"
			_lms_under_cap "$disk_used" "$disk_free_gb" && return 0
		done <<<"$candidates"
	done

	log_warning "evict-to-free-space: eviction pass complete but still over cap (disk_used=${disk_used}% max=${DISK_MAX}%, disk_free_gb=${disk_free_gb}GB min=${DISK_FREE_MIN_GB}GB) — falling back to skip (single pass only, not looping)"
	return 1
}

# usage: _lms_delete_from_disk model-key
# Actually reclaims disk space for an evicted/removed model. `lms unload`
# (called just before this, in _lms_action's rm branch) only unloads a model
# from LM Studio's active registry — lms has no CLI verb to delete a
# downloaded model from disk (confirmed via `lms --help`) — so without this,
# eviction is advisory only and disk usage never actually drops. This
# resolves the model's on-disk directory and rm -rf's it directly.
#
# IMPORTANT: `lms ls --json`'s .path field is NOT reliable. On some LM Studio
# installs it is a real path relative to LMS_MODELS_DIR; on others (observed
# in practice) it is simply a copy of .modelKey (e.g. "google/gemma-4-12b-qat")
# which does not correspond to any real directory — real on-disk directories
# are organized by publisher/uploader folder (lmstudio-community/, mlx-community/,
# nightmedia/, ...) containing HuggingFace-repo-style names (e.g.
# "lmstudio-community/gemma-4-12B-it-QAT-GGUF") that bear no simple naming
# relationship to modelKey. So this function first tries .path as a literal
# relative path (fast path, works when it happens to be correct), and if that
# doesn't resolve, falls back to a size-fingerprint scan: it walks every
# leaf model directory under LMS_MODELS_DIR, computes each one's total size,
# and treats a directory as a match if its size is within a small tolerance of
# .sizeBytes from `lms ls --json` (model weight files are large enough that a
# byte-for-byte size collision between two different models is not a realistic
# risk). If zero or more than one directory match within tolerance, it refuses
# to delete (ambiguous/unresolvable) rather than guess.
# Safety checks before deleting:
#   - a candidate path must resolve, else warn and bail (no guessing)
#   - resolved path must live strictly UNDER LMS_MODELS_DIR (realpath-based
#     prefix check) and must not equal LMS_MODELS_DIR itself — never wipe the
#     whole model cache, and don't follow a surprising/absolute .path value
#     outside the cache dir
#   - size-fingerprint match must be unique; ties/no-matches are left in place
# Opt out entirely with DELETE_MODEL_FILES=false / -D, which restores the old
# unload-only behavior (weights stay on disk, standard warning is logged).
_lms_delete_from_disk() {
	local model="$1" info rel_path size_bytes abs_root abs_path size_kb
	info="$(lms ls --json 2>/dev/null | jq -c --arg m "$model" '[.[] | select(.modelKey == $m or .path == $m)][0]' 2>/dev/null)"
	if [[ -z "$info" || "$info" == "null" ]]; then
		log_warning "$model: could not find entry via 'lms ls --json', not deleting (unloaded only)"
		return 1
	fi
	rel_path="$(jq -r '.path // empty' <<<"$info")"
	size_bytes="$(jq -r '.sizeBytes // empty' <<<"$info")"

	# `|| true` on each: under `set -e`, a failed `cd` inside `$(...)` fails
	# the whole assignment statement and kills the script here instead of
	# falling through to the not-found/fallback handling below — hit live
	# when a model's .path is a stale/copied modelKey with no matching dir.
	abs_root="$(cd "$LMS_MODELS_DIR" 2>/dev/null && pwd -P)" || true
	if [[ -z "$abs_root" ]]; then
		log_warning "$model: LMS_MODELS_DIR=$LMS_MODELS_DIR does not exist, not deleting (unloaded only)"
		return 1
	fi

	abs_path=""
	# fast path: .path happens to be a real relative directory (some installs)
	if [[ -n "$rel_path" ]]; then
		abs_path="$(cd "$LMS_MODELS_DIR/$rel_path" 2>/dev/null && pwd -P)" || true
	fi

	# fallback: .path is unreliable (e.g. just a copy of modelKey) — resolve
	# by matching on-disk directory size against .sizeBytes instead
	if [[ -z "$abs_path" ]]; then
		if [[ -z "$size_bytes" || "$size_bytes" == "0" ]]; then
			log_warning "$model: on-disk path unresolvable (no usable .path or .sizeBytes from 'lms ls --json'), not deleting (unloaded only)"
			return 1
		fi
		local candidates=() dir dir_size_kb dir_size_bytes tolerance
		tolerance=$((size_bytes / 50 + 1048576)) # ~2% + 1MB slack for block rounding
		while IFS= read -r dir; do
			[[ -z "$dir" ]] && continue
			dir_size_kb="$(du -sk "$dir" 2>/dev/null | awk '{print $1}')"
			[[ -z "$dir_size_kb" ]] && continue
			dir_size_bytes=$((dir_size_kb * 1024))
			if ((dir_size_bytes > size_bytes - tolerance && dir_size_bytes < size_bytes + tolerance)); then
				candidates+=("$dir")
			fi
		done < <(find "$abs_root" -mindepth 2 -maxdepth 2 -type d 2>/dev/null)
		if ((${#candidates[@]} == 0)); then
			log_warning "$model: no on-disk directory under $abs_root matched expected size (~$((size_bytes / 1024 / 1024 / 1024))GB), not deleting (unloaded only)"
			return 1
		elif ((${#candidates[@]} > 1)); then
			log_warning "$model: ${#candidates[@]} on-disk directories matched expected size (~$((size_bytes / 1024 / 1024 / 1024))GB) — ambiguous, not deleting (unloaded only): ${candidates[*]}"
			return 1
		fi
		abs_path="${candidates[0]}"
	fi

	if [[ -z "$abs_path" ]]; then
		log_verbose "$model: on-disk path already absent, nothing to delete"
		return 0
	fi
	if [[ "$abs_path" == "$abs_root" || "$abs_path" != "$abs_root"/* ]]; then
		log_warning "$model: refusing to delete '$abs_path' — not safely nested under LMS_MODELS_DIR=$abs_root, not deleting (unloaded only)"
		return 1
	fi
	size_kb="$(du -sk "$abs_path" 2>/dev/null | awk '{print $1}')"
	rm -rf -- "$abs_path"
	log_verbose "$model: deleted $abs_path from disk (~$((${size_kb:-0} / 1024 / 1024))GB reclaimed; DELETE_MODEL_FILES=true, -D to disable)"
}

# usage: _lms_action [ get | rm ] models...
_lms_action() {
	local action="$1"
	shift
	log_verbose "lms action action=$action models=$*"
	if ! command -v lms >/dev/null; then
		log_warning "lms CLI not found, is LM Studio installed?"
		return 0
	fi

	for model in "$@"; do
		log_verbose "$action model $model"
		if [[ $action == rm ]]; then
			if ! _lms_downloaded "$model"; then
				log_verbose "$model already not on disk"
				continue
			fi
			if ! $DOWNLOAD; then
				log_verbose "download disabled (-n): would unload $model"
				continue
			fi
			if ! lms unload "$model" >/dev/null 2>&1; then
				log_verbose "$model was not loaded"
			fi
			if $DELETE_MODEL_FILES; then
				_lms_delete_from_disk "$model"
			else
				log_warning "$model unloaded but not deleted from disk (-D disabled): lms has no CLI verb to delete a downloaded model, remove it manually via the LM Studio app or under $LMS_MODELS_DIR"
			fi
			continue
		fi

		# action == get
		local disk_used disk_free_gb
		disk_used="$(util_disk_used)"
		disk_free_gb="$(_lms_disk_free_gb)"
		log_verbose "_lms_action: DOWNLOAD_FORCE=$DOWNLOAD_FORCE action=$action disk_used=$disk_used DISK_MAX=$DISK_MAX disk_free_gb=$disk_free_gb DISK_FREE_MIN_GB=$DISK_FREE_MIN_GB"
		if $DOWNLOAD && ! $DOWNLOAD_FORCE && $EVICT_TO_FREE_SPACE && ! _lms_under_cap "$disk_used" "$disk_free_gb"; then
			_lms_free_space_for_download || true # non-zero = still over cap after one pass; fall through to the skip check below rather than let set -e kill the script
			disk_used="$(util_disk_used)"
			disk_free_gb="$(_lms_disk_free_gb)"
		fi
		if ! $DOWNLOAD || { ((disk_used > DISK_MAX)) && ! $DOWNLOAD_FORCE; }; then
			log_verbose "skipping download of $model: DOWNLOAD=$DOWNLOAD disk_used=${disk_used}% (max ${DISK_MAX}%, -F to override)"
			continue
		fi
		if [[ -n "$disk_free_gb" ]] && ((disk_free_gb < DISK_FREE_MIN_GB)) && ! $DOWNLOAD_FORCE; then
			log_warning "skipping download of $model: only ${disk_free_gb}GB free (min DISK_FREE_MIN_GB=${DISK_FREE_MIN_GB}GB, -F to override)"
			continue
		fi

		if ! _lms_downloaded "$model"; then
			log_verbose "downloading $model (PREFER_MLX=$PREFER_MLX)"
			if $PREFER_MLX && lms get "$model" --mlx -y >/dev/null 2>&1; then
				: # MLX build downloaded, Apple Silicon native, ~30% faster than GGUF/ollama
			elif ! lms get "$model" -y; then
				log_warning "failed to download $model"
				continue
			fi
		fi

		local context="${MODEL_CONTEXT_WANT[$model]:-$MODEL_CONTEXT_DEFAULT}"
		log_verbose "checking $model fits at context=$context via lms load --estimate-only"
		if _lms_fits "$model" "$context"; then
			log_verbose "$model fits at context=$context"
		else
			log_warning "$model does not fit at context=$context on this machine (see 'lms load $model -c $context --estimate-only -y'); leaving it downloaded but not loading it — consider a smaller tier (-0..-4) or a shorter context"
			lms unload "$model" >/dev/null 2>&1 || true
		fi
	done
}

# usage: _lms_resolve_family family-search-term
# Runs `lms get <term> -y` (MLX preferred, GGUF fallback) and prints the
# exact model key that `-y` resolved and downloaded, so the caller can run
# the existing _lms_fits check against it. We can't know the resolved key
# ahead of time (that's the whole point of family autodiscovery), so we diff
# `lms ls --json` before/after the download to find what's new; if nothing
# is new (the family resolved to something already on disk), fall back to a
# best-effort grep of the current disk listing for the term.
_lms_resolve_family() {
	local term="$1" before after new_key
	before="$(lms ls --json 2>/dev/null | jq -r '.[].modelKey' 2>/dev/null | sort -u)"

	log_verbose "resolving+downloading family '$term' (PREFER_MLX=$PREFER_MLX)"
	if $PREFER_MLX && lms get "$term" --mlx -y >/dev/null 2>&1; then
		: # MLX build downloaded, Apple Silicon native, ~30% faster than GGUF
	elif ! lms get "$term" -y >/dev/null 2>&1; then
		log_warning "failed to resolve/download family '$term' via lms get -y"
		return 1
	fi

	after="$(lms ls --json 2>/dev/null | jq -r '.[].modelKey' 2>/dev/null | sort -u)"
	new_key="$(comm -13 <(echo "$before") <(echo "$after") | head -n1)"
	if [[ -z "$new_key" ]]; then
		# nothing newly appeared on disk: either already downloaded from a
		# prior run, or the term itself matched an existing exact key.
		new_key="$(echo "$after" | grep -i -m1 -- "$term" || true)"
	fi
	if [[ -z "$new_key" ]]; then
		log_warning "could not determine resolved model key for family '$term' after lms get -y"
		return 1
	fi
	echo "$new_key"
}

# usage: _lms_download_families family-term...
# For each family search term: resolve+download via _lms_resolve_family, then
# run the same authoritative _lms_fits check the exact-key path uses (at
# MODEL_FAMILY_CONTEXT_DEFAULT tokens), unloading (not deleting — lms has no
# disk-delete verb) resolved models that don't fit. This is the family-term
# analogue of _lms_action's "get" branch; it exists separately because the
# model key isn't known until after the download resolves.
_lms_download_families() {
	local term
	for term in "$@"; do
		local disk_used disk_free_gb
		disk_used="$(util_disk_used)"
		disk_free_gb="$(_lms_disk_free_gb)"
		log_verbose "_lms_download_families: DOWNLOAD_FORCE=$DOWNLOAD_FORCE disk_used=$disk_used DISK_MAX=$DISK_MAX disk_free_gb=$disk_free_gb DISK_FREE_MIN_GB=$DISK_FREE_MIN_GB"
		if $DOWNLOAD && ! $DOWNLOAD_FORCE && $EVICT_TO_FREE_SPACE && ! _lms_under_cap "$disk_used" "$disk_free_gb"; then
			_lms_free_space_for_download || true # non-zero = still over cap after one pass; fall through to the skip check below rather than let set -e kill the script
			disk_used="$(util_disk_used)"
			disk_free_gb="$(_lms_disk_free_gb)"
		fi
		if ! $DOWNLOAD || { ((disk_used > DISK_MAX)) && ! $DOWNLOAD_FORCE; }; then
			log_verbose "skipping family '$term': DOWNLOAD=$DOWNLOAD disk_used=${disk_used}% (max ${DISK_MAX}%, -F to override)"
			continue
		fi
		if [[ -n "$disk_free_gb" ]] && ((disk_free_gb < DISK_FREE_MIN_GB)) && ! $DOWNLOAD_FORCE; then
			log_warning "stopping family autodiscovery at '$term': only ${disk_free_gb}GB free (min DISK_FREE_MIN_GB=${DISK_FREE_MIN_GB}GB, -F to override)"
			break
		fi

		local resolved
		if ! resolved="$(_lms_resolve_family "$term")"; then
			continue
		fi
		log_verbose "family '$term' resolved to $resolved"

		if _lms_fits "$resolved" "$MODEL_FAMILY_CONTEXT_DEFAULT"; then
			log_verbose "$resolved (family '$term') fits at context=$MODEL_FAMILY_CONTEXT_DEFAULT"
			if $KEEP_OLD_VERSIONS; then
				log_verbose "KEEP_OLD_VERSIONS=true (-k) — not evicting any superseded '$term' versions"
			else
				_lms_evict_superseded "$term" "$resolved"
			fi
		else
			log_warning "$resolved (family '$term') does not fit at context=$MODEL_FAMILY_CONTEXT_DEFAULT on this machine (see 'lms load $resolved -c $MODEL_FAMILY_CONTEXT_DEFAULT --estimate-only -y'); leaving it downloaded but not loading it"
			lms unload "$resolved" >/dev/null 2>&1 || true
		fi
	done
}

# usage: _lms_evict_superseded family-term newly-resolved-model-key
# After a family term resolves to a (confirmed-fitting) model, sweep the disk
# for other on-disk models matching the same family term and evict them —
# they are superseded by the just-downloaded resolution. "Evict" means
# unload, the same as _lms_action's rm branch: lms has no CLI verb to delete
# a downloaded model from disk (confirmed via `lms --help`/`lms get --help`),
# so this is the best-effort eviction the CLI supports; remove fully via the
# LM Studio app or under $LMS_MODELS_DIR if disk space must be reclaimed.
# Opt out with KEEP_OLD_VERSIONS=true / -k.
_lms_evict_superseded() {
	local term="$1" keep="$2" old
	command -v jq >/dev/null 2>&1 || return 0
	while IFS= read -r old; do
		[[ -z "$old" || "$old" == "$keep" ]] && continue
		log_verbose "family '$term': evicting superseded $old (kept $keep)"
		_lms_action rm "$old"
	done < <(lms ls --json 2>/dev/null | jq -r --arg t "$term" '.[].modelKey | select(test($t; "i"))' 2>/dev/null)
}

# _download_local_lms — download step for the LM Studio local provider.
# Downloads the always-on baseline (embedding model, exact key) plus one
# resolved model per configured family search term (MODEL_FAMILIES, live
# catalog autodiscovery via `lms get <term> -y`) unless INCLUDE_LOCAL_LMS is
# off. Unloads obsolete models if -r is set, then optionally prints `lms ls`
# sizes (-z). AUTOMATIC_BY_MEMORY no longer pre-filters WHICH families run
# (family size isn't known pre-download) — it's kept only as a coarse
# skip-everything guard for machines too small to run any local model at all;
# the real per-model gate is always the post-download `lms load
# --estimate-only` fit check (_lms_fits), consistent with how this script
# already treats that check as authoritative.
_download_local_lms() {
	if ! command -v lms >/dev/null 2>&1; then
		log_verbose "model-sync: lms CLI not found — skipping LM Studio download step"
		return 0
	fi

	if $AUTOMATIC_BY_MEMORY; then
		local memory
		memory="$(util_gpu_memory)"
		log_verbose "MEMORY=${memory}GB MEMORY_RESERVED=$MEMORY_RESERVED"
		if ((memory < 8)); then
			log_verbose "AUTOMATIC_BY_MEMORY: ${memory}GB < 8GB minimum — skipping all local LM Studio families"
			INCLUDE_LOCAL_LMS=false
		fi
	fi

	local m
	declare -A MODEL_CONTEXT_WANT=()
	for m in "${MODEL_BASELINE[@]}"; do MODEL_CONTEXT_WANT["$m"]=$MODEL_CONTEXT_DEFAULT; done

	if [[ ! -d $LMS_MODELS_DIR ]]; then
		log_warning "LM Studio models directory $LMS_MODELS_DIR not found, is LM Studio installed?"
	fi
	if ! pgrep -f "LM Studio" >/dev/null && ! command -v lms >/dev/null; then
		log_warning "LM Studio / lms not running or not installed"
	fi

	if $REMOVE_OBSOLETE_AND_OLD && ((${#MODEL_REMOVE[@]} > 0)); then
		log_verbose "Unloading deprecated models ${MODEL_REMOVE[*]}"
		_lms_action rm "${MODEL_REMOVE[@]}"
	fi

	# baseline (exact key) always runs through the unchanged exact-key path
	log_verbose "$ACTION on baseline ${MODEL_BASELINE[*]}"
	_lms_action "$ACTION" "${MODEL_BASELINE[@]}"

	if $INCLUDE_LOCAL_LMS && [[ "$ACTION" == get ]]; then
		log_verbose "resolving+downloading families: ${MODEL_FAMILIES[*]}"
		_lms_download_families "${MODEL_FAMILIES[@]}"
	elif ! $INCLUDE_LOCAL_LMS; then
		log_verbose "INCLUDE_LOCAL_LMS=false (-0) — skipping family autodiscovery"
	fi

	if $SHOW_SIZE; then
		log_verbose "Show local LM Studio models and sizes"
		lms ls
	fi
}

# _sync_local_lms — register already-downloaded LM Studio models (via `lms ls`)
# into LITELLM_CFG as lms/<vendor>/<model> entries, plus a local-only fallback
# chain (smallest → largest) so local models never leak into cloud fallbacks.
# Ported from sync-lms.sh.
_sync_local_lms() {
	if ! command -v lms >/dev/null 2>&1; then
		log_verbose "model-sync: lms CLI not found — skipping lms/* registration"
		return 0
	fi

	echo "==> Removing old lms/* entries from $LITELLM_CFG"
	yq -i 'del(.model_list[] | select(.model_name | test("^lms/")))' "$LITELLM_CFG"

	echo "==> Adding lms/<vendor>/<model> entries from lms ls"
	lms ls 2>/dev/null | awk 'NF>=5 && $4~/^[0-9]/ {print $1}' | grep -v 'text-embedding' |
		while IFS= read -r id; do
			name="lms/$id"
			yq -i ".model_list += [{\"model_name\": \"$name\", \"litellm_params\": {\"model\": \"openai/$id\", \"api_base\": \"$LM_STUDIO_API_BASE\", \"api_key\": \"os.environ/LM_STUDIO_API_TOKEN\"}}]" "$LITELLM_CFG"
			echo "  + $name"
		done

	echo "==> Writing local-only fallbacks (ordered smallest → largest)"
	yq -i 'del(.router_settings.fallbacks)' "$LITELLM_CFG"
	local _lms_ordered="/tmp/lms-ordered-$$.txt"
	lms ls 2>/dev/null | awk 'NF>=5 && $4~/^[0-9]/ {print $4+0, $1}' | grep -v 'text-embedding' |
		sort -n | awk '{print $2}' >"$_lms_ordered"
	local models=()
	mapfile -t models <"$_lms_ordered"
	local count=${#models[@]}
	local i src dst
	for ((i = 0; i < count - 1; i++)); do
		src="lms/${models[$i]}"
		dst="lms/${models[$((i + 1))]}"
		yq -i ".router_settings.fallbacks += [{\"$src\": [\"$dst\"]}]" "$LITELLM_CFG"
	done
	echo "  fallback chain: $(sed 's|^|lms/|' "$_lms_ordered" | tr '\n' '→' | sed 's|→$||')"
	rm -f "$_lms_ordered"
}

# _sync_local_lls — register llama-server/GGUF models (discovered via
# `lms ls --json`) as lls/<model> entries pointed at the llama-server port,
# write ~/.config/litellm/llama-presets.ini, and set lls/auto to the largest
# model with a fallback chain largest → smallest. Ported from sync-lls.sh.
# Safe to re-run — idempotent. Run after downloading new models in LM Studio.
_sync_local_lls() {
	if ! command -v lms >/dev/null 2>&1; then
		log_verbose "model-sync: lms CLI not found — skipping lls/* registration"
		return 0
	fi
	if ! command -v jq >/dev/null 2>&1; then
		log_warning "model-sync: jq not found (brew install jq) — skipping lls/* registration"
		return 0
	fi

	local lls_presets="${LLS_PRESETS:-$HOME/.config/litellm/llama-presets.ini}"
	local lls_port="${LLS_PORT:-8081}"
	local lls_ctx="${LLS_CTX:-100000}"
	mkdir -p "$(dirname "$lls_presets")"

	echo "==> Removing old lls/* entries from $LITELLM_CFG"
	yq -i 'del(.model_list[] | select(.model_name | test("^lls/")))' "$LITELLM_CFG"

	# Optional — only set by callers (e.g. a tne-plugins hook) that want
	# lls/* registration gated against a provider catalog's fallback.enabled
	# flag. Unset by default: sync-model.sh has no hard dependency on any
	# plugin's installed config location. Same soft-coupling pattern as
	# compass.sh's LOCAL_INFERENCE_CFG drift-check.
	local local_inference_cfg="${LOCAL_INFERENCE_CFG:-}"
	if [[ -n "$local_inference_cfg" && -f "$local_inference_cfg" ]]; then
		local fallback_enabled
		fallback_enabled=$(awk '/^  fallback:/{f=1;next} f&&/enabled:/{print $2;exit}' "$local_inference_cfg")
		if [[ "$fallback_enabled" == "false" ]]; then
			log_verbose "model-sync: lls/* fallback disabled via local-inference.yaml (fallback.enabled=false) — skipping registration"
			return 0
		fi
	fi

	echo "==> Discovering GGUF models via lms ls --json (sorted largest → smallest)"
	local lls_index="/tmp/lls-index-$$.tsv"
	lms ls --json 2>/dev/null |
		jq -r '[.[] | select(.type=="llm" and .format=="gguf")] | .[] | [.modelKey, .quantization.name, .architecture] | @tsv' |
		while IFS=$'\t' read -r model_key quant arch; do
			# dflash (e.g. poolside Laguna speculative-draft models) has no
			# architecture case in llama.cpp's llama-server — the process
			# exits immediately (exitCode=1) before opening a health port.
			# LM Studio's MLX backend supports dflash via lms/*; only the
			# GGUF/llama-server path (lls/*) needs this exclusion.
			[[ "$arch" == "dflash" ]] && {
				echo "  skip $model_key (architecture=dflash unsupported by llama-server)" >&2
				continue
			}
			model_leaf=$(basename "$model_key")
			gguf=$(find "$HOME/.cache/lm-studio/models" -name "*${quant}*.gguf" \
				! -name "mmproj*" -ipath "*${model_leaf}*" 2>/dev/null | head -1)
			[[ -z "$gguf" ]] && {
				echo "  skip $model_key (no GGUF found)" >&2
				continue
			}
			base=$(basename "$gguf" .gguf)
			size=$(stat -f%z "$gguf" 2>/dev/null || stat -c%s "$gguf" 2>/dev/null || echo 0)
			echo "$size	$model_key	$base	$gguf"
		done | sort -rn >"$lls_index"

	if [[ ! -s "$lls_index" ]]; then
		log_verbose "model-sync: no GGUF models found for lls/* registration"
		rm -f "$lls_index"
		return 0
	fi

	while IFS=$'\t' read -r _sz model_key base gguf; do
		lls_name="lls/$model_key"
		grep -qF "[$base]" "$lls_presets" 2>/dev/null ||
			printf '\n[%s]\nmodel = %s\nctx-size = %s\nflash-attn = on\ncache-type-k = q8_0\ncache-type-v = q8_0\n' \
				"$base" "$gguf" "$lls_ctx" >>"$lls_presets"
		yq -i ".model_list += [{\"model_name\": \"$lls_name\", \"litellm_params\": {\"model\": \"openai/$base\", \"api_base\": \"http://localhost:$lls_port/v1\", \"api_key\": \"none\", \"extra_body\": {\"cache_prompt\": true}}}]" "$LITELLM_CFG"
		echo "  + $lls_name → $base ($((_sz / 1024 / 1024 / 1024))GB)"
	done <"$lls_index"

	echo "==> Setting lls/auto (largest GGUF) + fallback chain"
	local first_base fallbacks
	first_base=$(head -1 "$lls_index" | cut -f3)
	yq -i ".model_list += [{\"model_name\": \"lls/auto\", \"litellm_params\": {\"model\": \"openai/$first_base\", \"api_base\": \"http://localhost:$lls_port/v1\", \"api_key\": \"none\", \"extra_body\": {\"cache_prompt\": true}}}]" "$LITELLM_CFG"
	fallbacks=$(awk -F'\t' 'BEGIN{s=""} {s=s (s?",":"") "\"lls/" $2 "\""} END{print s}' "$lls_index")
	yq -i ".router_settings.routing_strategy = \"simple-shuffle\"" "$LITELLM_CFG"
	yq -i ".router_settings.fallbacks = [{\"lls/auto\": [$fallbacks]}]" "$LITELLM_CFG"
	echo "  lls/auto → $first_base"
	rm -f "$lls_index"
}

# _sync_local_providers — dispatch section. Add a new local provider by
# writing _sync_local_<name> (+ _download_local_<name> if it downloads
# weights) above and adding one line here.
_sync_local_providers() {
	if [[ "$MODE" == "list" ]]; then
		echo "==> Local models registered in $LITELLM_CFG"
		yq '.model_list[].model_name' "$LITELLM_CFG" 2>/dev/null |
			grep -E '^(lms|lls)/' | sed 's/^/  /'
		return 0
	fi

	if command -v lms >/dev/null 2>&1; then
		_ensure_backend_started "$LMS_PORT" "$START_LMS_SERVER" lms-server || true
	fi

	if $DOWNLOAD; then
		_download_local_lms
	else
		log_verbose "model-sync: -n/--no-download set — registering existing local models only"
	fi
	_sync_local_lms
	_sync_local_lls
}

# ── dispatch ────────────────────────────────────────────────────────────────
if ! $LOCAL_ONLY; then
	_sync_cloud_providers
fi
_sync_local_providers

log_verbose "model-sync: sync complete"
echo "→ Restart LiteLLM to activate new entries: pkill -f 'litellm --config' && \"\$(dirname \"\${BASH_SOURCE[0]}\")/compass.sh\""
