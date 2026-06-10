#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start MLflow tracking server in the background (double-fork, no wait).
## Ported from lib/include.ai.mk mlflow-start target.
##
## Usage: start-mlflow.sh [--wait] [-v]
##   --wait  Block until MLflow is ready (default: fire-and-forget)
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
WS_DIR="${WS_DIR:-$HOME/ws}"
TNE_LOG_DIR="${TNE_LOG_DIR:-$WS_DIR/logs}"
MLFLOW_DIR="${MLFLOW_DIR:-$WS_DIR/db/mlflow}"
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

if nc -z localhost "$MLFLOW_PORT" 2>/dev/null; then
	log "mlflow already running on :$MLFLOW_PORT"
	exit 0
fi

if ! command -v mlflow >/dev/null 2>&1 && ! uvx mlflow --version >/dev/null 2>&1; then
	echo "mlflow not installed — run: install-ai.sh" >&2
	exit 1
fi

mkdir -p "$MLFLOW_DIR/artifacts" "$TNE_LOG_DIR"
_cmd=$(command -v mlflow 2>/dev/null || echo "uvx mlflow")
log "Starting mlflow ($MLFLOW_PORT)..."
setsid bash -c "
	$_cmd server \
		--host 127.0.0.1 --port $MLFLOW_PORT \
		--backend-store-uri sqlite:///$MLFLOW_DIR/mlflow.db \
		--default-artifact-root $MLFLOW_DIR/artifacts \
		</dev/null >>$TNE_LOG_DIR/mlflow.log 2>&1
" &>/dev/null &

if $WAIT; then
	timeout=60
	until nc -z localhost "$MLFLOW_PORT" 2>/dev/null; do
		sleep 1
		timeout=$((timeout - 1))
		[[ $timeout -gt 0 ]] || {
			echo "mlflow did not start within 60s" >&2
			exit 1
		}
	done
	log "mlflow ready on :$MLFLOW_PORT"
fi
