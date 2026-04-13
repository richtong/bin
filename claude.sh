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

# Ensure required plugins, marketplaces, and settings are present before launch.
# Silently repairs drift caused by settings.json resets or cache wipes (e.g. after
# Claude Code auto-updates). install-claude.sh owns initial setup; this owns repair.
CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"
SETTINGS_FILE="$CLAUDE_DIR/settings.json"
[[ -f "$SETTINGS_FILE" ]] || echo '{}' >"$SETTINGS_FILE"

# Fix enabledPlugins — restore any missing required plugins
declare -a REQUIRED_PLUGINS=(
	"tne@tne-plugins"
	"ralph-tne@tne-plugins"
	"claude-mem@thedotmack"
)
for plugin in "${REQUIRED_PLUGINS[@]}"; do
	if ! jq -e --arg p "$plugin" '.enabledPlugins[$p] == true' "$SETTINGS_FILE" >/dev/null 2>&1; then
		log_verbose "enabledPlugins missing $plugin — restoring"
		jq --arg p "$plugin" '.enabledPlugins //= {} | .enabledPlugins[$p] = true' \
			"$SETTINGS_FILE" >"$SETTINGS_FILE.tmp" && mv "$SETTINGS_FILE.tmp" "$SETTINGS_FILE"
	fi
done

# Fix statusLine — restore if missing
if ! jq -e '.statusLine' "$SETTINGS_FILE" >/dev/null 2>&1; then
	log_verbose "statusLine missing — restoring"
	jq --arg cmd "bash $CLAUDE_DIR/statusline-command.sh" \
		'.statusLine = {"type": "command", "command": $cmd}' \
		"$SETTINGS_FILE" >"$SETTINGS_FILE.tmp" && mv "$SETTINGS_FILE.tmp" "$SETTINGS_FILE"
fi

# Ensure marketplaces exist
declare -A REQUIRED_MARKETPLACES=(
	["tne-plugins"]="tne-ai/tne-plugins"
	["thedotmack"]="thedotmack/claude-mem"
)
for name in "${!REQUIRED_MARKETPLACES[@]}"; do
	if [[ ! -d "$CLAUDE_DIR/plugins/marketplaces/$name" ]]; then
		log_verbose "Marketplace $name missing — adding ${REQUIRED_MARKETPLACES[$name]}"
		claude plugin marketplace add "${REQUIRED_MARKETPLACES[$name]}" >/dev/null 2>&1 ||
			log_warning "marketplace $name failed to add"
	fi
done

# Ensure plugin caches exist — install if wiped
declare -A REQUIRED_PLUGIN_CACHES=(
	["tne-plugins/tne"]="tne@tne-plugins"
	["tne-plugins/ralph-tne"]="ralph-tne@tne-plugins"
	["thedotmack/claude-mem"]="claude-mem@thedotmack"
)
for cache_path in "${!REQUIRED_PLUGIN_CACHES[@]}"; do
	if [[ ! -d "$CLAUDE_DIR/plugins/cache/$cache_path" ]]; then
		log_verbose "Plugin cache missing for $cache_path — installing ${REQUIRED_PLUGIN_CACHES[$cache_path]}"
		claude plugin install "${REQUIRED_PLUGIN_CACHES[$cache_path]}" >/dev/null 2>&1 ||
			log_warning "plugin ${REQUIRED_PLUGIN_CACHES[$cache_path]} failed to install"
	fi
done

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

# claude-mem context injection settings
# Keep at 0/false to prevent claude-mem from injecting observations into context
export CLAUDE_MEM_CONTEXT_OBSERVATIONS="${CLAUDE_MEM_CONTEXT_OBSERVATIONS:-0}"
export CLAUDE_MEM_CONTEXT_FULL_COUNT="${CLAUDE_MEM_CONTEXT_FULL_COUNT:-0}"
export CLAUDE_MEM_CONTEXT_SESSION_COUNT="${CLAUDE_MEM_CONTEXT_SESSION_COUNT:-0}"
export CLAUDE_MEM_CONTEXT_SHOW_LAST_SUMMARY="${CLAUDE_MEM_CONTEXT_SHOW_LAST_SUMMARY:-false}"
export CLAUDE_MEM_CONTEXT_SHOW_TERMINAL_OUTPUT="${CLAUDE_MEM_CONTEXT_SHOW_TERMINAL_OUTPUT:-false}"

claude "$@"

# Cleanup: kill claude-mem daemon if no other Claude sessions remain
# Each MCP server instance uses ~89MB and the daemon+chroma use ~850MB
if [[ -d "$CLAUDE_MEM_ROOT" ]] && ! pgrep -x claude >/dev/null 2>&1; then
	log_verbose "No remaining Claude sessions, stopping claude-mem daemon"
	pkill -f "worker-service.cjs --daemon" 2>/dev/null || true
	pkill -f "chroma-mcp.*claude-mem" 2>/dev/null || true
fi
