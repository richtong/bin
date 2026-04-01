#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## deploy TinyClaw messaging bridge for Claude Code agents
## Connects WhatsApp, Telegram, and Discord via TinyAGI/tinyclaw
##
## Platform Token Setup:
##
## WhatsApp (no token needed):
##   1. Run this script — TinyClaw starts and shows a QR code
##   2. On your phone: WhatsApp → Settings → Linked Devices → Link a Device
##   3. Scan the QR code displayed in the terminal
##   4. Add your phone number to ~/.tinyclaw/pairing.json allowed_senders
##
## Telegram:
##   1. Open Telegram and search for @BotFather
##   2. Send /newbot and follow the prompts (choose a name and username)
##   3. BotFather replies with a token like: 123456789:ABCdefGHIjklMNOpqrsTUVwxyz
##   4. Copy the token — pass via -t flag or edit ~/.tinyclaw/settings.json
##   5. Start a chat with your new bot (search its @username) and send /start
##   Docs: https://core.telegram.org/bots#botfather
##
## Discord:
##   1. Go to https://discord.com/developers/applications
##   2. Click "New Application" → give it a name → Create
##   3. Go to "Bot" in the left sidebar → click "Reset Token" → copy the token
##   4. Enable "Message Content Intent" under Privileged Gateway Intents
##   5. Go to "OAuth2" → "URL Generator" → select scopes: bot
##   6. Under "Bot Permissions" select: Send Messages, Read Message History
##   7. Copy the generated URL → open it → select your server → Authorize
##   8. Pass token via -D flag or edit ~/.tinyclaw/settings.json
##   Docs: https://discord.com/developers/docs/getting-started
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"

TINYCLAW_DIR="${TINYCLAW_DIR:-$HOME/.tinyclaw}"
TINYCLAW_HEARTBEAT="${TINYCLAW_HEARTBEAT:-3600}"
DISCORD_TOKEN="${DISCORD_TOKEN:-}"
TELEGRAM_TOKEN="${TELEGRAM_TOKEN:-}"
FORCE="${FORCE:-false}"
UNINSTALL="${UNINSTALL:-false}"
CHECK_ONLY="${CHECK_ONLY:-false}"

OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvfucD:t:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Deploys TinyClaw messaging bridge for Claude Code agents
			Connects WhatsApp + Telegram + Discord via TinyAGI/tinyclaw (MIT)

			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
				   -f $(! $FORCE || echo "do not ")force overwrite existing install
				   -u uninstall TinyClaw
				   -c check prerequisites only
				   -D Discord bot token (from Developer Portal)
				   -t Telegram bot token (from @BotFather)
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
	f)
		FORCE="$($FORCE && echo false || echo true)"
		;;
	u)
		UNINSTALL=true
		;;
	c)
		CHECK_ONLY=true
		;;
	D)
		DISCORD_TOKEN="$OPTARG"
		;;
	t)
		TELEGRAM_TOKEN="$OPTARG"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-util.sh lib-install.sh lib-config.sh lib-git.sh

# --- Uninstall ---
if $UNINSTALL; then
	if brew_is_installed tinyclaw 2>/dev/null; then
		log_verbose "Removing TinyClaw via Homebrew"
		brew uninstall tinyclaw
	else
		log_warning "TinyClaw not installed via Homebrew"
	fi
	if [[ -d "$HOME/.tinyclaw" ]]; then
		log_verbose "Removing config at $HOME/.tinyclaw"
		rm -rf "$HOME/.tinyclaw"
	fi
	log_verbose "TinyClaw removed"
	exit 0
fi

# --- Prerequisites ---
log_verbose "Checking prerequisites"
PREREQ_PACKAGES=(tmux jq)
if in_os mac; then
	brew_install "${PREREQ_PACKAGES[@]}"
else
	package_install "${PREREQ_PACKAGES[@]}"
fi

log_assert "command -v tmux" "tmux"
log_assert "command -v jq" "jq"
log_assert "command -v brew" "Homebrew"
log_assert "command -v claude" "Claude Code CLI"

if $CHECK_ONLY; then
	log_verbose "All prerequisites met"
	exit 0
fi

# --- Install via Homebrew tap ---
TINYCLAW_BREW_TAP="${TINYCLAW_BREW_TAP:-tne-ai/tne-tap}"

if brew_is_installed tinyclaw 2>/dev/null && ! $FORCE; then
	log_verbose "TinyClaw already installed via Homebrew"
else
	if $FORCE && brew_is_installed tinyclaw 2>/dev/null; then
		log_verbose "Force flag set, reinstalling via brew"
		brew reinstall "$TINYCLAW_BREW_TAP/tinyclaw"
	else
		log_verbose "Installing TinyClaw via Homebrew tap"
		tap_install "$TINYCLAW_BREW_TAP"
		brew_install tinyclaw
	fi
fi
TINYCLAW_DIR="$(brew --prefix)/opt/tinyclaw/libexec"
log_verbose "TinyClaw at $TINYCLAW_DIR"

# --- Workspace variables ---
# The workspace lives in $WS_DIR/git/src/sys/ (system infrastructure), not $HOME,
# because it is shared platform state, not user-specific data. The directory layout:
#   $WS_DIR/git/src/app/  - end-user-facing applications
#   $WS_DIR/git/src/sys/  - system infrastructure (Compass, TinyClaw, Troopship, etc.)
#   $WS_DIR/git/src/demo/ - time-boxed demos and proof-of-concepts
# WS_DIR is set by lib-util.sh and defaults to $HOME/ws.
TINYCLAW_WORKSPACE_REPO="${TINYCLAW_WORKSPACE_REPO:-tinyclaw-workspace}"
TINYCLAW_WORKSPACE_ORG="${TINYCLAW_WORKSPACE_ORG:-tne-ai}"
TINYCLAW_WORKSPACE_DIR="${TINYCLAW_WORKSPACE_DIR:-$WS_DIR/git/src/sys/$TINYCLAW_WORKSPACE_REPO}"

# --- Configure settings.json ---
TINYCLAW_CONFIG_DIR="${TINYCLAW_CONFIG_DIR:-$HOME/.tinyclaw}"
mkdir -p "$TINYCLAW_CONFIG_DIR"
SETTINGS_FILE="${SETTINGS_FILE:-$TINYCLAW_CONFIG_DIR/settings.json}"
log_verbose "Writing settings.json (all platforms enabled)"
# bot_token placeholders pass tinyclaw daemon validation;
# real secrets come from env vars (DISCORD_BOT_TOKEN, TELEGRAM_BOT_TOKEN)
# injected by 1Password via op inject in shell profiles.
# Agent working_directory values are relative to workspace.path.
if ! config_mark "$SETTINGS_FILE"; then
	# First run: merge initial structure into the _managed_by-seeded file
	jq --arg workspace_path "$TINYCLAW_WORKSPACE_DIR" \
		'. * {
		  workspace: { path: $workspace_path },
		  channels: {
		    enabled: ["whatsapp", "telegram", "discord"],
		    discord: { bot_token: "from-1password-env-DISCORD_BOT_TOKEN" },
		    telegram: { bot_token: "from-1password-env-TELEGRAM_BOT_TOKEN" },
		    whatsapp: {}
		  },
		  agents: {
		    "cmo28-tinyclaw-channels": {
		      name: "TinyClaw Channels",
		      provider: "anthropic",
		      model: "sonnet",
		      working_directory: "cmo28-tinyclaw-channels"
		    },
		    "cmo29-discord-community-manager": {
		      name: "Discord Community Manager",
		      provider: "anthropic",
		      model: "sonnet",
		      working_directory: "cmo29-discord-community-manager"
		    },
		    "cmo30-whatsapp-business-inquiries": {
		      name: "WhatsApp Business Inquiries",
		      provider: "anthropic",
		      model: "sonnet",
		      working_directory: "cmo30-whatsapp-business-inquiries"
		    }
		  },
		  models: {
		    provider: "anthropic",
		    anthropic: { model: "sonnet" }
		  },
		  monitoring: {
		    heartbeat_interval: 3600
		  }
		}' "$SETTINGS_FILE" >"${SETTINGS_FILE}.tmp" &&
		mv "${SETTINGS_FILE}.tmp" "$SETTINGS_FILE"
	log_verbose "settings.json initialised"
else
	# Already initialised: ensure workspace.path reflects the current environment
	log_verbose "Ensuring workspace.path in settings.json"
	jq --arg workspace_path "$TINYCLAW_WORKSPACE_DIR" \
		'.workspace.path = $workspace_path' "$SETTINGS_FILE" >"${SETTINGS_FILE}.tmp" &&
		mv "${SETTINGS_FILE}.tmp" "$SETTINGS_FILE"
fi

# Apply tokens if provided via flags
if [[ -n "$DISCORD_TOKEN" ]]; then
	log_verbose "Setting Discord bot token"
	jq --arg token "$DISCORD_TOKEN" \
		'.channels.discord.bot_token = $token' "$SETTINGS_FILE" >"${SETTINGS_FILE}.tmp" &&
		mv "${SETTINGS_FILE}.tmp" "$SETTINGS_FILE"
fi

if [[ -n "$TELEGRAM_TOKEN" ]]; then
	log_verbose "Setting Telegram bot token"
	jq --arg token "$TELEGRAM_TOKEN" \
		'.channels.telegram.bot_token = $token' "$SETTINGS_FILE" >"${SETTINGS_FILE}.tmp" &&
		mv "${SETTINGS_FILE}.tmp" "$SETTINGS_FILE"
fi

# --- Create data directories ---
log_verbose "Creating directory structure"
mkdir -p "$TINYCLAW_CONFIG_DIR"/{queue/{incoming,processing,outgoing},logs,channels,files,chats,events}

# --- Workspace repo sync ---
# The workspace must be a git repo so Claude CLI conversation continuity (-c flag) works.
log_verbose "Syncing workspace repo $TINYCLAW_WORKSPACE_ORG/$TINYCLAW_WORKSPACE_REPO"
git_install_or_update "$TINYCLAW_WORKSPACE_REPO" "$TINYCLAW_WORKSPACE_ORG" "$WS_DIR/git/src/sys"
log_verbose "Agent workspace at $TINYCLAW_WORKSPACE_DIR"

# --- Pairing allowlist ---
if ! config_mark "$TINYCLAW_CONFIG_DIR/pairing.json"; then
	jq '.allowed_senders = (.allowed_senders // [])' \
		"$TINYCLAW_CONFIG_DIR/pairing.json" >"$TINYCLAW_CONFIG_DIR/pairing.json.tmp" &&
		mv "$TINYCLAW_CONFIG_DIR/pairing.json.tmp" "$TINYCLAW_CONFIG_DIR/pairing.json"
	log_verbose "pairing.json initialised (add sender IDs after connecting)"
fi

# --- CLI check ---
log_assert "command -v tinyclaw" "tinyclaw CLI (installed via brew)"

# --- Cron jobs ---
log_verbose "Configuring cron jobs"
CRON_DIR="$TINYCLAW_CONFIG_DIR/cron"
mkdir -p "$CRON_DIR"

cat >"$CRON_DIR/daily-standup.md" <<-'EOF'
	# Daily Standup Summary
	Schedule: 0 9 * * 1-5
	Agent: tne-agent

	Prompt: |
	  Generate a daily standup summary:
	  1. Review git log for the last 24 hours across all repos in ~/ws/git/src/
	  2. List completed PRs, open PRs, and any failed CI builds
	  3. Summarize what was accomplished and what's planned for today
	  Format as a brief messaging-friendly message (no markdown tables).
EOF

cat >"$CRON_DIR/repo-health-check.md" <<-'EOF'
	# Repo Health Check
	Schedule: 0 12 * * 1-5
	Agent: tne-agent

	Prompt: |
	  Run a quick health check:
	  1. Check for uncommitted changes in ~/ws/git/src/ repos
	  2. Check for repos with branches more than 5 commits behind main
	  3. Check for stale branches (no commits in 7+ days)
	  4. Report any dependency security advisories (npm audit / pip audit)
	  Send a brief summary. If everything is clean, just say "All repos healthy."
EOF

cat >"$CRON_DIR/pr-review-reminders.md" <<-'EOF'
	# PR Review Reminders
	Schedule: 0 15 * * 1-5
	Agent: tne-agent

	Prompt: |
	  Check for PRs that need attention:
	  1. List any open PRs older than 24 hours without a review
	  2. List any PRs with requested changes that haven't been updated
	  3. List any PRs that are approved but not merged
	  Send a brief reminder for each. If no action needed, skip the message.
EOF

log_verbose "3 cron jobs configured: daily-standup, repo-health-check, pr-review-reminders"

# --- Summary ---
# shellcheck disable=SC2086
$VERBOSE && cat >&2 <<-EOF

	$SCRIPTNAME: === TinyClaw Deployment Complete ===

	$SCRIPTNAME: App:        $TINYCLAW_DIR
	$SCRIPTNAME: Config:     $TINYCLAW_CONFIG_DIR
	$SCRIPTNAME: Platforms:  WhatsApp + Telegram + Discord
	$SCRIPTNAME: Heartbeat:  Every ${TINYCLAW_HEARTBEAT}s
	$SCRIPTNAME: Cron:       $CRON_DIR/
	$SCRIPTNAME: Settings:   $SETTINGS_FILE

	$SCRIPTNAME: --- Quick Start ---

	$SCRIPTNAME:   cd $TINYCLAW_DIR && ./bin/tinyclaw start
	$SCRIPTNAME:   # or: npm start (if no CLI binary)

	$SCRIPTNAME: --- Platform Token Setup ---

	$SCRIPTNAME:   WhatsApp:   Scan QR code shown on first start (no token needed)
	$SCRIPTNAME:   Telegram:   $SCRIPTNAME -t <token-from-@BotFather>
	$SCRIPTNAME:   Discord:    $SCRIPTNAME -D <token-from-Developer-Portal>

	$SCRIPTNAME: --- Using TinyClaw with Claude Code ---

	$SCRIPTNAME:   TinyClaw bridges messaging platforms to Claude Code CLI sessions.
	$SCRIPTNAME:   Each incoming message spawns a Claude Code invocation via tmux.
	$SCRIPTNAME:
	$SCRIPTNAME:   How it works:
	$SCRIPTNAME:     1. TinyClaw watches enabled platforms for incoming messages
	$SCRIPTNAME:     2. Messages from allowed senders (pairing.json) are queued
	$SCRIPTNAME:     3. Each message triggers: claude --dangerously-skip-permissions "prompt"
	$SCRIPTNAME:     4. Claude Code runs in a tmux session with full tool access
	$SCRIPTNAME:     5. The response is sent back to the originating platform
	$SCRIPTNAME:
	$SCRIPTNAME:   Key files:
	$SCRIPTNAME:     $TINYCLAW_CONFIG_DIR/settings.json     Platform config and model settings
	$SCRIPTNAME:     $TINYCLAW_CONFIG_DIR/pairing.json       Allowed sender IDs (security allowlist)
	$SCRIPTNAME:     $TINYCLAW_CONFIG_DIR/workspace/          Agent working directories
	$SCRIPTNAME:     $TINYCLAW_CONFIG_DIR/cron/               Scheduled task definitions
	$SCRIPTNAME:     $TINYCLAW_CONFIG_DIR/logs/               Session and error logs
	$SCRIPTNAME:
	$SCRIPTNAME:   Common operations:
	$SCRIPTNAME:     tinyclaw start                   Start all enabled platforms
	$SCRIPTNAME:     tinyclaw stop                    Stop all sessions
	$SCRIPTNAME:     tinyclaw status                  Show active sessions
	$SCRIPTNAME:     tinyclaw attach                  Attach to tmux session (watch Claude work)
	$SCRIPTNAME:     tinyclaw logs                    Tail recent logs
	$SCRIPTNAME:
	$SCRIPTNAME:   Cron / heartbeat:
	$SCRIPTNAME:     TinyClaw runs a heartbeat every ${TINYCLAW_HEARTBEAT}s to check agent health.
	$SCRIPTNAME:     Cron jobs in $CRON_DIR/ define scheduled tasks (standup, health checks).
	$SCRIPTNAME:     Each cron job specifies a schedule and a prompt for Claude Code.
	$SCRIPTNAME:
	$SCRIPTNAME:   Tips:
	$SCRIPTNAME:     - Add your phone/user IDs to pairing.json before messaging the bot
	$SCRIPTNAME:     - Use CLAUDE.md in workspace dirs to customize agent behavior
	$SCRIPTNAME:     - Monitor logs for errors: tail -f $TINYCLAW_CONFIG_DIR/logs/*.log
	$SCRIPTNAME:     - Reinstall cleanly with: $SCRIPTNAME -f -v

EOF
