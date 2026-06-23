#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## install 1Password
## @author Rich Tong
## @returns 0 on success
#
# https://news.ycombinator.com/item?id=9091691 for linux gui
# https://news.ycombinator.com/item?id=8441388 for cli
# https://www.npmjs.com/package/onepass-cli for npm package
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

# do not use OP_ as this is reserved for 1Password CLI
OP_API_INIT="${OP_API_INIT:-false}"
# 1Password account that holds the DevOps vault.
# OP_API_ACCOUNT_EMAIL is the human-readable identity; override to use a different account.
# OP_ACCOUNT is the standard 1Password env var read by all op commands — set it once here
# so every subsequent op call targets the right account without --account flags everywhere.
# Resolved email → user_uuid at runtime; no hardcoded IDs.
OP_API_ACCOUNT_EMAIL="${OP_API_ACCOUNT_EMAIL:user@example.com}"
# Derive shorthand from email domain prefix (user@example.com → tne). Override via OP_SHORTHAND env var.
export OP_SHORTHAND="${OP_SHORTHAND:-$(echo "$OP_API_ACCOUNT_EMAIL" | awk -F'[@.]' '{print $2}')}"
export OP_ACCOUNT="${OP_ACCOUNT:-$(op account list --format json 2>/dev/null | python3 -c "
import json, sys
for a in json.load(sys.stdin):
    if a.get('email') == '${OP_API_ACCOUNT_EMAIL}':
        print(a['user_uuid'])
        break
" 2>/dev/null)}"
OP_API_VAULT_DEFAULT="${OP_API_VAULT_DEFAULT:-DevOps}"
OP_API_KEY_DEFAULT="${OP_API_KEY_DEFAULT:-"api key"}"
# OP_API_VAULT="${OP_API_VAULT:-Private}"
VERSION="${VERSION:-8}"
DIRENV_PROFILE="${ENV_PROFILE:-true}"
DIRENV_PATH="${DIRENV_PATH:-$HOME/ws/git/src/.envrc}"
SANDBOX="${SANDBOX:-false}"
# only install in the GITHUB repo
SHELL_PROFILE="${SHELL_PROFILE:-true}"
SSH_CONFIG="${SSH_CONFIG:-"$HOME/.ssh/config"}"
SSH_SIGNING_KEY="${SSH_SIGNING_KEY:-false}"

USE_OP_INJECT="${USE_OP_INJECT:-true}" # op read is slower

OPTIND=1
export FLAGS="${FLAGS:-""}"
# deprecated
# Localstack
# 	plugin: localstack
# 	field: api key

while getopts "hdvfr:e:oc:nsk:x" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs 1Password
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -f $($FORCE && echo "do not ")force install even is 1Password exists
				   -n $($DIRENV_PROFILE && echo "no ")install variables in direnv (slow but secure)
				   -e install into .envrc for direnv if DIRENV is set (default: $DIRENV_PATH)
				   -s $($SHELL_PROFILE && echo "no ")install variables in shell (recommended)

				   -r 1Password version number (default: $VERSION)

				   -c 1Password default vault ($OP_API_VAULT_DEFAULT)
				   -k 1Passsword default key ($OP_API_KEY_DEFAULT)
				   -o $($OP_API_INIT && echo "No ")init for 1Password op plugins
				   -x $($USE_OP_INJECT && echo "no ")use op inject


			For plugins, you should set y our 1Password to use special names
			so that op plugin init can find them and tag them as 1Password Shell Plugins
			And it needs to have the right URL as well. Defaults to your private repo.

			If you do  not get the field names quite right, the CLI will let you search your
			vault and then will rename the field for you.

			AWS:
			plugins [aws, cdk]
			field: [access key id, secret access key]
			url: aws.com
			DigitalOcean:
				plugin: Doctl:
				field: token
				url: digitalocean.com
			GitHub:
				plugin: Gh
				field: token
				url: https://github.com/settings/tokens
			HuggingFace
				plugin: huggingface-cli
				field: user access token
				url: https://huggingface.co/settings/tokens
			OpenAI:
				plugin: [openai]
				field: api key

			To move to different user accounts look into your account names which
			you should set with domain hames to be convenient:
				op signin --account [tongfamily.com | tne.ai]

			To see different vaults you need to signin, you cannot see allvaults
			at once.

			Environment variables https://developer.1password.com/docs/cli/secret-references/
			op://<vault>/<item>[/<section]<field>?attribute=<attributed value>

			item: If the name is not unique, then you will get in op read the GUIDs
			vault: op list vault

			op signin --account tongfamily.com
			op run - looks for op:// in environment or file with --env-file= and populates for subshell
			op read - read specific secrets in scripts
			op plugin - to talk with third party CLIs
			op inject - the fastest option, compresses individual reads into a single thing

			Usage:

			cat "TOKEN=op://<vault>/Login Token/token" > .env
			op signin --account tongfamily.com
			op run --env-file=.env ./test_server.py

			To use with plugins, if you load the plugin then it will automatically send the crendentials over

			To use with direnv or scripts:

			1. First create a Unique name in your vault like $(OpenAI API Key) this must be unique
			2. In .envrc if you are using direnv call op
			export OPENAI_KEY="$(op item get 'OpenAI API Key' --field 'api key' --reveal)"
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
	o)
		OP_API_INIT="$($OP_API_INIT && echo false || echo true)"
		export OP_API_INIT
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	r)
		VERSION="$OPTARG"
		;;
	e)
		DIRENV_PATH="$OPTARG"
		;;
	c)
		OP_API_VAULT_DEFAULT="$OPTARG"
		;;
	k)
		OP_API_KEY_DEFAULT="$OPTARG"
		;;
	n)
		DIRENV_PROFILE="$($DIRENV_PROFILE && echo false || echo true)"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

# just source if we are running in a mountable drive
if [[ $SCRIPT_DIR =~ /Volumes ]]; then
	# shellcheck disable=SC1091
	source lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh lib-secrets.sh
else
	source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh lib-secrets.sh
fi

if in_os linux && linux_version ubuntu; then

	if $SANDBOX; then
		log_verbose "Install Linux graphical 1Password without cli or ssh-agent"
		flatpak_install 1password
		log_verbose "Also install the browser extensions manually"
	else
		if [[ ! -e /usr/share/keyrings/1password-archive-keyring.gpg ]]; then
			curl -sS https://downloads.1password.com/linux/keys/1password.asc | sudo gpg --dearmor --output /usr/share/keyrings/1password-archive-keyring.gpg
		fi
		if ! grep -q "1passw0rd-archive-keyring" /etc/apt/sources.list.d/1password.list; then
			echo 'deb [arch=amd64 signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] https://downloads.1password.com/linux/debian/amd64 stable main' | sudo tee /etc/apt/sources.list.d/1password.list
		fi
		if [[ ! -e /etc/debsig/policies/AC2D62742012EA22/1password.pol ]]; then
			sudo mkdir -p /etc/debsig/policies/AC2D62742012EA22/
			curl -sS https://downloads.1password.com/linux/debian/debsig/1password.pol | sudo tee /etc/debsig/policies/AC2D62742012EA22/1password.pol
		fi
		if [[ ! -e /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg ]]; then
			sudo mkdir -p /usr/share/debsig/keyrings/AC2D62742012EA22
			curl -sS https://downloads.1password.com/linux/keys/1password.asc | sudo gpg --dearmor --output /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg
		fi
		sudo apt update && sudo apt install 1password
	fi

elif in_os mac; then

	# if ! $FORCE && [[ -n $(find /Applications -maxdepth 1 -name "1Password*" -print -quit) ]]; then
	# 	log_verbose "1Password for Mac already installed"
	# 	exit
	# fi

	log_verbose using brew to install on Mac 1Password and the CLI
	if ! package_install 1password; then
		log_verbose "brew install failed trying to download the package"
		# download_url_open "https://d13itkw33a7sus.cloudfront.net/dist/1P/mac4/1Password-6.0.2.zip"
		# more general location
		# usage: download_url url [dest_file [dest_dir [md5 [sha256]]]]
		# Have to increment the OPM number as versions increase
		log_verbose "installed 1Password Version $VERSION"
		download_url_open "https://app-updates.agilebits.com/download/OPM$VERSION" "1Password.pkg"
	fi
	log_verbose "Install 1password for safari"
	mas_install 1569813296

fi

PACKAGE+=(
	1password-cli
	cliclick # used below to auto-toggle 1Password Developer settings
)

log_verbose "Install ${PACKAGE[*]}"
package_install "${PACKAGE[@]}"

log_verbose "Verify (and auto-enable) 1Password SSH agent + CLI integration"
# https://developer.1password.com/docs/cli/get-started/#step-2-turn-on-the-1password-desktop-app-integration
#
# Strategy: probe ground-truth state first, click only what's off.
# - SSH agent state: socket file + ssh-add -l responsiveness
# - CLI integration state: op whoami exit code
# - Clicking is via cliclick (System Events `click` doesn't fire SwiftUI
#   radio buttons in 1Password 8). Coordinates are read from the live AX
#   tree, not hardcoded — robust against window resize / layout drift.
# - Idempotent: a successful re-run does no clicking.
#
# Requirements (one-time, manual):
#   1. Accessibility permission for the calling terminal app:
#      System Settings → Privacy & Security → Accessibility → enable iTerm/Terminal
#   2. 1Password unlocked at least once.

OP_SSH_AGENT_SOCK="$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"

op_ssh_agent_ready() {
	[[ -S $OP_SSH_AGENT_SOCK ]] || return 1
	SSH_AUTH_SOCK="$OP_SSH_AGENT_SOCK" ssh-add -l >/dev/null 2>&1
}

op_cli_integration_ready() {
	command -v op >/dev/null && op whoami >/dev/null 2>&1
}

# op_accessibility_granted: probe whether AppleScript UI scripting works.
# When not granted, System Events refuses to read 1Password's AX tree and
# all clicks silently no-op.
op_accessibility_granted() {
	osascript -e 'tell application "System Events" to UI elements enabled' 2>/dev/null | grep -q true
}

# op_open_developer_pane: ensure Settings is open and Developer pane is
# visible. Echoes "ok" on success, empty on failure.
op_open_developer_pane() {
	# Open Settings via menu (idempotent — no-op if already open).
	osascript >/dev/null 2>&1 <<-'APPLESCRIPT'
		tell application "1Password" to activate
		delay 0.5
		tell application "System Events"
			tell process "1Password"
				try
					-- Already open?
					repeat with w in (every window)
						if (name of w) is "Settings" then return
					end repeat
				end try
				try
					click menu item "Settings…" of menu "1Password" of menu bar 1
				end try
			end tell
		end tell
	APPLESCRIPT
	sleep 2

	# Get Developer radio button coords (or empty if missing).
	local coords
	coords=$(
		osascript 2>/dev/null <<-'APPLESCRIPT'
			tell application "System Events"
				tell process "1Password"
					set sw to missing value
					repeat with w in (every window)
						try
							if (name of w) is "Settings" then
								set sw to w
								exit repeat
							end if
						end try
					end repeat
					if sw is missing value then return ""
					set elts to entire contents of sw
					repeat with i from 1 to (count of elts)
						set elt to item i of elts
						try
							if ((class of elt) as string is "radio button") and ((name of elt) as string is "Developer") then
								set p to position of elt
								set sz to size of elt
								return ((item 1 of p) + ((item 1 of sz) / 2) as integer) & "," & ((item 2 of p) + ((item 2 of sz) / 2) as integer)
							end if
						end try
					end repeat
					return ""
				end tell
			end tell
		APPLESCRIPT
	)
	if [[ -z $coords ]]; then return 1; fi

	cliclick "c:$coords"
	sleep 1.2

	# Confirm Developer pane is rendered: SSH-related checkbox should be present.
	for _ in 1 2 3 4 5; do
		osascript 2>/dev/null <<-'APPLESCRIPT' | grep -q yes && return 0
			tell application "System Events"
				tell process "1Password"
					set sw to missing value
					repeat with w in (every window)
						try
							if (name of w) is "Settings" then
								set sw to w
								exit repeat
							end if
						end try
					end repeat
					if sw is missing value then return "no"
					set elts to entire contents of sw
					repeat with i from 1 to (count of elts)
						set elt to item i of elts
						try
							if ((class of elt) as string is "checkbox") and ((name of elt) as string is "Use the SSH Agent") then return "yes"
						end try
					end repeat
					return "no"
				end tell
			end tell
		APPLESCRIPT
		sleep 0.5
	done
	return 1
}

# op_checkbox_coords NAME: echo "X,Y" of a checkbox by exact name in Settings, or empty.
op_checkbox_coords() {
	local target="$1"
	osascript 2>/dev/null <<-APPLESCRIPT
		tell application "System Events"
			tell process "1Password"
				set sw to missing value
				repeat with w in (every window)
					try
						if (name of w) is "Settings" then
							set sw to w
							exit repeat
						end if
					end try
				end repeat
				if sw is missing value then return ""
				set elts to entire contents of sw
				repeat with i from 1 to (count of elts)
					set elt to item i of elts
					try
						if ((class of elt) as string is "checkbox") and ((name of elt) as string is "$target") then
							set p to position of elt
							set sz to size of elt
							if (item 2 of sz) is 0 then return ""  -- scrolled off-screen
							return ((item 1 of p) + ((item 1 of sz) / 2) as integer) & "," & ((item 2 of p) + ((item 2 of sz) / 2) as integer)
						end if
					end try
				end repeat
				return ""
			end tell
		end tell
	APPLESCRIPT
}

# op_enable_toggle CHECKBOX_NAME PROBE_FUNC: click toggle only if probe says off,
# then re-probe to confirm. Returns 0 on success or no-op, 1 on failure.
op_enable_toggle() {
	local name="$1" probe="$2"
	if $probe; then
		log_verbose "  $name already on (skip)"
		return 0
	fi
	log_verbose "  $name is off — clicking via cliclick"
	local coords
	coords=$(op_checkbox_coords "$name")
	if [[ -z $coords ]]; then
		log_warning "  $name: could not locate checkbox in Settings (off-screen or renamed?)"
		return 1
	fi
	cliclick "c:$coords"
	# Wait up to 4s for the state probe to flip.
	for _ in 1 2 3 4; do
		sleep 1
		$probe && {
			log_verbose "  $name: now on"
			return 0
		}
	done
	log_warning "  $name: clicked but probe still failing"
	return 1
}

if in_os mac; then
	open -a "1Password.app" || log_warning "Could not open 1Password.app"

	# Auto-toggle ONLY the SSH agent: its probe (socket + ssh-add -l) is
	# deterministic, so we never click destructively. CLI integration has no
	# reliable probe (op whoami fails for "toggle off" OR "no signin this
	# session" — indistinguishable), so we prompt for that one.
	if op_ssh_agent_ready; then
		log_verbose "1Password SSH agent already on"
	else
		if ! op_accessibility_granted; then
			log_warning "SSH agent off; cannot auto-enable: Accessibility not granted."
			log_warning "System Settings > Privacy & Security > Accessibility → enable your terminal."
			open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" || true
		elif ! command -v cliclick >/dev/null; then
			log_warning "SSH agent off; cliclick missing. brew install cliclick && re-run."
		else
			log_verbose "SSH agent off — navigating Settings → Developer to toggle"
			if op_open_developer_pane; then
				op_enable_toggle "Use the SSH Agent" op_ssh_agent_ready || true
			else
				log_warning "Could not open Developer pane automatically."
			fi
		fi
	fi

	# Report on both. SSH-agent state should now be ON if auto-toggle worked.
	if op_ssh_agent_ready; then
		log_verbose "1Password SSH agent: ON"
	else
		log_warning "1Password SSH agent: OFF — toggle Settings > Developer > Use the SSH Agent manually"
	fi

	if op_cli_integration_ready; then
		log_verbose "1Password CLI integration: ON (op whoami succeeded)"
	else
		log_warning "1Password CLI integration: 'op whoami' failed. Two possible causes:"
		log_warning "  (a) Settings > Developer > Integrate with 1Password CLI is off — enable it, or"
		log_warning "  (b) you have not signed in to op in this terminal — run: eval \"\$(op signin)\""
		log_warning "We do not auto-toggle (a) because (b) is indistinguishable from it and a"
		log_warning "blind click would disable the toggle if it's actually on."
	fi
	log_verbose "Also recommend enabling: Settings > Developer > Check for developer credentials on disk"
fi

# https://developer.1password.com/docs/cli/shell-plugins/github/
# -brew - only need brew if you are hitting the github api rate limit when
# searching brew
# cdk - aws cloud development kit
# doctl - DigitalOcean CLI
# localstack - aws local development has a low cost cloud
# oaieval - OpenAI not needed and will cause duplicated .envrc
# oaievalset - OpenAI
log_warning "aws anc cdk should not use access key's, instead, use aws sso login"
PLUGIN+=(
	# aws
	# cdk
	doctl
	# gh  # uses gh auth login (OAuth) not op plugin — 1Password SSH agent handles git, not gh API
	huggingface-cli
	# localstack  # deprecated
	openai
	oaieval
	oaievalset
)

# 1Password API keys, tokens without secrets but which should go into DIRENV
ENTRY+=(
	openrouter
	replicate
	groq
	anthropic
)

# API key metadata is in ~/ws/git/src/lib/api-keys.yaml
# Loaded via lib-secrets.sh: op_load_api_keys writes op:// refs to the shell profile
# and op_write_equivalents writes VAR="$OTHER_VAR" alias lines.

# this creates a ./.op directory in the CWD so make sure we are at HOME

WORKING_DIR="$PWD"
PUSHED=false
# Run op plugin init when:
#   - signed in (op whoami succeeds) AND plugins.sh missing/empty (first-time setup), OR
#   - OP_API_INIT=true explicitly requested (re-init), OR
#   - FORCE=true (re-run everything)
# op plugin init is interactive — it prompts to link vault items. It silently skips
# already-configured plugins on re-runs, so running it on first signin is safe.
if { op whoami >/dev/null 2>&1 && [[ ! -s $HOME/.config/op/plugins.sh ]]; } || $OP_API_INIT || $FORCE; then
	if ! pushd "$HOME" >/dev/null; then
		log_warning "Could not go to HOME $HOME will create .op in $CWD"
		PUSHED=true
	fi
	for PLUG in "${PLUGIN[@]}"; do
		log_verbose "Installing $PLUG"
		op plugin init "$PLUG" || true # requires interactive terminal; skips gracefully if not
	done
fi

if $PUSHED && ! popd >/dev/null; then
	log_warning "Could not return to execution directory $WORKING_DIR"
fi

# signin is now sticky by default and my.1password.com has multiple
# accounts and no way to pick so disable this
# log_verbose "Installing auto login"
# for PROFILE in "" "$(config_profile_zsh)"; do
# 	if ! config_mark "$PROFILE"; then
# 		config_add "$PROFILE" <<-EOF
# 			# shellcheck disable=SC2086
# 			if command -v op >/dev/null && [ -n "${OP_SESSION+n}" ]; then
# 			eval "$(op signin)"; fi
# 	EOF
# 	fi
# done

# usage: 1password_export [profile file]
1password_export() {
	local profile_file="${1:-$config_profile}"
	log_verbose "1password export to file $profile_file (keys from api-keys.yaml via lib-secrets.sh)"

	log_verbose "Plan/OAuth flags: do not load API keys if the matching plan login is active"
	config_add "$profile_file" <<-EOF
		# r-cto-dev145 Law I: no op whoami probe — real op inject is the readiness signal.
		# r-cto-dev145 daemon-dedup: kill stale duplicate op daemons before any op call.
		if command -v op >/dev/null 2>&1 && [[ "\$(pgrep -c 'op daemon')" -gt 1 ]]; then
		  echo "[1Password] multiple op daemons detected — killing duplicates" >&2
		  pkill -9 -f 'op daemon' 2>/dev/null
		fi
		# Guard: skip in non-interactive contexts (CI, bash -c, op run --); load at most once per tree.
		if [[ -t 0 ]] && [[ -z "\${_TNE_SECRETS_LOADED:-}" ]]; then
		export _TNE_SECRETS_LOADED=1
		# Fast probe: bail if 1Password daemon is unresponsive rather than hanging indefinitely.
		if ! timeout 3 sh -c 'echo "export _OP_PROBE=1" | op inject' >/dev/null 2>&1; then
		  echo "ERROR: 1Password not signed in or daemon timeout — secrets not loaded. Run: eval \"\\$(op signin --account tne.ai)\"" >&2
		else
		# note that you need cat <<'EOF' because in a \$() the EOF is captured by the subshell
		eval "\$(cat <<'EOF' | timeout 60 op inject
		# Plan/OAuth flags — set to true when using the subscription login rather than an API key.
		# When set, install-1password.sh skips loading the corresponding API key from 1Password,
		# and the respective CLI uses its stored OAuth credentials instead.
		export ANTHROPIC_MAX=true     # claude /login — Claude Max plan covers Claude Code
		export GEMINI_OAUTH=true      # gemini auth login — Google account / Gemini plan
		export CODEX_CHATGPT=true     # codex login — ChatGPT plan covers Codex CLI
		if ! command -v claude >/dev/null || ! \$ANTHROPIC_MAX; then
			# [[ -v ANTHROPIC_API_KEY ]] || export "ANTHROPIC_API_KEY"="$(op item get "Anthropic API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
			[[ -v ANTHROPIC_API_KEY ]] || export ANTHROPIC_API_KEY="op://<vault>/Anthropic API Key Dev/api key"
		fi
	EOF

	# Write op:// references for all keys defined in api-keys.yaml
	op_load_api_keys "$profile_file"

	config_add "$profile_file" <<-INSERTEOF
		EOF
		)" || echo "ERROR: op inject failed — run: eval \"\$(op signin --account tne.ai)\"" >&2
		fi  # end: timeout probe succeeded
		fi
	INSERTEOF

	# Write VAR="$OTHER_VAR" alias lines (outside op inject block)
	op_write_equivalents "$profile_file"

}

if $DIRENV_PROFILE; then
	log_verbose "Install these in the universal export for the user"
	log_verbose "Installing in direnv is slow"
	touch "$DIRENV_PATH"
	if ! config_mark ${FORCE:+-f} "$DIRENV_PATH"; then
		# Wrap in TTY + dedup guard — direnv is re-sourced on every cd;
		# skip instantly in non-interactive contexts; load at most once per process tree.
		config_add "$DIRENV_PATH" <<-'GUARDEOF'
			if [[ -t 0 ]] && [[ -z "${_TNE_SECRETS_LOADED:-}" ]]; then
			export _TNE_SECRETS_LOADED=1
		GUARDEOF
		1password_export "$DIRENV_PATH"
		config_add "$DIRENV_PATH" <<-'GUARDEOF'
			fi # _TNE_SECRETS_LOADED guard
		GUARDEOF
	fi
fi

# Both ~/.bash_profile AND ~/.zshrc receive the same secrets block intentionally.
# r-cto-dev146: install for both shells.
# Bash login profile (~/.bash_profile): op inject (secrets, login-only).
# Bash interactive profile (~/.bashrc): op completion (interactive-only per r-cto-dev145).
# Zsh login profile (~/.zprofile): op inject (secrets, login-only).
# Zsh interactive profile (~/.zshrc): plugins+=(1password) (oh-my-zsh, interactive-only).
#
# Both shell login profiles use _TNE_SECRETS_LOADED to prevent double-injection.

# Bash completion → ~/.bashrc (interactive shell — completions are never login-only)
log_verbose "Add bash op completion to $(config_profile_nonexportable_bash)"
if ! config_mark ${FORCE:+-f} "$(config_profile_nonexportable_bash)" "#" "" "Added by $SCRIPTNAME bash-completion"; then
	config_add "$(config_profile_nonexportable_bash)" <<-EOF
		# shellcheck disable=SC1090
		# r-cto-dev145 Law II: eval, not source <(...) — process substitution leaks the writer process.
		command -v op >/dev/null 2>&1 && eval "\$(op completion bash 2>/dev/null)" || true
		if [[ -e \$HOME/.config/op/plugins.sh ]]; then . "\$HOME/.config/op/plugins.sh"; fi
	EOF
fi

# Bash op inject → ~/.bash_profile (login shell — op inject is login-only, r-cto-dev145)
log_verbose "Add bash op inject to $(config_profile_bash)"
if ! config_mark ${FORCE:+-f} "$(config_profile_bash)"; then
	if $SHELL_PROFILE; then
		config_add "$(config_profile_bash)" <<-EOF
			# op inject: skip in non-interactive contexts; run at most once per login shell.
			if [[ -t 0 ]] && [[ -z "\${_TNE_SECRETS_LOADED:-}" ]]; then
			export _TNE_SECRETS_LOADED=1
		EOF
		log_verbose "adding 1password_export to bash login profile"
		1password_export "$(config_profile_bash)"
		config_add "$(config_profile_bash)" <<-EOF
			fi
		EOF
	fi
fi

# Zsh interactive → ~/.zshrc: op plugins.sh source + guarded zinit snippet.
# OMZP::1password unconditionally runs `op completion zsh &|` (background, disowned)
# on every load. Non-interactive login shells (Claude Code Bash tool, direnv, launchd)
# must never trigger this — the 1Password daemon may be locked or slow, causing hundreds
# of sleeping SN-state background jobs to accumulate. [[ -o interactive ]] is the guard.
# Do NOT use plugins+=(1password): oh-my-zsh is already sourced before this block runs
# in .zshrc, so the array append is a no-op — the zinit snippet is the real loader.
if ! config_mark ${FORCE:+-f} "$(config_profile_nonexportable_zsh)" "#" "" "Added by $SCRIPTNAME zsh"; then
	config_add "$(config_profile_nonexportable_zsh)" <<-'EOF'
		if [[ -e $HOME/.config/op/plugins.sh ]]; then . "$HOME/.config/op/plugins.sh"; fi
		[[ -o interactive ]] && zinit snippet OMZP::1password
	EOF
fi

# Zsh op inject → ~/.zprofile (zsh login profile — secrets are login-only, r-cto-dev145)
# ~/.zprofile sources ~/.profile (wired by pre-install.sh), then this block adds op inject.
# Distinct marker avoids collision with the .zshrc block above.
log_verbose "Add zsh op inject to $(config_profile_zsh)"
if ! config_mark ${FORCE:+-f} "$(config_profile_zsh)" "#" "" "Added by $SCRIPTNAME zsh-inject"; then
	if $SHELL_PROFILE; then
		config_add "$(config_profile_zsh)" <<-EOF
			# op inject: skip in non-interactive contexts; run at most once per zsh login shell.
			if [[ -t 0 ]] && [[ -z "\${_TNE_SECRETS_LOADED:-}" ]]; then
			export _TNE_SECRETS_LOADED=1
		EOF
		log_verbose "adding 1password_export to zsh login profile"
		1password_export "$(config_profile_zsh)"
		config_add "$(config_profile_zsh)" <<-EOF
			fi
		EOF
	fi
fi

# Ensure the tne.ai account is registered in ~/.config/op/config.
# When desktop app integration is ON, op account add redirects to the app and
# does not write to config — op whoami then fails because only the first-registered
# account (tongfamily.com) is in config. Adding explicitly fixes this.
log_verbose "Ensuring 1Password accounts are registered in op config"
for _op_email in "${OP_API_ACCOUNT_EMAIL:user@example.com}" "user@example.com"; do
	_op_shorthand="$(echo "$_op_email" | awk -F'[@.]' '{print $2}')"
	if ! op account list --format json 2>/dev/null | python3 -c "
import json, sys
accounts = json.load(sys.stdin)
emails = [a.get('email','') for a in accounts]
exit(0 if '${_op_email}' in emails else 1)
" 2>/dev/null; then
		log_verbose "Adding $_op_email (shorthand: $_op_shorthand) to op config"
		op account add --address my.1password.com --email "$_op_email" --shorthand "$_op_shorthand" 2>/dev/null || true
	else
		log_verbose "$_op_email already registered — re-adding to ensure shorthand is set"
		op account add --address my.1password.com --email "$_op_email" --shorthand "$_op_shorthand" 2>/dev/null || true
	fi
done
unset _op_email

# Sign in to 1Password CLI. Two paths:
#   - Desktop app integration ON: op whoami succeeds without any signin (proxies via app)
#   - Desktop app integration OFF: eval "$(op signin)" prompts interactively for Touch ID / master password
# eval is required — op signin outputs shell exports (OP_SESSION_*) that must be eval'd to take effect.
log_verbose "Signing in to 1Password CLI"
if op whoami >/dev/null 2>&1; then
	log_verbose "1Password CLI already signed in (desktop app integration active)"
elif eval "$(op signin --account "${OP_SHORTHAND:-$OP_ACCOUNT}" 2>&1)"; then
	log_verbose "1Password CLI signin successful"
else
	log_warning "op signin failed (may need interactive 1Password approval)"
	log_warning "  Run manually: eval \"\$(op signin)\""
fi

log_verbose "Add .ssh/config settings for 1Password"
# need the forward agent so the 1Password goes there
if ! config_mark "$SSH_CONFIG"; then
	config_add "$SSH_CONFIG" <<-EOF
		Host *
			IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
			XAuthLocation /opt/X11/bin/xauth
			ForwardX11Timeout 596h
			# https://docs.github.com/en/authentication/connecting-to-github-with-ssh/using-ssh-agent-forwarding
			ForwardAgent Yes
	EOF
fi

if $SSH_SIGNING_KEY; then
	# This signing not working for ubuntu
	# https://docs.github.com/en/authentication/managing-commit-signature-verification/telling-git-about-your-signing-key
	log_verbose "use ssh key for signing commits"
	git config --global gpg.format ssh
	# disable because op returns a double quoted string
	# shellcheck disable=SC2046
	log_verbose "add signing key"
	# FIX this only adds the first id_ed25519
	git config --global user.signingkey "$(op item get "GitHub SSH Key" --fields "public key" --reveal)"
	if in_os mac; then
		# log_verbose "add 1password as app"
		# git config --global 'gpg "ssh".program' "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
		git config --global gpg.ssh.program "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
	fi
	# a bug so do not enable
	log_verbose "enable signing"
	git config --global commit.gpgsign true
fi
