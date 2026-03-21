#!/usr/bin/env bash
## nstvim: set noet ts=4 sw=4:
##
## install OpenClaw bridge with Claude Code
## Installs openclaw, configures Docker container, sets up MCP server
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"

SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdv" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs OpenClaw bridge with Claude Code
			Includes Docker container, MCP server, and /openclaw plugin
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
		EOF
		exit 0
		;;
	d)
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		if $VERBOSE; then export FLAGS+=" -v "; fi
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

# --- Brew packages ---
if in_os mac; then
	log_verbose "Installing OpenClaw brew packages"
	PACKAGE+=(
		openclaw     # openclaw Mac interface
		openclaw-cli # the cli
	)
	brew_install "${PACKAGE[@]}"
fi

# --- OpenClaw onboarding ---
log_verbose "OpenClaw setup"
log_verbose " run claude setup-token and copy the OAUTH token and paste in next"
if command -v openclaw >/dev/null 2>&1; then
	openclaw onboard --install-daemon
else
	log_verbose "openclaw not found, skipping onboard"
fi

# --- MCP server for Claude Code (optional global install) ---
log_verbose "Installing OpenClaw MCP server for Claude Code"
# shellcheck disable=SC2034 # OPENCLAW_MCP_SERVER used by config_add callers
OPENCLAW_MCP_SERVER=$(
	cat <<-'EOF'
		    "openclaw": {
		      "command": "npx",
		      "args": [
		        "-y",
		        "@helms-ai/openclaw-mcp-server"
		      ],
		      "env": {
		        "OPENCLAW_GATEWAY_URL": "http://localhost:18789",
		        "OPENCLAW_AUTH_TOKEN": "${env:OPENCLAW_AUTH_TOKEN}"
		      },
		      "alwaysAllow": [
		        "openclaw_gateway_status",
		        "openclaw_message_send",
		        "openclaw_schedule_create",
		        "openclaw_schedule_list",
		        "openclaw_session_list",
		        "openclaw_session_send",
		        "openclaw_memory_search"
		      ]
		    }
	EOF
)

# Add to Claude Code global config if not already present
CLAUDE_CONFIG="$HOME/.claude.json"
if [[ -f "$CLAUDE_CONFIG" ]] && ! grep -q '"openclaw"' "$CLAUDE_CONFIG"; then
	log_verbose "Adding openclaw MCP server to $CLAUDE_CONFIG"
	# Use python/node to safely merge JSON if available
	if command -v node >/dev/null 2>&1; then
		if node -e "
			const fs = require('fs');
			const config = JSON.parse(fs.readFileSync('$CLAUDE_CONFIG', 'utf8'));
			if (!config.mcpServers) config.mcpServers = {};
			config.mcpServers.openclaw = {
				command: 'npx',
				args: ['-y', '@helms-ai/openclaw-mcp-server'],
				env: {
					OPENCLAW_GATEWAY_URL: 'http://localhost:18789',
					OPENCLAW_AUTH_TOKEN: '\${env:OPENCLAW_AUTH_TOKEN}'
				},
				alwaysAllow: [
					'openclaw_gateway_status',
					'openclaw_message_send',
					'openclaw_schedule_create',
					'openclaw_schedule_list',
					'openclaw_session_list',
					'openclaw_session_send',
					'openclaw_memory_search'
				]
			};
			fs.writeFileSync('$CLAUDE_CONFIG', JSON.stringify(config, null, 2));
		" 2>/dev/null; then
			log_verbose "Added openclaw to $CLAUDE_CONFIG"
		else
			log_verbose "Could not update $CLAUDE_CONFIG"
		fi
	fi
else
	log_verbose "openclaw MCP server already configured or $CLAUDE_CONFIG not found"
fi

# --- Docker setup for secure-openclaw ---
OPENCLAW_PROJECT="${OPENCLAW_PROJECT:-$HOME/ws/git/src/demo/demo-openclaw}"
if [[ -d "$OPENCLAW_PROJECT" ]] && [[ -f "$OPENCLAW_PROJECT/docker-compose.yml" ]]; then
	log_verbose "OpenClaw Docker project found at $OPENCLAW_PROJECT"
	if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
		log_verbose "Docker is running, building secure-openclaw container"
		cd "$OPENCLAW_PROJECT"

		# Create .env if missing
		if [[ ! -f .env ]] && [[ -f .env.example ]]; then
			cp .env.example .env
			# Generate auth token
			TOKEN=$(openssl rand -hex 32)
			sed -i '' "s/OPENCLAW_AUTH_TOKEN=.*/OPENCLAW_AUTH_TOKEN=$TOKEN/" .env
			log_verbose "Created .env with generated auth token"
			log_verbose "IMPORTANT: Edit $OPENCLAW_PROJECT/.env and add ANTHROPIC_API_KEY"
		fi

		docker compose up -d --build
		log_verbose "secure-openclaw container started on port 18789"
	else
		log_verbose "Docker not available, skipping container setup"
		log_verbose "Install Docker Desktop and run: cd $OPENCLAW_PROJECT && scripts/setup.sh"
	fi
else
	log_verbose "OpenClaw project not found at $OPENCLAW_PROJECT"
	log_verbose "Clone demo-openclaw repo and run scripts/setup.sh"
fi

log_verbose "OpenClaw installation complete"
log_verbose "Use /openclaw command in Claude Code (requires plugin at $OPENCLAW_PROJECT)"
log_verbose "Or use MCP tools directly if openclaw MCP server is configured"
