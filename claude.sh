#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
# Runs claude with different providers
#
## @author Rich Tong
## @returns 0 on success
#
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

KIMI_K2="${KIMI_K2:-false}"
QWEN3_CODER="${QWEN3_CODER:-false}"

OPTIND=1
while getopts "hdvkq" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Run Claude code with different providers
			usage: $SCRIPTNAME [ flags ] -- [ claude options ]
			   All arguments after -- are passed directly to claude.
			flags:
				-h help
				-d $($DEBUGGING && echo "no ")debugging
				-v $($VERBOSE && echo "not ")verbose
				-k $($KIMI_K2 && echo "no ")Moonshot Kimi K2
				-q $($QWEN3_CODER && echo "no ")Alibaba Qwen3 Coder

		EOF
		exit 0
		;;
	d)
		# invert the variable when flag is set
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;&
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		# add the -v which works for many commands
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	k)
		KIMI_K2="$($KIMI_K2 && echo false || echo true)"
		export KIMI_K2
		;;
	q)
		QWEN3_CODER="$($QWEN3_CODER && echo false || echo true)"
		export QWEN3_CODER
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-util.sh

if $VERBOSE && (($# > 0)); then
	log_verbose "Passing arguments to claude: $*"
fi

if $KIMI_K2; then
	# https://www.youtube.com/watch?v=EkNfythQNRg
	export ANTHROPIC_BASE_URL="https://api.moonshot.ai/anthropic"
	export ANTHROPIC_AUTH_TOKEN="$MOONSHOT_API_KEY"
	log_warning "if any mcp servers are not function, kimi will fail"

elif $QWEN3_CODER; then
	# https://x.com/zhouwenmeng/status/1947866747668775407
	export ANTHROPIC_BASE_URL="https://dashscope-intl.aliyuncs.com/api/v2/apps/claude-code-proxy"
	export ANTHROPIC_AUTH_TOKEN="$ALIBABA_API_KEY"
fi

# Workaround: pre-start claude-mem worker daemon before Claude Code launches.
# On cold start, claude-mem's aggressiveStartupCleanup() kills its own parent
# hook process (github.com/thedotmack/claude-mem/issues/1426), causing empty
# context. Pre-starting the daemon avoids this race condition.
CLAUDE_MEM_ROOT="$HOME/.claude/plugins/cache/thedotmack/claude-mem"
if [[ -d "$CLAUDE_MEM_ROOT" ]]; then
	CLAUDE_MEM_VER=$(find "$CLAUDE_MEM_ROOT" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | sort -V | tail -1)/
	if [[ -n "$CLAUDE_MEM_VER" && -f "${CLAUDE_MEM_VER}scripts/worker-service.cjs" ]]; then
		log_verbose "Pre-starting claude-mem worker daemon"
		node "${CLAUDE_MEM_VER}scripts/bun-runner.js" \
			"${CLAUDE_MEM_VER}scripts/worker-service.cjs" start >/dev/null 2>&1 || true
	fi
fi

claude "$@"

# Cleanup: kill claude-mem daemon if no other Claude sessions remain
# Each MCP server instance uses ~89MB and the daemon+chroma use ~850MB
if [[ -d "$CLAUDE_MEM_ROOT" ]] && ! pgrep -x claude >/dev/null 2>&1; then
	log_verbose "No remaining Claude sessions, stopping claude-mem daemon"
	pkill -f "worker-service.cjs --daemon" 2>/dev/null || true
	pkill -f "chroma-mcp.*claude-mem" 2>/dev/null || true
fi
