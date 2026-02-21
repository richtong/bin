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
# Step 1: Verify claude CLI is available
# ───────────────────────────────────────────────────────────────────
if ! command -v claude &>/dev/null; then
	log_warning "claude CLI not found — install via: brew install claude-code"
	log_warning "Skipping Claude Code configuration"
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
# ENABLE_EXPERIMENTAL_MCP_CLI: lazy-load MCP tool schemas on demand instead of
#   at startup, recovers 30-100k+ tokens of context window
#   https://paddo.dev/blog/claude-code-hidden-mcp-flag/
# SLASH_COMMAND_TOOL_CHAR_BUDGET: allow slash command autocompletion in Claude
#   Code when too many skills exceed the default 2% context buffer limit
log_verbose "Enable Claude Code experimental features in login profile"
if ! config_mark "$(config_profile)" "# " "" "Claude Code experimental"; then
	config_add "$(config_profile)" <<-'EOF'
		export CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1
		export ENABLE_EXPERIMENTAL_MCP_CLI=true
		export SLASH_COMMAND_TOOL_CHAR_BUDGET=65536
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
# Step 5: Claude Code Router config
# ───────────────────────────────────────────────────────────────────
log_verbose "Install Claude Code Router config (assumes API keys set in environment)"
log_verbose "Install the dashscope transformer (inline, ccr-dashscope is interactive)"

mkdir -p "$HOME/.claude-code-router/plugins"
cat > "$HOME/.claude-code-router/plugins/dashscope-transformer.js" <<'TRANSFORMER'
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

# ccr accepts JSONC (JSON with // comments) so use "//" as config_mark prefix
$FORCE && rm -f "$HOME/.claude-code-router/config.json"
if ! config_mark "$HOME/.claude-code-router/config.json" "//"; then
	log_verbose "We blow away the dashscope config but it does the transformer installation"
	config_add "$HOME/.claude-code-router/config.json" <<-"EOF"

		{
		  "LOG": true,
		  "transformers": [
		    {
		      "path": "$HOME/.claude-code-router/plugins/dashscope-transformer.js",
		      "options": {
		        "enable_thinking": false,
		        "stream": true
		      }
		    }
		  ],
		  "Providers": [
		    {
		      "name": "z.ai",
		      "api_base_url": "https://api.z.ai/api/anthropic/v1/messages",
		      "api_key": "$Z_AI_API_KEY",
		      "models": ["glm-5", "glm-4.7", "glm-4.7-flash"],
		      "transformer": {
		        "use": ["Anthropic"]
		      }
		    },
		    {
		      "name": "dashscope",
		      "api_base_url": "https://dashscope-intl.aliyuncs.com/compatible-mode/v1/chat/completions",
		      "api_key": "$DASHSCOPE_API_KEY",
		      "models": ["qwen3-coder-plus", "qwen3-coder-flash"],
		      "transformer": {
		        "use": ["dashscope"]
		      }
		    },
		    {
		      "name": "openrouter",
		      "api_base_url": "https://openrouter.ai/api/v1/chat/completions",
		      "api_key": "$OPENROUTER_API_KEY",
		      "models": [
		        "qwen/qwen3-coder-next",
		        "moonshotai/kimi-k2.5",
		        "deepseek/deepseek-v3.2",
		        "qwen/qwen3-coder-next:free",
		        "deepseek/deepseek-v3.2:free"
		      ],
		      "transformer": {
		        "use": ["openrouter"]
		      }
		    },
		    {
		      "name": "deepseek",
		      "api_base_url": "https://api.deepseek.com/chat/completions",
		      "api_key": "$DEEPSEEK_API_KEY",
		      "models": ["deepseek-chat", "deepseek-reasoner"],
		      "transformer": {
		        "use": ["deepseek"],
		        "deepseek-chat": {
		          "use": ["tooluse"]
		        }
		      }
		    },
		    {
		      "name": "ollama",
		      "api_base_url": "http://localhost:11434/v1/chat/completions",
		      "api_key": "ollama",
		      "models": [
		        "devstral",
		        "qwen3-coder-next",
		        "glm4.7",
		        "cogito:32b"
		      ]
		    },
		    {
		      "name": "gemini",
		      "api_base_url": "https://generativelanguage.googleapis.com/v1beta/models/",
		      "api_key": "$GEMINI_API_KEY",
		      "models": ["gemini-3-flash-preview", "gemini-3-pro-preview"],
		      "transformer": {
		        "use": ["gemini"]
		      }
		    }
		  ],
		  "Router": {
		    "default": "z.ai,glm-5",
		    "background": "z.ai,glm-4.7-flash",
		    "think": "z.ai,glm-5",
		    "longContext": "z.ai,glm-5",
		    "longContextThreshold": 262000,
		    "webSearch": "z.ai,glm-5",
		    "image": "gemini,gemini-3-pro-preview"
		  }
		}

	EOF
fi

# ───────────────────────────────────────────────────────────────────
# Step 6: Install required binaries
# ───────────────────────────────────────────────────────────────────
# LSP plugins are config-only — they tell Claude Code what binary to
# invoke but do not install it. Binaries must exist in PATH.
PACKAGE=(
	claude-code-router       # ccr — model routing proxy for Claude Code
	lua-language-server      # lua-lsp plugin: LSP server for Lua
)
log_verbose "Installing brew packages: ${PACKAGE[*]}"
package_install "${PACKAGE[@]}"

PYTHON_PACKAGE=(
	pyright                  # pyright-lsp plugin: LSP server for Python
)
log_verbose "Installing pipx packages: ${PYTHON_PACKAGE[*]}"
pipx_install "${PYTHON_PACKAGE[@]}"

NODE_PACKAGE=(
	typescript               # TypeScript compiler (peer dep for typescript-lsp)
	typescript-language-server  # typescript-lsp plugin: LSP server for TS/JS
)
log_verbose "Installing npm packages: ${NODE_PACKAGE[*]}"
npm_install -g "${NODE_PACKAGE[@]}"

# ───────────────────────────────────────────────────────────────────
# Step 7: Plugin marketplaces
# ───────────────────────────────────────────────────────────────────
log_verbose "Adding Claude Code plugin marketplaces"

declare -A MARKETPLACES=(
	["claude-plugins-official"]="anthropics/claude-plugins-official"
	["anthropic-agent-skills"]="anthropics/skills"
	["claude-code-plugins"]="anthropics/claude-code"
	["thedotmack"]="thedotmack/claude-mem"
	["piercelamb-plugins"]="piercelamb/deep-project"
	["supermemory-plugins"]="supermemoryai/claude-supermemory"
	["tne-plugins"]="tne-ai/tne-plugins"
)

for name in "${!MARKETPLACES[@]}"; do
	source="${MARKETPLACES[$name]}"
	if [[ -d "$CLAUDE_DIR/plugins/marketplaces/$name" ]]; then
		log_verbose "marketplace $name already added"
	else
		log_verbose "Adding marketplace $name from $source"
		CLAUDECODE= claude plugin marketplace add "$source" || log_warning "marketplace $name failed to add"
	fi
done

# ───────────────────────────────────────────────────────────────────
# Step 8: Install plugins
# ───────────────────────────────────────────────────────────────────
log_verbose "Installing Claude Code plugins"

PLUGINS_ENABLED=(
	# Official Anthropic
	clangd-lsp@claude-plugins-official
	claude-code-setup@claude-plugins-official
	claude-md-management@claude-plugins-official
	code-simplifier@claude-plugins-official
	commit-commands@claude-plugins-official
	gopls-lsp@claude-plugins-official
	hookify@claude-plugins-official
	lua-lsp@claude-plugins-official
	pyright-lsp@claude-plugins-official
	rust-analyzer-lsp@claude-plugins-official
	superpowers@claude-plugins-official
	typescript-lsp@claude-plugins-official

	# Anthropic demo/skills
	document-skills@anthropic-agent-skills
	example-skills@anthropic-agent-skills
	frontend-design@claude-code-plugins
	plugin-dev@claude-code-plugins

	# Community
	claude-mem@thedotmack
	claude-supermemory@supermemory-plugins
	deep-implement@piercelamb-plugins
	deep-plan@piercelamb-plugins
	deep-project@piercelamb-plugins

	# TNE
	tne@tne-plugins
	ralph-tne@tne-plugins
	cdmc@tne-plugins
)

PLUGINS_DISABLED=(
	figma@claude-plugins-official
	playwright@claude-plugins-official
	security-guidance@claude-code-plugins
)

for plugin in "${PLUGINS_ENABLED[@]}"; do
	log_verbose "Installing plugin $plugin"
	CLAUDECODE= claude plugin install "$plugin" 2>/dev/null || log_verbose "plugin $plugin may already be installed"
done

for plugin in "${PLUGINS_DISABLED[@]}"; do
	log_verbose "Installing plugin $plugin (disabled)"
	CLAUDECODE= claude plugin install "$plugin" 2>/dev/null || true
	CLAUDECODE= claude plugin disable "$plugin" 2>/dev/null || true
done

# ───────────────────────────────────────────────────────────────────
# Step 9: Write settings.json
# ───────────────────────────────────────────────────────────────────
log_verbose "Writing Claude Code settings.json"

# Build enabledPlugins JSON
SETTINGS_FILE="$CLAUDE_DIR/settings.json"

# Preserve statusLine if it exists
STATUSLINE=""
if [[ -f "$SETTINGS_FILE" ]] && command -v python3 &>/dev/null; then
	STATUSLINE=$(python3 -c "
import json, sys
try:
    with open('$SETTINGS_FILE') as f:
        d = json.load(f)
    sl = d.get('statusLine')
    if sl:
        print(json.dumps(sl))
except:
    pass
" 2>/dev/null || echo "")
fi

python3 -c "
import json

settings = {}

statusline = '''$STATUSLINE'''
if statusline:
    settings['statusLine'] = json.loads(statusline)

enabled = '''${PLUGINS_ENABLED[*]}'''.split()
disabled = '''${PLUGINS_DISABLED[*]}'''.split()

plugins = {}
for p in enabled:
    plugins[p] = True
for p in disabled:
    plugins[p] = False

settings['enabledPlugins'] = dict(sorted(plugins.items()))

with open('$SETTINGS_FILE', 'w') as f:
    json.dump(settings, f, indent=2)
    f.write('\n')
"
log_verbose "settings.json written with ${#PLUGINS_ENABLED[@]} enabled and ${#PLUGINS_DISABLED[@]} disabled plugins"

# ───────────────────────────────────────────────────────────────────
# Step 10: Install hookify tne-context rule
# ───────────────────────────────────────────────────────────────────
log_verbose "Installing hookify tne-context memory reminder rule"
HOOKIFY_SRC=$(find "$CLAUDE_DIR/plugins" -path "*/tne/skills/cai4-tool-install-remove/data/hookify.tne-context.md" 2>/dev/null | head -1)
if [[ -n "$HOOKIFY_SRC" ]] && [[ ! -f "$CLAUDE_DIR/hookify.tne-context.local.md" ]]; then
	cp "$HOOKIFY_SRC" "$CLAUDE_DIR/hookify.tne-context.local.md"
	log_verbose "hookify tne-context rule installed"
elif [[ -f "$CLAUDE_DIR/hookify.tne-context.local.md" ]]; then
	log_verbose "hookify tne-context rule already installed"
else
	log_warning "hookify template not found — will be auto-installed on next session start via tne plugin SessionStart hook"
fi

# ───────────────────────────────────────────────────────────────────
# Step 11: Install MCP servers into Claude Code
# ───────────────────────────────────────────────────────────────────
# Servers are enabled on install (no --disabled flag in CLI)
# Env vars use ${VAR} references resolved at runtime by Claude Code
# CLAUDECODE= unsets the nested-session guard so we can call claude from here
log_warning "MCP servers installed ENABLED. Set ENABLE_EXPERIMENTAL_MCP_CLI=true"
log_warning "in .profile to lazy-load schemas and save 30-100k+ tokens of context"
log_verbose "Installing MCP servers into Claude Code (user scope)"

# shellcheck disable=SC2016
# Disable errexit: 'already exists' exits non-zero but is not fatal
set +e

CLAUDECODE= claude mcp add -s user \
	-e 'OPENAI_API_KEY=${OPENAI_API_KEY}' \
	-e 'REPLICATE_API_TOKEN=${REPLICATE_API_TOKEN}' \
	-e 'ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY}' \
	-- mulmocast-vision npx mulmocast-vision

CLAUDECODE= claude mcp add -s user \
	-e 'OPENAI_API_KEY=${OPENAI_API_KEY}' \
	-e 'REPLICATE_API_TOKEN=${REPLICATE_API_TOKEN}' \
	-e 'ANTHROPIC_API_KEY=${ANTHROPIC_API_KEY}' \
	-- mulmocast-mcp npx mulmoscript-mcp

CLAUDECODE= claude mcp add -s user \
	-e 'AWS_PROFILE=default' \
	-- tne-ci npx tne-ci-mcp@latest

CLAUDECODE= claude mcp add -s user \
	-e 'BROWSERBASE_API_KEY=${BROWSERBASE_API_KEY}' \
	-e 'BROWSERBASE_PROJECT_ID=${BROWSERBASE_PROJECT_ID}' \
	-- browserbase npx -y @browserbasehq/mcp

CLAUDECODE= claude mcp add -s user \
	-- arxiv uvx arxiv-mcp-server --storage-path "$HOME/.arxiv-mcp-server/papers"

CLAUDECODE= claude mcp add -s user \
	-e 'BRAVE_API_KEY=${BRAVE_API_KEY}' \
	-- brave-search npx -y @modelcontextprotocol/server-brave-search

CLAUDECODE= claude mcp add -s user \
	-- cli-mcp-server uvx cli-mcp-server

CLAUDECODE= claude mcp add -s user \
	-- memory npx -y @modelcontextprotocol/server-memory

CLAUDECODE= claude mcp add -s user \
	-- time uvx mcp-server-time --local-timezone=America/Los_Angeles

CLAUDECODE= claude mcp add -s user \
	-e 'FIRECRAWL_API_KEY=${FIRECRAWL_API_KEY}' \
	-- firecrawl npx -y firecrawl-mcp

CLAUDECODE= claude mcp add -s user \
	-e 'GITHUB_PERSONAL_ACCESS_TOKEN=${GITHUB_PERSONAL_ACCESS_TOKEN}' \
	-- github /opt/homebrew/bin/github-mcp-server stdio

CLAUDECODE= claude mcp add -s user \
	-e 'EXA_API_KEY=${EXA_API_KEY}' \
	-- exa npx -y exa-mcp-server \
	"tools=get_code_context_exa,web_search_exa,company_research,crawling,linkedin_search,deep_researcher_start,deep_researcher_check"

CLAUDECODE= claude mcp add -s user \
	-e 'TAVILY_API_KEY=${TAVILY_API_KEY}' \
	-- tavily npx -y tavily-mcp@0.2.3

CLAUDECODE= claude mcp add -s user \
	-e 'DEFAULT_MINIMUM_TOKENS=' \
	-- context7 npx -y @upstash/context7-mcp

CLAUDECODE= claude mcp add -s user \
	-- sequentialthinking npx -y @modelcontextprotocol/server-sequential-thinking

CLAUDECODE= claude mcp add -s user \
	-e 'GOOGLE_MAPS_API_KEY=${GOOGLE_MAPS_API_KEY}' \
	-- google-maps npx -y @modelcontextprotocol/server-google-maps

CLAUDECODE= claude mcp add -s user \
	-- comfy-ui-mcp-server uvx comfy-ui-mcp-server

CLAUDECODE= claude mcp add -s user \
	-e 'FAL_KEY=${FAL_KEY}' \
	-- fal-flux-kontext-max npx -y \
	"https://github.com/PierrunoYT/fal-flux-kontext-max-mcp-server.git"

CLAUDECODE= claude mcp add -s user \
	-- playwright npx @playwright/mcp@latest

CLAUDECODE= claude mcp add -s user \
	-e 'SKYVERN_BASE_URL=https://api.skyvern.com' \
	-e 'SKYVERN_API_KEY=${SKYVERN_API_KEY}' \
	-- skyvern PATH_TO_PYTHON -m skyvern run mcp

CLAUDECODE= claude mcp add -s user \
	-- youtube npx -y @anaisbetts/mcp-installer @anaisbetts/mcp-youtube

CLAUDECODE= claude mcp add -s user \
	-e 'Z_AI_API_KEY=${Z_AI_API_KEY}' \
	-e 'Z_AI_MODE=ZAI' \
	-- zai-mcp-server npx -y @z_ai/mcp-server

CLAUDECODE= claude mcp add -s user -t http \
	-H "Authorization: Bearer \${Z_AI_API_KEY}" \
	-- web-search-prime https://api.z.ai/api/mcp/web_search_prime/mcp

set -e

log_warning "All MCP servers installed ENABLED — disable unused ones to save context"
log_verbose "List servers: claude mcp list"
log_verbose "Remove server: claude mcp remove <name>"

# ───────────────────────────────────────────────────────────────────
# Done
# ───────────────────────────────────────────────────────────────────
log_verbose "Claude Code configuration complete"
log_verbose "  Marketplaces: ${#MARKETPLACES[@]}"
log_verbose "  Plugins enabled: ${#PLUGINS_ENABLED[@]}"
log_verbose "  Plugins disabled: ${#PLUGINS_DISABLED[@]}"
log_verbose "  Restart Claude Code to activate all changes"
