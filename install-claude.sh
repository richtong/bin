#!/usr/bin/env bash
## nstvim: set noet ts=4 sw=4:
##
## install Claude Code plugins, marketplaces, MCP servers, and configuration
##
#
## ##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"

FORCE="${FORCE:-false}"

SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Claude Code plugins, marketplaces, MCP servers, and config
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
			           -f $(! $FORCE || echo "no ")force update of JSON config files
		EOF
		exit 0
		;;
	d)
		# invert the variable when flag is set
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		# add the -v which works for many commands
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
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

CLAUDE_DIR="${CLAUDE_DIR:-$HOME/.claude}"

# ───────────────────────────────────────────────────────────────────
# Step 1: Install Claude packages via brew
# ───────────────────────────────────────────────────────────────────
CLAUDE_PACKAGE=(
	auto-claude # autonomous multi-session AI coding GUI
	claude      # Anthropic's Claude AI desktop app
	claude-code # Claude Code CLI — terminal-based AI coding assistant
	# claude-squad # DEPRECATED 2026-10-19 — manage multiple AI agents in separate worktrees (cs).
	# Disabled, not removed (r-cai-fleet145-disable-dont-delete): was the only live consumer of
	# the CCR config below via the ccr-code shim. Re-enable both together if claude-squad returns.
)
log_verbose "Installing Claude packages: ${CLAUDE_PACKAGE[*]}"
package_install "${CLAUDE_PACKAGE[@]}"
if ! command -v claude &>/dev/null; then
	log_warning "claude CLI not found after install — skipping Claude Code configuration"
	exit 0
fi
log_verbose "Claude Code CLI found: $(command -v claude)"

# ───────────────────────────────────────────────────────────────────
# Step 2: macOS process limits for Claude Code
# ───────────────────────────────────────────────────────────────────
if in_os mac; then
	log_verbose "Increase macOS process limits for Claude Code and development tools"
	log_verbose "kern.maxproc is already at macOS compiled-in ceiling (~4000-5000)"
	log_verbose "ulimit -u soft limit (default ~2666) is the actual bottleneck"
	# ulimit is per-process and not exportable, so set in each shell's rc file
	# cannot use login profile (.zprofile/.profile) as ulimit -H is unreliable there
	if ! config_mark "$(config_profile_nonexportable_zsh)" "# " "" "Claude Code ulimit"; then
		config_add "$(config_profile_nonexportable_zsh)" <<-'EOF'
			# raise process soft limit to hard limit for Claude Code and dev tools
			ulimit -u "$(ulimit -Hu)" 2>/dev/null
		EOF
	fi
	if ! config_mark "$(config_profile_nonexportable_bash)" "# " "" "Claude Code ulimit"; then
		config_add "$(config_profile_nonexportable_bash)" <<-'EOF'
			# raise process soft limit to hard limit for Claude Code and dev tools
			ulimit -u "$(ulimit -Hu)" 2>/dev/null
		EOF
	fi
fi

# ───────────────────────────────────────────────────────────────────
# Step 3: Claude Code experimental features
# ───────────────────────────────────────────────────────────────────
# https://code.claude.com/docs/en/agent-teams
# https://code.claude.com/docs/en/settings
# CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS: research preview for agent teams
# ENABLE_TOOL_SEARCH: on-demand MCP tool loading (GA replacement for
#   deprecated ENABLE_EXPERIMENTAL_MCP_CLI). "auto" activates when MCP tool
#   definitions exceed 10% of context window. Saves 85-95% token overhead.
#   the auto is a default
#   https://code.claude.com/docs/en/mcp#scale-with-mcp-tool-search
# SLASH_COMMAND_TOOL_CHAR_BUDGET: allow slash command autocompletion in Claude
#   Code when too many skills exceed the default 2% context buffer limit
# Note: these are also set in settings.json env by tne-plugins install-plugins.sh.
# The shell profile export ensures they work for non-Claude-Code uses too.
log_verbose "Enable Claude Code experimental features in login profile"
if ! config_mark "$(config_profile)" "# " "" "Claude Code experimental"; then
	config_add "$(config_profile)" <<-'EOF'
		export CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1
		export SLASH_COMMAND_TOOL_CHAR_BUDGET=65536
		# Marketplace resilience: fall back to cached marketplace on git pull failure
		# (transient network errors, GitHub rate-limits, DNS hiccups)
		export CLAUDE_CODE_PLUGIN_KEEP_MARKETPLACE_ON_FAILURE=1
		# Fail fast on marketplace git operations (default 120s causes long hangs)
		export CLAUDE_CODE_PLUGIN_GIT_TIMEOUT_MS=30000
		# Prevent git from blocking on credential prompts when there is no TTY
		export GIT_TERMINAL_PROMPT=0
		# Route subagents to Sonnet by default (5x cheaper than Opus, <2% quality gap).
		# Opus is reserved for the main interactive session. Override per-session:
		#   export CLAUDE_CODE_SUBAGENT_MODEL=claude-opus-4-7
		[[ -v CLAUDE_CODE_SUBAGENT_MODEL ]] || export CLAUDE_CODE_SUBAGENT_MODEL="claude-sonnet-4-6"
		# Prevent auto-upgrade to sonnet[1m] — requires usage credits outside Max plan (DISABLE_1M_CONTEXT=1)
		[[ -v CLAUDE_CODE_DISABLE_1M_CONTEXT ]] || export CLAUDE_CODE_DISABLE_1M_CONTEXT=1
	EOF
fi

log_verbose "Set claude-mem context injection vars in login profile"
if ! config_mark "$(config_profile)" "# " "" "claude-mem context"; then
	config_add "$(config_profile)" <<-'EOF'
		# claude-mem context injection — disabled because TNE-CONTEXT (TNE-CONTEXT/*.md files
		# written by the TNE fleet) does the hard work of persisting session context.
		# claude-mem observations are still recorded; they just aren't auto-injected into
		# the system prompt on SessionStart (use /mem-search or get_observations to query).
		[[ -v CLAUDE_MEM_CONTEXT_OBSERVATIONS ]] || export CLAUDE_MEM_CONTEXT_OBSERVATIONS="0"
		[[ -v CLAUDE_MEM_CONTEXT_FULL_COUNT ]] || export CLAUDE_MEM_CONTEXT_FULL_COUNT="0"
		[[ -v CLAUDE_MEM_CONTEXT_SESSION_COUNT ]] || export CLAUDE_MEM_CONTEXT_SESSION_COUNT="0"
		[[ -v CLAUDE_MEM_CONTEXT_SHOW_LAST_SUMMARY ]] || export CLAUDE_MEM_CONTEXT_SHOW_LAST_SUMMARY="false"
		[[ -v CLAUDE_MEM_CONTEXT_SHOW_TERMINAL_OUTPUT ]] || export CLAUDE_MEM_CONTEXT_SHOW_TERMINAL_OUTPUT="false"
	EOF
fi

# ───────────────────────────────────────────────────────────────────
# Step 4: Claude Code authentication
# ───────────────────────────────────────────────────────────────────
# claude setup-token is interactive (prompts for OAuth token paste)
# skip in non-interactive/batch mode, run manually: claude setup-token
if [[ -t 0 ]]; then
	log_verbose "run claude setup-token and copy the OAUTH token and paste in next"
	claude setup-token
else
	log_verbose "Skipping claude setup-token (non-interactive). Run manually: claude setup-token"
fi

# ───────────────────────────────────────────────────────────────────
# Step 4b: Set CLAUDE_CODE_OAUTH_TOKEN as GitHub Actions secret
# ───────────────────────────────────────────────────────────────────
# Reads the OAuth token stored by claude setup-token and sets it as
# CLAUDE_CODE_OAUTH_TOKEN in each configured GitHub repo so that
# claude-triage.yml and claude.yml actions can authenticate.
# Override repos with: GITHUB_CLAUDE_REPOS='org/repo1 org/repo2'
GITHUB_CLAUDE_REPOS="${GITHUB_CLAUDE_REPOS:-tne-ai/src tne-ai/lib tne-ai/tne-plugins}"

if command -v gh &>/dev/null; then
	OAUTH_TOKEN=$(claude auth token 2>/dev/null || true)
	if [[ -z "$OAUTH_TOKEN" ]]; then
		# fallback: read from credential store directly
		OAUTH_TOKEN=$(jq -r '.oauthToken // .oauth_token // empty' \
			"$CLAUDE_DIR/.credentials.json" 2>/dev/null || true)
	fi
	if [[ -n "$OAUTH_TOKEN" ]]; then
		log_verbose "Setting CLAUDE_CODE_OAUTH_TOKEN in GitHub repos: $GITHUB_CLAUDE_REPOS"
		for _repo in $GITHUB_CLAUDE_REPOS; do
			if gh secret set CLAUDE_CODE_OAUTH_TOKEN \
				--repo "$_repo" --body "$OAUTH_TOKEN" 2>/dev/null; then
				log_verbose "CLAUDE_CODE_OAUTH_TOKEN set for $_repo"
			else
				log_warning "Could not set CLAUDE_CODE_OAUTH_TOKEN for $_repo — check: gh auth status"
			fi
		done
		unset _repo
	else
		log_warning "OAuth token not found — run 'claude setup-token' then re-run this script, or set CLAUDE_CODE_OAUTH_TOKEN manually in GitHub repo secrets"
	fi
else
	log_warning "gh CLI not found — skipping GitHub secret sync (install gh and re-run)"
fi

# ───────────────────────────────────────────────────────────────────
# Step 5: Claude Code Router config
# ───────────────────────────────────────────────────────────────────
# DEPRECATED 2026-10-19 — CCR's only live consumer in this repo was claude-squad's
# ccr-code shim, and claude-squad is disabled above. Disabled, not removed
# (r-cai-fleet145-disable-dont-delete): set INSTALL_CCR=1 to re-enable, e.g. if
# claude-squad comes back or CCR is wired to something new.
if [[ "${INSTALL_CCR:-0}" == "1" ]]; then

	log_verbose "Install Claude Code Router config (assumes API keys set in environment)"

	mkdir -p "$HOME/.claude-code-router/plugins"
	cat >"$HOME/.claude-code-router/plugins/dashscope-transformer.js" <<'TRANSFORMER'
class DashScopeTransformer {
  name = "dashscope";

  constructor(options) {
    this.max_tokens = options.max_tokens || 8192;
    this.enable_thinking = options.enable_thinking || false;
  }

  async transformRequestIn(request, provider) {
    request.max_tokens = this.max_tokens;
    request.enable_thinking = this.enable_thinking;
    return request;
  }
}

module.exports = DashScopeTransformer;
TRANSFORMER

	CCR_CONFIG="$HOME/.claude-code-router/config.json"
	if $FORCE; then
		log_verbose "Force flag set — resetting $CCR_CONFIG"
		rm -f "$CCR_CONFIG"
	fi
	log_verbose "Merging CCR config into $CCR_CONFIG"

	# Scalar defaults (set only if key is absent)
	config_edit_json "$CCR_CONFIG" '.LOG //= true'

	# $ signs in JSON strings below are intentional literals — ccr expands them at runtime

	# Transformer: upsert by .path
	# shellcheck disable=SC2016
	config_upsert_json "$CCR_CONFIG" '.transformers' 'path' \
		'{"path":"$HOME/.claude-code-router/plugins/dashscope-transformer.js","options":{"enable_thinking":false,"stream":true}}'

	# Providers: upsert by .name (add if absent, preserve user edits if present)

	# GLM (Zhipu / Z.ai) — glm-5.1 released 2026-04-08 (~745B MoE), uses Anthropic-compat endpoint
	# shellcheck disable=SC2016
	config_upsert_json "$CCR_CONFIG" '.Providers' 'name' \
		'{"name":"z.ai","api_base_url":"https://api.z.ai/api/anthropic/v1/messages","api_key":"$Z_AI_API_KEY","models":["glm-5.1","glm-5","glm-5-turbo","glm-4.7-flash"],"transformer":{"use":["Anthropic"]}}'

	# Qwen (Alibaba DashScope) — qwen3-coder-next is mid-tier; plus=quality, flash=cheap
	# shellcheck disable=SC2016
	config_upsert_json "$CCR_CONFIG" '.Providers' 'name' \
		'{"name":"dashscope","api_base_url":"https://dashscope-intl.aliyuncs.com/compatible-mode/v1/chat/completions","api_key":"$DASHSCOPE_API_KEY","models":["qwen3-coder-plus","qwen3-coder-next","qwen3-coder-flash"],"transformer":{"use":["dashscope"]}}'

	# Kimi (Moonshot AI) — kimi-k2.5 latest flagship (256K ctx); turbo-preview for low-cost
	# shellcheck disable=SC2016
	config_upsert_json "$CCR_CONFIG" '.Providers' 'name' \
		'{"name":"kimi","api_base_url":"https://api.moonshot.ai/v1/chat/completions","api_key":"$MOONSHOT_API_KEY","models":["kimi-k2.5","kimi-k2-turbo-preview"],"transformer":{"use":["cleancache"]}}'

	# MiniMax — M2.7 latest (released 2026-03-18, 204K ctx); highspeed for background tasks
	# shellcheck disable=SC2016
	config_upsert_json "$CCR_CONFIG" '.Providers' 'name' \
		'{"name":"minimax","api_base_url":"https://api.minimax.io/v1/text/chatcompletion_v2","api_key":"$MINIMAX_API_KEY","models":["MiniMax-M2.7","MiniMax-M2.7-highspeed"]}'

	# OpenRouter — fallback aggregator; covers kimi/qwen/deepseek with :free tiers
	# shellcheck disable=SC2016
	config_upsert_json "$CCR_CONFIG" '.Providers' 'name' \
		'{"name":"openrouter","api_base_url":"https://openrouter.ai/api/v1/chat/completions","api_key":"$OPENROUTER_API_KEY","models":["moonshotai/kimi-k2.5","qwen/qwen3-coder-next","deepseek/deepseek-v3.2","qwen/qwen3-coder-next:free","deepseek/deepseek-v3.2:free"],"transformer":{"use":["openrouter"]}}'

	# shellcheck disable=SC2016
	config_upsert_json "$CCR_CONFIG" '.Providers' 'name' \
		'{"name":"deepseek","api_base_url":"https://api.deepseek.com/chat/completions","api_key":"$DEEPSEEK_API_KEY","models":["deepseek-chat","deepseek-reasoner"],"transformer":{"use":["deepseek"],"deepseek-chat":{"use":["tooluse"]}}}'

	config_upsert_json "$CCR_CONFIG" '.Providers' 'name' \
		'{"name":"ollama","api_base_url":"http://localhost:11434/v1/chat/completions","api_key":"ollama","models":["devstral","qwen3-coder-next","glm-5.1","cogito:32b"]}'

	# shellcheck disable=SC2016
	config_upsert_json "$CCR_CONFIG" '.Providers' 'name' \
		'{"name":"gemini","api_base_url":"https://generativelanguage.googleapis.com/v1beta/models/","api_key":"$GEMINI_API_KEY","models":["gemini-3-flash-preview","gemini-3-pro-preview"],"transformer":{"use":["gemini"]}}'

	# Router: script defaults merged under existing keys (existing user overrides win)
	# default/think/longContext → glm-5.1 (latest flagship); background → glm-4.7-flash (cheap)
	# shellcheck disable=SC2016
	config_edit_json "$CCR_CONFIG" --argjson defaults \
		'{"default":"z.ai,glm-5.1","background":"z.ai,glm-4.7-flash","think":"kimi,kimi-k2.5","longContext":"kimi,kimi-k2.5","longContextThreshold":262000,"webSearch":"z.ai,glm-5.1","image":"gemini,gemini-3-pro-preview"}' \
		'.Router = ($defaults + (.Router // {}))'

	if ! jq . "$CCR_CONFIG" >/dev/null 2>&1; then
		log_error "$CCR_CONFIG failed JSON validation — check for syntax errors"
		exit 1
	fi
	log_verbose "$CCR_CONFIG written and validated OK"

fi # INSTALL_CCR

# ───────────────────────────────────────────────────────────────────
# Step 6: Install required binaries
# ───────────────────────────────────────────────────────────────────
# LSP plugins are config-only — they tell Claude Code what binary to
# invoke but do not install it. Binaries must exist in PATH.
PACKAGE=(
	claude-code-router                        # ccr — model routing proxy for Claude Code
	raine/claude-code-proxy/claude-code-proxy # use Kimi/ChatGPT subscription plan (not PAYG) with Claude Code
	jq                                        # JSON validator used in Step 5 config validation
	lua-language-server                       # lua-lsp plugin: LSP server for Lua
	googleworkspace-cli                       # gws — Google Workspace CLI for Gmail/Drive/Calendar access from agents
)
log_verbose "Installing brew packages: ${PACKAGE[*]}"
package_install "${PACKAGE[@]}"

# ── gws (Google Workspace CLI) auth setup ──────────────────────────────────
# gws requires two manual steps after install:
#   1. gws auth setup  — creates an OAuth2 client in GCP (needs gcloud + project)
#   2. gws auth login  — browser OAuth2 flow; stores token in system keychain
# These cannot be automated (interactive browser + gcloud required).
# If not yet authenticated, prompt the user to complete setup now or later.
if command -v gws &>/dev/null; then
	_gws_status=$(gws auth status 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('auth_method','none'))" 2>/dev/null || echo "none")
	if [[ "$_gws_status" == "none" ]]; then
		log_warning "gws (Google Workspace CLI) is not authenticated."
		log_warning "  Step 1 (needs gcloud + GCP project): gws auth setup --login"
		log_warning "  Step 2 (browser OAuth2 flow):        gws auth login --services gmail,drive,calendar"
		log_warning "Run these manually, then re-run this script to verify."
	else
		log_verbose "gws auth status: ${_gws_status}"
	fi
	unset _gws_status
fi

PYTHON_PACKAGE=(
	pyright # pyright-lsp plugin: LSP server for Python
)
log_verbose "Installing pipx packages: ${PYTHON_PACKAGE[*]}"
pipx_install "${PYTHON_PACKAGE[@]}"

NODE_PACKAGE=(
	typescript                 # TypeScript compiler (peer dep for typescript-lsp)
	typescript-language-server # typescript-lsp plugin: LSP server for TS/JS
)
log_verbose "Installing npm packages: ${NODE_PACKAGE[*]}"
npm_install -g "${NODE_PACKAGE[@]}"

# ───────────────────────────────────────────────────────────────────
# Step 7: Plugin marketplaces
# ───────────────────────────────────────────────────────────────────
log_verbose "Adding Claude Code plugin marketplaces"

declare -A MARKETPLACES=(
	# Official Anthropic
	# NOTE: The Claude Code reconciler names marketplaces by convention:
	#   - anthropics/* repos → repo slug only (e.g. "claude-plugins-official")
	#   - other orgs         → org-repo hyphenated (e.g. "tne-ai-tne-plugins")
	# Keys here MUST match that convention — otherwise the reconciler creates
	# a second clone under its own name alongside ours.
	["claude-plugins-official"]="anthropics/claude-plugins-official"
	# Community
	["thedotmack"]="thedotmack/claude-mem"
	# TNE — reconciler names this "tne-ai-tne-plugins" (org-repo convention)
	["tne-ai-tne-plugins"]="tne-ai/tne-plugins"
)

for name in "${!MARKETPLACES[@]}"; do
	source="${MARKETPLACES[$name]}"
	if [[ -d "$CLAUDE_DIR/plugins/marketplaces/$name" ]]; then
		log_verbose "marketplace $name already added"
	else
		log_verbose "Adding marketplace $name from $source"
		# shellcheck disable=SC2016
		claude plugin marketplace add "$source" || log_warning "marketplace $name failed to add"
	fi
done

# ───────────────────────────────────────────────────────────────────
# Step 8: Install general plugins (non-TNE)
# ───────────────────────────────────────────────────────────────────
# TNE plugins (tne@tne-ai-tne-plugins, ralph-tne@tne-ai-tne-plugins, etc.)
# are installed by tne-plugins/scripts/install-tne-plugins.sh in Step 11.
log_verbose "Installing general Claude Code plugins"

PLUGINS_ENABLED=(
	# Official Anthropic LSP plugins
	clangd-lsp@claude-plugins-official
	gopls-lsp@claude-plugins-official
	lua-lsp@claude-plugins-official
	pyright-lsp@claude-plugins-official
	rust-analyzer-lsp@claude-plugins-official
	typescript-lsp@claude-plugins-official

	# Community
	claude-mem@thedotmack
)

PLUGINS_DISABLED=(
	# Official Anthropic non-LSP plugins
	claude-code-setup@claude-plugins-official
	claude-md-management@claude-plugins-official
	code-simplifier@claude-plugins-official
	commit-commands@claude-plugins-official
	hookify@claude-plugins-official

	# Official Anthropic skills
	# Community deep-* plugins
	# Other disabled
	figma@claude-plugins-official
	playwright@claude-plugins-official
)

for plugin in "${PLUGINS_ENABLED[@]}"; do
	log_verbose "Installing plugin $plugin"
	claude plugin install "$plugin" 2>/dev/null || log_verbose "plugin $plugin may already be installed"
done

for plugin in "${PLUGINS_DISABLED[@]}"; do
	log_verbose "Installing plugin $plugin (disabled)"
	if claude plugin list | grep "$plugin"; then
		claude plugin disable "$plugin" 2>/dev/null || true
	fi
done

# ───────────────────────────────────────────────────────────────────
# Step 9: Remove redundant MCPs (native Claude Code supersedes)
# ───────────────────────────────────────────────────────────────────
log_verbose "Removing redundant MCPs replaced by native Claude Code capabilities"

remove_mcp() {
	local name="$1" reason="$2"
	if CLAUDECODE='' claude mcp list 2>/dev/null | grep -q "^${name}:"; then
		log_verbose "Removing MCP $name — $reason"
		CLAUDECODE='' claude mcp remove "$name" 2>/dev/null || log_warning "Failed to remove MCP $name"
	else
		log_verbose "MCP $name not configured — skipping"
	fi
}

# R5: WebSearch built-in → remove search MCPs
for mcp in tavily brave-search exa serpapi; do
	remove_mcp "$mcp" "R5: WebSearch built-in supersedes"
done

# R6: WebFetch built-in → remove fetch MCPs
for mcp in fetch web-scraper; do
	remove_mcp "$mcp" "R6: WebFetch built-in supersedes"
done

# R7: Native file ops → remove filesystem MCPs
for mcp in filesystem desktop-commander; do
	remove_mcp "$mcp" "R7: Read/Write/Edit/Glob/Grep native"
done

# R9: Native thinking → remove sequential-thinking
remove_mcp "sequential-thinking" "R9: native thinking supersedes"

# R1: gh CLI → remove GitHub/Greptile MCPs (conditional)
if command -v gh &>/dev/null; then
	for mcp in github greptile; do
		remove_mcp "$mcp" "R1: gh CLI installed"
	done
fi

# R8: git CLI → remove git MCPs (conditional)
if command -v git &>/dev/null; then
	for mcp in git git-mcp; do
		remove_mcp "$mcp" "R8: git CLI available"
	done
fi

# ───────────────────────────────────────────────────────────────────
# Step 9b: Register MCP servers via claude mcp add (user scope)
# ───────────────────────────────────────────────────────────────────
# Claude Code MCPs use `claude mcp add` — NOT claude-desktop.json.
# install-ai.sh writes claude-desktop.json for the Desktop app only.
#
# Convention: plugins declare their MCP dependencies in plugin.json
# under "mcpServers": { "<name>": { "transport": "http", "url": "..." } }
# This step reads all installed plugin.json files and auto-registers them.

add_mcp_http() {
	local name="$1" url="$2"
	if CLAUDECODE='' claude mcp list 2>/dev/null | grep -q "^${name}:"; then
		log_verbose "MCP $name already registered — skipping"
	elif CLAUDECODE='' claude mcp add --transport http --scope user "$name" "$url" 2>/dev/null; then
		log_verbose "MCP $name registered (url=$url)"
	else
		log_warning "Failed to register MCP $name — run manually: claude mcp add --transport http $name $url"
	fi
}

add_mcp_stdio() {
	local name="$1"
	shift
	if CLAUDECODE='' claude mcp list 2>/dev/null | grep -q "^${name}:"; then
		log_verbose "MCP $name already registered — skipping"
	elif CLAUDECODE='' claude mcp add --scope user "$name" -- "$@" 2>/dev/null; then
		log_verbose "MCP $name registered (cmd=$*)"
	else
		log_warning "Failed to register MCP $name — run manually: claude mcp add $name -- $*"
	fi
}

# ── Default stdio MCP servers ────────────────────────────────────────────────
# Playwright: browser automation for Claude Code agents.
# install-ai.sh marks it disabled=true (cautious default for Desktop app);
# Claude Code CLI registers it enabled — if Playwright isn't installed the
# server simply fails to connect, which is harmless.
add_mcp_stdio playwright npx @playwright/mcp@latest

# Auto-register MCP servers declared in installed plugin.json files.
# Supports transport=http only (the only remote transport plugins need).
if command -v python3 &>/dev/null && command -v jq &>/dev/null; then
	log_verbose "Scanning installed plugins for mcpServers declarations"
	while IFS= read -r plugin_json; do
		plugin_name="$(jq -r '.name // "unknown"' "$plugin_json" 2>/dev/null)"
		# Extract each mcpServers entry: "<name> <transport> <url>"
		while IFS=$'\t' read -r mcp_name transport url; do
			[[ -z "$mcp_name" || -z "$url" ]] && continue
			if [[ "$transport" == "http" ]]; then
				log_verbose "Plugin $plugin_name declares MCP $mcp_name ($url)"
				add_mcp_http "$mcp_name" "$url"
			else
				log_verbose "Plugin $plugin_name: MCP $mcp_name transport=$transport — skipping (http only)"
			fi
		done < <(jq -r '
			.mcpServers // {} |
			to_entries[] |
			[.key, (.value.transport // "http"), (.value.url // "")] |
			@tsv
		' "$plugin_json" 2>/dev/null)
	done < <(find "$HOME/.claude/plugins/cache" -name "plugin.json" -not -path "*/.git/*" 2>/dev/null)
else
	log_verbose "python3 or jq not found — skipping plugin MCP auto-registration"
fi

# ───────────────────────────────────────────────────────────────────
# Step 10: Write settings.json (merge — preserves existing keys)
# ───────────────────────────────────────────────────────────────────
log_verbose "Merging plugins and env vars into settings.json"

SETTINGS_FILE="$CLAUDE_DIR/settings.json"

# Build jq object for enabledPlugins
PLUGINS_JQ="{}"
for p in "${PLUGINS_ENABLED[@]}"; do
	PLUGINS_JQ=$(echo "$PLUGINS_JQ" | jq --arg p "$p" '. + {($p): true}')
done
for p in "${PLUGINS_DISABLED[@]}"; do
	PLUGINS_JQ=$(echo "$PLUGINS_JQ" | jq --arg p "$p" '. + {($p): false}')
done

# General Claude Code env vars
# $new_env is the base; existing .env values win (preserves user overrides)
ENV_JQ='{
	"CLAUDE_CODE_DISABLE_1M_CONTEXT": "1",
	"CLAUDE_CODE_ENABLE_TODO_TOOLS": "1",
	"CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1",
	"CLAUDE_CODE_PLUGIN_GIT_TIMEOUT_MS": "30000",
	"CLAUDE_CODE_PLUGIN_KEEP_MARKETPLACE_ON_FAILURE": "1",
	"GIT_TERMINAL_PROMPT": "0",
	"SLASH_COMMAND_TOOL_CHAR_BUDGET": "65536"
}'

EXISTING="{}"
if [[ -f "$SETTINGS_FILE" ]]; then
	EXISTING=$(cat "$SETTINGS_FILE")
fi

SKILL_OVERRIDES_JQ='{
	"tne:p-bod1-route": "on",
	"tne:p-cai-credo1-route": "on",
	"tne:p-cai-dept1-route": "on",
	"tne:p-cai-ethos1-route": "on",
	"tne:p-cai-fleet1-route": "on",
	"tne:p-cai-hook1-route": "on",
	"tne:p-cai-mem1-route": "on",
	"tne:p-cai-skill1-route": "on",
	"tne:p-cai-test1-route": "on",
	"tne:p-cai1-route": "on",
	"tne:p-cao1-route": "on",
	"tne:p-cbo-deal1-route": "on",
	"tne:p-cbo-direct1-route": "on",
	"tne:p-cbo-field1-route": "on",
	"tne:p-cbo1-route": "on",
	"tne:p-cco1-route": "on",
	"tne:p-cdao1-route": "on",
	"tne:p-cedo1-route": "on",
	"tne:p-ceo1-route": "on",
	"tne:p-cfo-fpa1-route": "on",
	"tne:p-cfo-ir1-route": "on",
	"tne:p-cfo-treasury1-route": "on",
	"tne:p-cfo1-route": "on",
	"tne:p-chro1-route": "on",
	"tne:p-cio1-route": "on",
	"tne:p-ciso1-route": "on",
	"tne:p-cko1-route": "on",
	"tne:p-clo-ip1-route": "on",
	"tne:p-clo1-route": "on",
	"tne:p-cmo-copy1-route": "on",
	"tne:p-cmo-ops1-route": "on",
	"tne:p-cmo1-route": "on",
	"tne:p-cos1-route": "on",
	"tne:p-cpo1-route": "on",
	"tne:p-crco1-route": "on",
	"tne:p-crmo1-route": "on",
	"tne:p-cro-csuccess1-route": "on",
	"tne:p-cro-sales1-route": "on",
	"tne:p-cro1-route": "on",
	"tne:p-csao1-route": "on",
	"tne:p-csco1-route": "on",
	"tne:p-cso1-route": "on",
	"tne:p-cto-dev1-route": "on",
	"tne:p-cto-open1-route": "on",
	"tne:p-cto1-route": "on",
	"tne:p-vc1-route": "on",
	"tne:p-vela1-route": "on"
}'

echo "$EXISTING" | jq \
	--argjson new_plugins "$PLUGINS_JQ" \
	--argjson new_env "$ENV_JQ" \
	--argjson skill_overrides "$SKILL_OVERRIDES_JQ" \
	'.enabledPlugins = ((.enabledPlugins // {}) + $new_plugins | to_entries | sort_by(.key) | from_entries)
	 | .env = (($new_env + (.env // {})) | to_entries | sort_by(.key) | from_entries)
	 | .statusLine //= {"type": "command", "command": "bash ~/.claude/statusline-command.sh"}
	 | .effortLevel = "max"
	 | .tui //= "fullscreen"
	 | .skipWorkflowUsageWarning //= true
	 | .theme //= "auto"
	 | .skillListingBudgetFraction = 0.10
	 | .skillOverrides = (($skill_overrides + (.skillOverrides // {})) | to_entries | sort_by(.key) | from_entries)
	 | .permissions.allow = ((.permissions.allow // []) + ["Bash(uv:*)"] | unique | sort)' \
	>"$SETTINGS_FILE.tmp" && mv "$SETTINGS_FILE.tmp" "$SETTINGS_FILE"

log_verbose "settings.json updated"

# ───────────────────────────────────────────────────────────────────
# Step 10a: Status line script
# ───────────────────────────────────────────────────────────────────
STATUSLINE_SCRIPT="$CLAUDE_DIR/statusline-command.sh"
if $FORCE || [[ ! -f "$STATUSLINE_SCRIPT" ]]; then
	log_verbose "Installing statusline script to $STATUSLINE_SCRIPT"
	cat >"$STATUSLINE_SCRIPT" <<'STATUSLINE'
#!/usr/bin/env bash
# Claude Code statusLine command
# Order: context% · 5h% · 7d% · cwd · branch · model

input=$(cat)

cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
model=$(echo "$input" | jq -r '.model.id // .model.display_name // empty')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
five_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
seven_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

# Shorten home directory; basename for display
cwd="${cwd/#$HOME/~}"
cwd_short=" \033[1m$(basename "$cwd")\033[0m"

# Git branch
git_info=""
if git -C "${cwd/#\~/$HOME}" --no-optional-locks rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "${cwd/#\~/$HOME}" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null \
           || git -C "${cwd/#\~/$HOME}" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  dirty=$(git -C "${cwd/#\~/$HOME}" --no-optional-locks status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  if [ "$dirty" -gt 0 ]; then
    git_info=" \033[33m${branch}*\033[0m"
  else
    git_info=" \033[32m${branch}\033[0m"
  fi
fi

# Color helper: green < 50, yellow < 80, red >= 80
color_pct() {
  local val=$1 label=$2
  if [ "$val" -ge 80 ]; then
    printf '\033[31m%s:%s%%\033[0m' "$label" "$val"
  elif [ "$val" -ge 50 ]; then
    printf '\033[33m%s:%s%%\033[0m' "$label" "$val"
  else
    printf '\033[32m%s:%s%%\033[0m' "$label" "$val"
  fi
}

ctx_info=""
[ -n "$used_pct" ] && ctx_info="$(color_pct "$(printf '%.0f' "$used_pct")" ctx)"

rate5_info=""
[ -n "$five_pct" ] && rate5_info=" $(color_pct "$(printf '%.0f' "$five_pct")" 5h)"

rate7_info=""
[ -n "$seven_pct" ] && rate7_info=" $(color_pct "$(printf '%.0f' "$seven_pct")" 7d)"

# Model — extract just the family name (sonnet, opus, haiku)
model_info=""
if [ -n "$model" ]; then
  if [[ "$model" == *sonnet* ]]; then model_short="sonnet"
  elif [[ "$model" == *opus* ]];   then model_short="opus"
  elif [[ "$model" == *haiku* ]];  then model_short="haiku"
  else model_short="${model#claude-}"; fi
  model_info=" \033[36m${model_short}\033[0m"
fi

printf '%b' "${ctx_info}${rate5_info}${rate7_info}${cwd_short}${git_info}${model_info}"
STATUSLINE
	chmod +x "$STATUSLINE_SCRIPT"
	log_verbose "statusline-command.sh installed"
else
	log_verbose "statusline-command.sh already present — skipping (use -f to overwrite)"
fi

# ───────────────────────────────────────────────────────────────────
# Step 11: Subagent Bash permission helper
# ───────────────────────────────────────────────────────────────────
# Background Claude subagents (Agent tool, claude -p) are denied Bash when
# settings.local.json has a specific allow-list — bypassPermissions alone is
# insufficient. subagent-bash-perm.py dynamically adds/removes "Bash(*)" using
# a reference-counted filelock semaphore. Call grant before spawning, revoke after.
#
# Usage pattern for any claude -p invocation added to this script:
#
#   TNE_PLUGINS_DIR="$HOME/ws/git/src/sys/tne-plugins"
#   PERM_SCRIPT="$TNE_PLUGINS_DIR/scripts/subagent-bash-perm.py"
#   SETTINGS_LOCAL="$TNE_PLUGINS_DIR/.claude/settings.local.json"
#
#   if [[ -f "$PERM_SCRIPT" ]]; then
#     uv run --script "$PERM_SCRIPT" grant "$SETTINGS_LOCAL"
#   fi
#   claude -p "..." || true
#   if [[ -f "$PERM_SCRIPT" ]]; then
#     uv run --script "$PERM_SCRIPT" revoke "$SETTINGS_LOCAL"
#   fi
#
log_verbose "Subagent Bash permission helper available at tne-plugins/scripts/subagent-bash-perm.py"

# ── Step 12: settings.local.json — additionalDirectories + bun path ──────────
# Absorbed from p-cai5 postamble (inline-tne-plugins-additional-dir, inline-bun-permission)
TNE_PLUGINS_DIR="${WS_DIR:-$HOME/ws}/git/src/sys/tne-plugins"
SETTINGS_LOCAL="${TNE_PLUGINS_DIR}/.claude/settings.local.json"

if [[ -f "$SETTINGS_LOCAL" ]] && command -v jq &>/dev/null; then
	# additionalDirectories: add tne-plugins if admin role and repo exists
	if [[ -d "$TNE_PLUGINS_DIR" ]]; then
		log_verbose "Ensuring tne-plugins in additionalDirectories (settings.local.json)"
		if jq --arg p "$TNE_PLUGINS_DIR" \
			'if (.permissions.additionalDirectories | index($p)) then . else
			  .permissions.additionalDirectories += [$p] end' \
			"$SETTINGS_LOCAL" >/tmp/settings_local_tmp.json; then
			mv /tmp/settings_local_tmp.json "$SETTINGS_LOCAL"
		else
			log_warning "settings.local.json additionalDirectories update failed"
		fi
	fi
	# bun path
	BUN_PATH="${BUN_INSTALL:-$HOME/.bun}/bin/bun"
	if [[ -x "$BUN_PATH" ]]; then
		if jq --arg p "$BUN_PATH" \
			'if (.permissions.allowedCommands | index($p)) then . else
			  .permissions.allowedCommands += [$p] end' \
			"$SETTINGS_LOCAL" >/tmp/settings_local_tmp.json; then
			mv /tmp/settings_local_tmp.json "$SETTINGS_LOCAL"
		else
			log_warning "settings.local.json bun update failed"
		fi
	fi
else
	log_verbose "settings.local.json not found or jq missing — skipping additionalDirectories/bun setup"
fi

# ── Step 13: Deploy static files from deploy_on_install plugin skills ─────────
# Absorbed from p-cai5 preamble (inline-deploy-static-d-registry-fil)
# Scans installed plugins for deploy_on_install: true and copies static files
# into $HOME/.claude/<skill-name>/ (global) and $PROJECT_DIR/.claude/<skill-name>/ (per-project)
if command -v claude &>/dev/null; then
	log_verbose "Deploying static files from deploy_on_install plugin skills"
	CLAUDE_CACHE="${HOME}/.claude/plugins/cache"
	find "$CLAUDE_CACHE" -name "SKILL.md" 2>/dev/null | while read -r skill_md; do
		if grep -q "deploy_on_install: true" "$skill_md" 2>/dev/null; then
			SKILL_DIR="$(dirname "$skill_md")"
			SKILL_NAME="$(basename "$SKILL_DIR")"
			DEST="$HOME/.claude/$SKILL_NAME"
			mkdir -p "$DEST"
			find "$SKILL_DIR" -maxdepth 1 -not -name "SKILL.md" -not -name "scripts" -not -type d \
				-exec cp -n {} "$DEST/" \; 2>/dev/null || true
			log_verbose "Deployed static files: $SKILL_NAME → $DEST"
		fi
	done
else
	log_verbose "claude CLI not found — skipping deploy_on_install static file deploy"
fi

# ── Step 14: Claude CLI health check (Phase 1 unit checks) ───────────────────
# Absorbed from p-cai5 (cai43-detect-environment, cai56-review-tool-testing)
# These are CLI-level checks — no Claude session required.
if command -v claude &>/dev/null; then
	log_verbose "Claude CLI health check"
	# Auth
	if claude auth status 2>/dev/null | grep -q '"loggedIn": true'; then
		log_verbose "claude auth: ✅ logged in"
	else
		log_warning "claude auth: ❌ not logged in — run: claude login"
	fi
	# Required plugins
	for _plugin in "tne" "claude-mem" "pyright-lsp"; do
		if claude plugin list 2>/dev/null | grep -q "$_plugin"; then
			log_verbose "claude plugin $_plugin: ✅"
		else
			log_warning "claude plugin $_plugin: ❌ missing — installing"
			claude plugin install "${_plugin}@tne-ai-tne-plugins" 2>/dev/null ||
				claude plugin install "$_plugin" 2>/dev/null ||
				log_warning "claude plugin install $_plugin failed — run manually"
		fi
	done
	unset _plugin
	# MCP health
	MCP_FAIL=$(claude mcp list 2>/dev/null | grep -c "✗" || echo 0)
	if [[ "$MCP_FAIL" -eq 0 ]]; then
		log_verbose "claude mcp: ✅ all servers connected"
	else
		log_warning "claude mcp: ⚠️  $MCP_FAIL server(s) unhealthy — run: claude mcp list"
	fi
else
	log_warning "claude not in PATH — install Claude Code first: https://claude.ai/download"
fi

# ───────────────────────────────────────────────────────────────────
# Done
# ───────────────────────────────────────────────────────────────────
log_verbose "Claude Code configuration complete"
log_verbose "  Marketplaces: ${#MARKETPLACES[@]}"
log_verbose "  Plugins enabled: ${#PLUGINS_ENABLED[@]}"
log_verbose "  Plugins disabled: ${#PLUGINS_DISABLED[@]}"
log_verbose "  TNE plugins: run cai4-tool-install-remove or configure-tne.sh -v"
log_verbose "  Restart Claude Code to activate all changes"
