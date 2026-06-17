#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Stop LiteLLM proxy — kills all litellm processes by port and name.
## WHY bin/litellm not litellm: postgres workers inherit the DB name "litellm"
## so pkill -f litellm would kill postgres workers. bin/litellm is CLI-only.
## Ported from lib/include.ai.mk litellm.stop target.
##
## Usage: litellm-stop.sh
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
LITELLM_PORT="${LITELLM_PORT:-4000}"

lsof -ti :"$LITELLM_PORT" -sTCP:LISTEN 2>/dev/null | xargs kill 2>/dev/null || true
pkill -f "bin/litellm" 2>/dev/null || true
sleep 1
pkill -9 -f "bin/litellm" 2>/dev/null || true
echo "litellm stopped"
