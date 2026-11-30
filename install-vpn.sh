#!/usr/bin/env bash
##
## Installs VPN and privacy applications
## Default: installs NordVPN, NordLocker and NordPass
## Proton (VPN, Mail, Drive, Pass, Mail Bridge) is DEPRECATED; with -p flag installs it
##
## https://nordvpn.com/download/linux/
## https://nordlocker.com/
## https://nordpass.com/
## https://proton.me/ (deprecated)
##
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
OPTIND=1
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
PROTON="${PROTON:-false}"
export FLAGS="${FLAGS:-""}"

while getopts "hdvp" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs VPN and privacy applications
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $($DEBUGGING || echo "no ")debugging
				   -v $($VERBOSE || echo "not ")verbose
				   -p install deprecated Proton apps instead of Nord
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
	p)
		PROTON=true
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

source_lib lib-install.sh lib-util.sh

if ! $PROTON; then
	log_verbose "Installing NordVPN, NordLocker, NordPass"
	DEB="${DEB:-"https://repo.nordvpn.com/deb/nordvpn/debian/pool/main/nordvpn-release_1.0.0_all.deb"}"
	if in_os mac; then
		package_install nordvpn nordlocker nordpass
	elif in_os linux; then
		log_verbose "No Snap so install from repo"
		download_url "$DEB"
		sudo apt-get install "$WS_DIR/cache/$(basename "$DEB")"
		sudo apt-get update
		sudo apt-get install nordvpn
		snap_install nordvpn-electron nordpass
		log_verbose "NordLocker has no Linux client"
	fi
else
	# DEPRECATED: replaced by Nord apps (NordVPN, NordLocker, NordPass)
	log_warning "Proton applications are deprecated; use Nord (run without -p)"
	if in_os mac; then
		package_install protonvpn proton-mail proton-drive proton-pass proton-mail-bridge
	elif in_os linux; then
		log_verbose "Proton apps on Linux require manual download from https://proton.me/"
		log_verbose "See https://protonvpn.com/download/linux/ for ProtonVPN"
	fi
fi
