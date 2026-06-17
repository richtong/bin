#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Tail all AI stack sidecar logs. Ctrl-C to stop.
## Renamed from ai-log (confusing with ai-logs which pushes to MLflow).
## Ported from lib/include.ai.mk ai-log target.
##
## Usage: logs-watch.sh
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
WS_DIR="${WS_DIR:-$HOME/ws}"
TNE_LOG_DIR="${TNE_LOG_DIR:-$WS_DIR/logs}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
KTAP_PORT="${KTAP_PORT:-8888}"

mkdir -p "$TNE_LOG_DIR"
echo "Tailing logs from $TNE_LOG_DIR — Ctrl-C to stop"
tail -f \
	"$TNE_LOG_DIR/sidecar-$LITELLM_PORT.log" \
	"$TNE_LOG_DIR/sidecar-$MLFLOW_PORT.log" \
	"$TNE_LOG_DIR/sidecar-$KTAP_PORT.log" \
	"$TNE_LOG_DIR/ktap.log" \
	"$TNE_LOG_DIR/tne-engine.log" \
	2>/dev/null || echo "(no log files yet — run: start-ai.sh)"
