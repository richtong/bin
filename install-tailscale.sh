#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## install Tailscale and set MagicDNS
## ##@author Rich Tong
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
			Installs Tailscale and Magic DNS for current network
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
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

source_lib lib-util.sh lib-install.sh

if in_os mac; then

	# tailscale-app (cask) includes menu bar UI; MagicDNS is automatic
	# cask requires sudo for pkg installer (kernel extension)
	if [[ -d /Applications/Tailscale.app ]]; then
		log_verbose "Tailscale.app already installed (App Store or cask)"
	elif ! cask_install tailscale-app; then
		log_warning "tailscale-app cask needs sudo, falling back to CLI formula"
		log_warning "for GUI: brew install --cask tailscale-app (with sudo)"
		package_install tailscale
	fi

elif in_os linux; then

	# https://tailscale.com/kb/1031/install-linux/
	log_verbose "Install on linux just the command line"
	curl -fsSL https://tailscale.com/install.sh | sh
	if ! command -v tailscale; then
		log_error 1 "Could not install tailscale"
	fi
	log_verbose "Start tail scale and you logon with the URL supplied"
	sudo tailscale up

fi
