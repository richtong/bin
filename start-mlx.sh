#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start MLX inference server (Apple Silicon) in the background.
## Ported from lib/include.ai.mk mlx target.
##
## Usage: start-mlx.sh [--wait] [-v]
##   --wait  Block until MLX server is ready (default: fire-and-forget)
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
MLX_PORT="${MLX_PORT:-9000}"
WS_DIR="${WS_DIR:-$HOME/ws}"
TNE_LOG_DIR="${TNE_LOG_DIR:-$WS_DIR/logs}"
HF_HUB_CACHE="${HF_HUB_CACHE:-$HOME/.cache/huggingface/hub}"
# GLM-4.5-Air-4bit snapshot — override MLX_MODEL to point at a different
# HF_HUB_CACHE snapshot dir without editing this script.
MLX_MODEL="${MLX_MODEL:-$HF_HUB_CACHE/models--mlx-community--GLM-4.5-Air-4bit/snapshots/60837794f3caafc4682dd1a9188a82c55a9100ef}"
VERBOSE="${VERBOSE:-false}"
WAIT=false

while [[ $# -gt 0 ]]; do
	case "$1" in
	--wait) WAIT=true ;;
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

if nc -z localhost "$MLX_PORT" 2>/dev/null; then
	log "mlx already running on :$MLX_PORT"
	exit 0
fi

if ! command -v mlx_lm.server >/dev/null 2>&1; then
	echo "mlx_lm.server not found — install with: pip install mlx-lm" >&2
	exit 1
fi

if [[ ! -d "$MLX_MODEL" ]]; then
	echo "MLX model snapshot not found: $MLX_MODEL" >&2
	exit 1
fi

mkdir -p "$TNE_LOG_DIR"
log "Starting mlx on :$MLX_PORT..."
setsid bash -c "
	mlx_lm.server --port $MLX_PORT --model '$MLX_MODEL' \
		</dev/null >>$TNE_LOG_DIR/mlx.log 2>&1
" &>/dev/null &

if $WAIT; then
	timeout=90
	until nc -z localhost "$MLX_PORT" 2>/dev/null; do
		sleep 1
		timeout=$((timeout - 1))
		[[ $timeout -gt 0 ]] || {
			echo "mlx did not start within 90s — check $TNE_LOG_DIR/mlx.log" >&2
			exit 1
		}
	done
	log "mlx ready on :$MLX_PORT"
fi
