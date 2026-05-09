#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## install pomatez a free open-source Pomodoro timer for Mac
## https://github.com/zidoro/pomatez
##
## Known bugs (Electron app):
##   - Swallows ESC key globally via globalShortcut — transient; quit/relaunch fixes it
##     Symptom: ESC stops working in vim, Claude Code, iTerm2; `cat` shows nothing on ESC press
##   - Timer hangs on wait/break cycles — app freezes; force-quit and relaunch required
##     See: https://github.com/roldanjr/pomatez/issues/133
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

OPTIND=1

while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install Pomatez free Pomodoro timer for macOS
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -f $($FORCE && echo "do not ")force reinstall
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
		export FORCE
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done

# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-mac.sh lib-install.sh lib-util.sh

shift $((OPTIND - 1))

if in_os mac; then

	if [[ -e /Applications/Pomatez.app ]] && ! $FORCE; then
		log_exit "Pomatez already installed"
	fi

	declare -a cask_flags=()
	if $FORCE; then cask_flags+=(--force); fi

	log_verbose "Installing Pomatez via brew cask"
	cask_install ${cask_flags[@]+"${cask_flags[@]}"} pomatez

elif in_os linux; then

	log_warning "Pomatez has no snap or apt package — install manually from https://github.com/zidoro/pomatez/releases"

fi
