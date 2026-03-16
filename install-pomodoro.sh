#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## install pomatez a free open-source Pomodoro timer for Mac
## https://github.com/zidoro/pomatez
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

OPTIND=1
export FLAGS="${FLAGS:-""}"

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
shift $((OPTIND - 1))

# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

if [[ $SCRIPT_DIR =~ /Volumes ]]; then
	# shellcheck disable=SC1091
	source lib-install.sh lib-mac.sh lib-util.sh
else
	source_lib lib-install.sh lib-mac.sh lib-util.sh
fi

if in_os docker; then
	log_exit "no need for Pomatez in docker"
fi

if in_os mac; then

	if [[ -e /Applications/Pomatez.app ]] && ! $FORCE; then
		log_exit "Pomatez already installed"
	fi

	log_verbose "Installing Pomatez via brew cask"
	if $FORCE; then
		cask_install --force pomatez
	else
		cask_install pomatez
	fi

elif in_os linux; then

	log_warning "Pomatez has no snap or apt package — install manually from https://github.com/zidoro/pomatez/releases"

fi
