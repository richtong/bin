#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
# Mise en place to replace asdf and direnv
# Used with chezmoi for templates and 1Password for secrets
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

OPTIND=1
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Mise En Place to manage environment variable and tool versions
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -f $($FORCE && echo "do not ")force install even $SCRIPTNAME exists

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
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-util.sh lib-config.sh

PACKAGE+=(
	mise
)

log_verbose "Install ${PACKAGE[*]}"
package_install "${PACKAGE[@]}"

# config_profile_nonexportable: set to .bashrc for alias and things that
for shell in bash zsh; do
	if ! config_mark "$(eval config_profile_nonexportable_$shell)"; then
		config_add "$(eval config_profile_nonexportable_$shell)" <<-EOF
			if command -v mise >/dev/null; then eval "\$(mise activate $shell)"; fi
			if command -v direnv >/dev/null; then eval "\$(direnv hook $shell)"; fi
		EOF
	fi
done
# Pure env export — migrated to config_profile_no_script per r-cto-dev145.
if ! config_mark "$(config_profile_no_script)"; then
	config_add "$(config_profile_no_script)" <<-EOF
		export MISE_EXPERIMENTAL=1
	EOF
	config_profile_no_script_wire_login
fi

log_verbose "Setup direnv allow directory (required for direnv allow to work)"
mkdir -p "$HOME/.local/share/direnv/allow"

# direnv's stdlib has no `use_mise` function — mise itself provides it via
# `mise direnv`. Sourcing the output into ~/.config/direnv/direnvrc defines
# use_mise globally so any .envrc can call `use mise`. Without this, every
# direnv reload emits "use_mise: command not found".
# https://mise.jdx.dev/direnv.html
log_verbose "Wire mise into direnvrc so 'use mise' resolves"
mkdir -p "$HOME/.config/direnv"
if ! config_mark "$HOME/.config/direnv/direnvrc"; then
	config_add "$HOME/.config/direnv/direnvrc" <<-'EOF'
		# Defines use_mise so .envrc files can call `use mise`.
		# https://mise.jdx.dev/direnv.html
		if command -v mise >/dev/null; then
			eval "$(mise direnv)"
		fi
	EOF
fi

log_verbose "Allow workspace .envrc if it exists"
# mise sources .envrc via _.source in mise.toml so direnv still manages
# complex env setup (op inject, git-crypt unlock, layout go/node/uv)
# while mise handles tool versions -- they coexist via this allow.
WORKSPACE_ENVRC="$(realpath "$SCRIPT_DIR/../.envrc" 2>/dev/null || true)"
if [[ -f "$WORKSPACE_ENVRC" ]]; then
	direnv allow "$WORKSPACE_ENVRC"
	log_verbose "direnv allowed: $WORKSPACE_ENVRC"
fi

log_verbose "Global mise settings"
if ! config_mark "$HOME/.config/mise/config.toml"; then
	config_add "$HOME/.config/mise/config.toml" <<-EOF
		min_version = "2024.9.5"

		[env]
		WS_DIR = '$HOME/ws'

		[tools]
		node = "latest"
		python = "latest"
		rust = "latest"
		go = "latest"
		java = "latest"
		ruff = "latest"
		uv = "latest"

		[settings]
		# install if not there
		not_found_auto_install = true
		# use uv environment if .python-version is set
		python.uv_venv_auto = true
	EOF
fi

log_verbose "Installing all tools declared in mise config"
mise install --yes 2>&1 || log_warning "mise install had errors, run 'mise install' manually"
log_verbose "Upgrading all tools to latest"
mise upgrade --yes 2>&1 || log_warning "mise upgrade had errors, run 'mise upgrade' manually"

log_verbose "Remember to convert all .tool-versions and .direnv to mise.toml"
log_verbose "for new directories, mise use node@22 python@3.12; mise set LOCAL_VAR=1"
log_verbose "update with mise selfupdate; mise up; mise up bump rarely to change versions"
log_verbose "new versions at mise ls-remote node; mise ls node for all local installs"
log_verbose "mise prune to remove old tool versions,"
