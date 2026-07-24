#!/usr/bin/env bash

## vim: set noet ts=4 sw=4:
##
## install-lmstudio-model.sh — LM Studio port of install-ollama-model.sh
##
## Ollama's install-ollama-model.sh drives models through the `ollama` CLI and a
## hand-maintained MODEL_MEM/MODEL_CONTEXT/MODEL_CONTEXT_MEM table of manually
## measured GB-per-model numbers. LM Studio's `lms` CLI can compute that
## number itself: `lms load <model-key> -c <tokens> --estimate-only -y`
## downloads-verified, returns exit 0 always, and prints a verdict line we can
## parse ("... may be loaded ..." vs "... will fail to load ..."). This
## script uses that live estimate instead of a static table, so it never
## drifts out of date the way the Ollama GB tables do.
##
## IMPORTANT CONSTRAINT: `lms load --estimate-only` requires the model to
## already be downloaded (`lms get <model-key>` first) — you cannot estimate
## fit before downloading. The flow below is: get -> estimate-only at the
## desired context length -> if it fits, leave it loaded/downloaded; if not,
## warn and leave it downloaded-but-unloaded (lms has no CLI verb to delete a
## downloaded model from disk as of this writing — only `lms unload` removes
## it from memory; deleting from disk currently requires the LM Studio GUI or
## manually removing the cache directory under ~/.cache/lm-studio/models).
##
## TODO (follow-up, out of scope for this PR): litellm-install.sh (see
## litellm-install.sh:181-191) already reads `lms ls --json` to wire
## llama-server (`lls/*`) entries into litellm's generated config, and
## litellm-sync.sh:584 registers a static `ollama-local` provider block
## pointed at http://localhost:11434. LM Studio also exposes an
## OpenAI-compatible server (default http://localhost:1234/v1, see
## litellm-start.sh:62-63 for LM_STUDIO_API_TOKEN) but the models this script
## downloads are not yet registered as litellm provider entries the way
## Ollama's `ollama-local` block is. A follow-up change should add an
## `lm_studio/*` (or similar) litellm provider block analogous to the
## `[ollama]` block in litellm-sync.sh:584, using the model keys this script
## manages.
#
## ##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"

# LM Studio's own model cache directory (read-only informational default;
# unlike Ollama's OLLAMA_MODELS, `lms` does not currently expose a CLI flag
# to relocate this, so -x only affects the warning we print about it)
LMS_MODELS_DIR="${LMS_MODELS_DIR:-"$HOME/.cache/lm-studio/models"}"
LM_STUDIO_API_BASE="${LM_STUDIO_API_BASE:-"http://localhost:1234/v1"}"

DRYRUN="${DRYRUN:-false}"
FORCE="${FORCE:-false}"
DISK_MAX="${DISK_MAX:-80}"
SHOW_SIZE="${SHOW_SIZE:-true}"
REMOVE_OBSOLETE_AND_OLD="${REMOVE_OBSOLETE_AND_OLD:-true}"
AUTOMATIC_BY_MEMORY="${AUTOMATIC_BY_MEMORY:-true}"
MEMORY_RESERVED="${MEMORY_RESERVED:-0}"
# ACTION=get downloads+verifies fit, ACTION=rm unloads (see header note on
# disk deletion not being available via the lms CLI)
ACTION="${ACTION:-get}"

INCLUDE_XSMALL="${INCLUDE_XSMALL:-false}"
INCLUDE_SMALL="${INCLUDE_SMALL:-false}"
INCLUDE_MEDIUM="${INCLUDE_MEDIUM:-false}"
INCLUDE_LARGE="${INCLUDE_LARGE:-false}"
INCLUDE_XLARGE="${INCLUDE_XLARGE:-false}"
INCLUDE_MEGA="${INCLUDE_MEGA:-false}"

# prefer MLX (Apple Silicon native, ~30% faster than GGUF/ollama per the v2
# script's own comment) over GGUF where a build exists; -g flips this off
PREFER_MLX="${PREFER_MLX:-true}"

OPTIND=1
export FLAGS="${FLAGS:-""}"

while getopts "hdvagfnzrxu012345" opt; do
	case "$opt" in
	h)
		cat <<EOF
Installs LM Studio models (via the lms CLI) and unloads obsolete ones.
We do not download models if we have less than 20% disk free unless
-f is set. Unlike Ollama, this uses "lms load --estimate-only" to check
whether a model+context actually fits your machine instead of a static
lookup table, so the fit check is always current.

usage: $SCRIPTNAME [ flags ]
flags:
	-h help
	-v $(! $VERBOSE || echo "no ")verbose output
	-d $(! $DEBUGGING || echo "no ")debugging

	models install parameters
	-a $(! $AUTOMATIC_BY_MEMORY || echo "do not ")automatically install models based on system memory
	-g $($PREFER_MLX && echo "do not " || echo "")prefer MLX format over GGUF (default: prefer MLX)
	-f $(! $FORCE || echo "do not")force download even if disk larger than (default DISK_MAX=$DISK_MAX)
	-n $(! $DRYRUN || echo "do not")dry run the commands
	-z $(! $SHOW_SIZE || echo "do not ")show size of the largest models
	-r $(! $REMOVE_OBSOLETE_AND_OLD || echo "do not ")unload obsolete models (lms has no CLI verb to delete from disk)
	-x storage location note only, lms does not support relocating it (default: $LMS_MODELS_DIR)
	-u $([[ $ACTION == get ]] || echo "un")install models (unload, since lms cannot delete from disk)

	-5 $(! $INCLUDE_MEGA || echo "do not ")pull 60B+ parameter models (even if you do not have 256GB+ RAM)
	-4 $(! $INCLUDE_XLARGE || echo "do not ")pull 32-60B parameter models (even if you do not have 128GB+ RAM)
	-3 $(! $INCLUDE_LARGE || echo "do not ")pull 20-32B parameter models (even if you do not have 64GB+ RAM)
	-2 $(! $INCLUDE_MEDIUM || echo "do not ")pull 10-20B parameter models (even if you do not have 32GB+ RAM)
	-1 $(! $INCLUDE_SMALL || echo "do not ")pull 4-10B parameter models (even if you do not have 16GB+ RAM)
	-0 $(! $INCLUDE_XSMALL || echo "do not ")pull <=4B parameter models (even if you do not have 8GB+ RAM)

example: install medium and large models manually, verbose
	$SCRIPTNAME -v -2 -3

follow-up (out of scope here): litellm config.yaml does not yet register
LM Studio's OpenAI-compatible server ($LM_STUDIO_API_BASE) as a provider
the way litellm-sync.sh:584 registers Ollama's "ollama-local" block.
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
	a)
		AUTOMATIC_BY_MEMORY="$($AUTOMATIC_BY_MEMORY && echo false || echo true)"
		;;
	g)
		PREFER_MLX="$($PREFER_MLX && echo false || echo true)"
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		;;
	n)
		DRYRUN="$($DRYRUN && echo false || echo true)"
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
		INCLUDE_XSMALL="$($INCLUDE_XSMALL && echo false || echo true)"
		;;
	1)
		INCLUDE_SMALL="$($INCLUDE_SMALL && echo false || echo true)"
		;;
	2)
		INCLUDE_MEDIUM="$($INCLUDE_MEDIUM && echo false || echo true)"
		;;
	3)
		INCLUDE_LARGE="$($INCLUDE_LARGE && echo false || echo true)"
		;;
	4)
		INCLUDE_XLARGE="$($INCLUDE_XLARGE && echo false || echo true)"
		;;
	5)
		INCLUDE_MEGA="$($INCLUDE_MEGA && echo false || echo true)"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh

# https://lmstudio.ai/docs/cli
#
# Curated 2026 LM Studio catalog, tiered by parameter count / RAM needed.
# Entries confirmed present via `lms ls` on this machine (source of truth)
# plus well-known catalog siblings (embedding model). Model keys are
# "owner/repo-name" the way `lms get`/`lms load` expect, NOT Ollama's
# "name:tag" format. Desired context length (tokens) per tier is used as
# the -c argument to `lms load --estimate-only` below; it is a target, not
# a guarantee — the estimate call is the actual gate.
#
# We deliberately do NOT port MODEL_MEM/MODEL_CONTEXT/MODEL_CONTEXT_MEM
# static GB tables from install-models.v2.sh. Those hand-measured numbers
# go stale; `lms load --estimate-only` recomputes the real answer for the
# exact model + context + hardware every run.

log_verbose "Extra small <=4B models, requires >=8GB RAM"
MODEL_XSMALL=(
	google/gemma-4-e2b        # 4.6B, 4.41 GB
	nvidia/nemotron-3-nano-4b # 4.0B, 2.84 GB
)
MODEL_XSMALL_CONTEXT=8192

log_verbose "Small 4-10B models, requires >=16GB RAM"
MODEL_SMALL=(
	google/gemma-4-e4b     # 7.5B, 6.33 GB
	google/gemma-4-12b-qat # 12B, 7.15 GB (qat quant keeps this in the small tier by footprint)
)
MODEL_SMALL_CONTEXT=16384

log_verbose "Medium 10-20B models, requires >=32GB RAM"
MODEL_MEDIUM=(
	google/gemma-4-26b-a4b-qat # 26B-A4B, 15.64 GB
)
MODEL_MEDIUM_CONTEXT=32768

log_verbose "Large 20-32B models, requires >=64GB RAM"
MODEL_LARGE=(
	google/gemma-4-26b-a4b      # 26B-A4B, 17.99 GB
	qwen/qwen3.6-27b            # 27B, 17.48 GB
	nvidia/nemotron-3-nano      # 30B, 17.79 GB
	zai-org/glm-4.7-flash       # 30B, 24.36 GB
	qwen/qwen3.6-35b-a3b        # 35B-A3B, 22.07 GB
	google/gemma-4-31b          # 31B, 19.89 GB
	nvidia/nemotron-3-nano-omni # 30B-A3B, 26.10 GB
)
MODEL_LARGE_CONTEXT=32768

log_verbose "Extra large 60B+ models, requires >=128GB RAM"
MODEL_XLARGE=(
	qwen/qwen3-coder-next # 80B, 44.86 GB
)
MODEL_XLARGE_CONTEXT=65536

log_verbose "Mega models, requires >=256GB RAM"
MODEL_MEGA=()
MODEL_MEGA_CONTEXT=65536

# baseline models always installed regardless of tier flags
MODEL=(
	text-embedding-nomic-embed-text-v1.5 # embedding, 84.11 MB
)
MODEL_CONTEXT_DEFAULT=8192

# models known to be obsolete/superseded; unloaded (not deleted, lms has no
# disk-delete CLI verb — see header note) when -r is set
MODEL_REMOVE=()

if $AUTOMATIC_BY_MEMORY; then
	log_verbose "Automatic model load by memory"
	MEMORY="$(util_gpu_memory)"
	log_verbose "MEMORY=${MEMORY}GB MEMORY_RESERVED=$MEMORY_RESERVED"
	# cascading tiers, same shape as install-models.v2.sh:1036-1065
	if ((MEMORY >= 8)); then
		INCLUDE_XSMALL=true
		if ((MEMORY >= 16)); then
			INCLUDE_SMALL=true
			if ((MEMORY >= 32)); then
				INCLUDE_MEDIUM=true
				if ((MEMORY >= 64)); then
					INCLUDE_LARGE=true
					if ((MEMORY >= 128)); then
						INCLUDE_XLARGE=true
						if ((MEMORY >= 256)); then
							INCLUDE_MEGA=true
						fi
					fi
				fi
			fi
		fi
	fi
	log_verbose "automatic sets INCLUDE_XSMALL=$INCLUDE_XSMALL INCLUDE_SMALL=$INCLUDE_SMALL INCLUDE_MEDIUM=$INCLUDE_MEDIUM INCLUDE_LARGE=$INCLUDE_LARGE INCLUDE_XLARGE=$INCLUDE_XLARGE INCLUDE_MEGA=$INCLUDE_MEGA"
fi

MODEL_LIST=("${MODEL[@]}")
declare -A MODEL_CONTEXT_WANT=()
for m in "${MODEL[@]}"; do MODEL_CONTEXT_WANT["$m"]=$MODEL_CONTEXT_DEFAULT; done
if $INCLUDE_XSMALL; then
	log_verbose "Include extra small models"
	MODEL_LIST+=("${MODEL_XSMALL[@]}")
	for m in "${MODEL_XSMALL[@]}"; do MODEL_CONTEXT_WANT["$m"]=$MODEL_XSMALL_CONTEXT; done
fi
if $INCLUDE_SMALL; then
	log_verbose "Include small models"
	MODEL_LIST+=("${MODEL_SMALL[@]}")
	for m in "${MODEL_SMALL[@]}"; do MODEL_CONTEXT_WANT["$m"]=$MODEL_SMALL_CONTEXT; done
fi
if $INCLUDE_MEDIUM; then
	log_verbose "Include medium models"
	MODEL_LIST+=("${MODEL_MEDIUM[@]}")
	for m in "${MODEL_MEDIUM[@]}"; do MODEL_CONTEXT_WANT["$m"]=$MODEL_MEDIUM_CONTEXT; done
fi
if $INCLUDE_LARGE; then
	log_verbose "Include large models"
	MODEL_LIST+=("${MODEL_LARGE[@]}")
	for m in "${MODEL_LARGE[@]}"; do MODEL_CONTEXT_WANT["$m"]=$MODEL_LARGE_CONTEXT; done
fi
if $INCLUDE_XLARGE; then
	log_verbose "Include extra large models"
	MODEL_LIST+=("${MODEL_XLARGE[@]}")
	for m in "${MODEL_XLARGE[@]}"; do MODEL_CONTEXT_WANT["$m"]=$MODEL_XLARGE_CONTEXT; done
fi
if $INCLUDE_MEGA; then
	log_verbose "Include mega models"
	MODEL_LIST+=("${MODEL_MEGA[@]}")
	for m in "${MODEL_MEGA[@]}"; do MODEL_CONTEXT_WANT["$m"]=$MODEL_MEGA_CONTEXT; done
fi

# usage: lms_fits model-key context-length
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
lms_fits() {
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

# usage: lms_downloaded model-key
lms_downloaded() {
	lms ls --json 2>/dev/null | jq -e --arg m "$1" '.[] | select(.modelKey == $m or .path == $m)' >/dev/null 2>&1
}

# usage: lms_action [ get | rm ] models...
lms_action() {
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
			if ! lms_downloaded "$model"; then
				log_verbose "$model already not on disk"
				continue
			fi
			if $DRYRUN; then
				log_verbose "dry run: would unload $model"
				continue
			fi
			if ! lms unload "$model" >/dev/null 2>&1; then
				log_verbose "$model was not loaded"
			fi
			log_warning "$model unloaded but not deleted from disk: lms has no CLI verb to delete a downloaded model, remove it manually via the LM Studio app or under $LMS_MODELS_DIR"
			continue
		fi

		# action == get
		DISK_USED="$(util_disk_used)"
		log_verbose "lms_action: FORCE=$FORCE action=$action DISK_USED=$DISK_USED DISK_MAX=$DISK_MAX"
		if $DRYRUN || ((DISK_USED > DISK_MAX)) && ! $FORCE; then
			log_verbose "dry run or cannot download $model: ${DISK_USED}% used at most ${DISK_MAX}% allowed"
			continue
		fi

		if ! lms_downloaded "$model"; then
			log_verbose "downloading $model (PREFER_MLX=$PREFER_MLX)"
			if $PREFER_MLX && lms get "$model" --mlx -y >/dev/null 2>&1; then
				: # MLX build downloaded, Apple Silicon native, ~30% faster than GGUF/ollama
			elif ! lms get "$model" -y; then
				log_warning "failed to download $model"
				continue
			fi
		fi

		context="${MODEL_CONTEXT_WANT[$model]:-$MODEL_CONTEXT_DEFAULT}"
		log_verbose "checking $model fits at context=$context via lms load --estimate-only"
		if lms_fits "$model" "$context"; then
			log_verbose "$model fits at context=$context"
		else
			log_warning "$model does not fit at context=$context on this machine (see 'lms load $model -c $context --estimate-only -y'); leaving it downloaded but not loading it — consider a smaller tier (-0..-4) or a shorter context"
			lms unload "$model" >/dev/null 2>&1 || true
		fi
	done
}

if [[ ! -d $LMS_MODELS_DIR ]]; then
	log_warning "LM Studio models directory $LMS_MODELS_DIR not found, is LM Studio installed?"
fi

if ! pgrep -f "LM Studio" >/dev/null && ! command -v lms >/dev/null; then
	log_warning "LM Studio / lms not running or not installed"
fi

log_verbose "testing to unload obsolete models (REMOVE_OBSOLETE_AND_OLD=$REMOVE_OBSOLETE_AND_OLD)"
if $REMOVE_OBSOLETE_AND_OLD && ((${#MODEL_REMOVE[@]} > 0)); then
	log_verbose "Unloading deprecated models ${MODEL_REMOVE[*]}"
	lms_action rm "${MODEL_REMOVE[@]}"
fi

log_verbose "$ACTION on ${MODEL_LIST[*]}"
lms_action "$ACTION" "${MODEL_LIST[@]}"

if $SHOW_SIZE; then
	log_verbose "Show local LM Studio models and sizes"
	lms ls
fi
