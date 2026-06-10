#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Push Claude Code session logs to MLflow tracking server.
## Renamed from ai-logs (confusing with ai-log which tails logs).
## Ported from lib/include.ai.mk ai-logs target.
##
## Usage: logs-push.sh
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
WS_DIR="${WS_DIR:-$HOME/ws}"
MLFLOW_LOG_SCRIPT="${MLFLOW_LOG_SCRIPT:-$SCRIPT_DIR/../sys/tne-plugins/plugins/tne/skills/cai-opt5-install-ai-stack/scripts/push-logs-to-mlflow.py}"

if [[ ! -f "$MLFLOW_LOG_SCRIPT" ]]; then
	echo "push-logs-to-mlflow.py not found at $MLFLOW_LOG_SCRIPT" >&2
	exit 1
fi
uv run "$MLFLOW_LOG_SCRIPT"
