#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Open AI stack service UIs and provider billing dashboards in Chrome.
## Ported from lib/include.ai.mk ai-open target.
## Once-per-session guard: stamp file in /tmp, resets on reboot.
##
## Usage: open-ai.sh [--force] [-v]
##   --force  Open even if already opened this session
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
LITELLM_PORT="${LITELLM_PORT:-4000}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
TEMPORAL_UI_PORT="${TEMPORAL_UI_PORT:-8233}"
# CCR_PORT="${CCR_PORT:-3000}" # DEPRECATED 2026-10-19 — CCR only has a live consumer via
# claude-squad's ccr-code shim, which is itself disabled. Re-enable together if claude-squad returns.
KTAP_PORT="${KTAP_PORT:-8888}"
LLS_PORT="${LLS_PORT:-8081}"
AI_OPEN_STAMP="${AI_OPEN_STAMP:-/tmp/.make-ai-open-$(id -u)}"
FORCE=false

while [[ $# -gt 0 ]]; do
	case "$1" in
	--force) FORCE=true ;;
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

if [[ -f "$AI_OPEN_STAMP" ]] && ! $FORCE; then
	echo "  (UIs already opened this session — use --force to reopen)"
	exit 0
fi

open_if_up() { nc -z localhost "$1" 2>/dev/null && open -a "Google Chrome" "$2" || true; }

open_if_up "$LITELLM_PORT" "http://localhost:$LITELLM_PORT/ui"
open_if_up "$MLFLOW_PORT" "http://localhost:$MLFLOW_PORT"
open_if_up "$TEMPORAL_UI_PORT" "http://localhost:$TEMPORAL_UI_PORT"
# open_if_up "$CCR_PORT" "http://localhost:$CCR_PORT" # DEPRECATED 2026-10-19 — see CCR_PORT decl above
open_if_up "$KTAP_PORT" "http://localhost:$KTAP_PORT"
open_if_up "$LLS_PORT" "http://localhost:$LLS_PORT/"

open -a "Google Chrome" \
	"https://console.anthropic.com/settings/usage" \
	"https://platform.openai.com/usage" \
	"https://platform.moonshot.cn/console/account" \
	"https://aistudio.google.com/app/usage?timeRange=last-28-days" \
	"https://z.ai/manage-apikey/billing" \
	"https://platform.minimax.io/user-center/payment/token-plan" \
	"https://platform.deepseek.com/usage" \
	"https://openrouter.ai/activity" \
	"https://console.groq.com/settings/usage" \
	"https://cloud.cerebras.ai/platform/usage" \
	"https://dashscope.console.aliyun.com/billing" || true

touch "$AI_OPEN_STAMP"
