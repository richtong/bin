#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Show PLAN provider key status — which env vars are set and where to get missing ones.
## For API key validity (curl test), use check-ai-keys.sh.
## Ported from lib/include.ai.mk ai-keys target.
##
## Usage: show-keys.sh
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
KIMI_CLAUDE_PROXY_PORT="${KIMI_CLAUDE_PROXY_PORT:-3457}"

check_var() {
	local var="$1" hint="$2"
	if [[ -n "${!var:-}" ]]; then
		printf "  %-28s ✓ set\n" "$var"
	else
		printf "  %-28s ✗ missing — %s\n" "$var" "$hint"
	fi
}

echo "══ PLAN provider keys (set in .envrc or 1Password) ══════"
check_var Z_AI_PLAN_KEY "z.ai → account → API Keys"
check_var MINIMAX_PLAN_KEY "platform.minimax.io/subscribe/token-plan"
check_var ALIBABA_PLAN_KEY "bailian.console.aliyun.com → API Keys"
check_var LITELLM_MASTER_KEY "generate random, set in 1Password"

echo ""
echo "══ PLAN providers requiring OAuth (no API key) ══════════"
if cliproxyapi status 2>/dev/null | grep -q authenticated; then
	printf "  %-28s ✓ authenticated\n" "Gemini (CLIProxyAPI)"
else
	printf "  %-28s ✗ run: make ai-auth PROVIDER=gemini\n" "Gemini (CLIProxyAPI)"
fi
if nc -z localhost "$KIMI_CLAUDE_PROXY_PORT" 2>/dev/null; then
	printf "  %-28s ✓ running :$KIMI_CLAUDE_PROXY_PORT\n" "Kimi (claude-code-proxy)"
else
	printf "  %-28s ✗ run: make ai\n" "Kimi (claude-code-proxy)"
fi
