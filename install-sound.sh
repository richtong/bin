#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Install Sound applications
##    eqMac (free cask, bitgapp/eqMac) - system-wide EQ + volume mixer for macOS
##      Free tier: 10-band graphic EQ. Pro ($40 lifetime): true parametric EQ,
##      unlimited bands, AutoEQ headphone profiles, per-app volume mixer,
##      spatial audio. AutoEQ project recommends eqMac Expert as the macOS
##      parametric EQ standard. eqMac has its own virtual audio driver — no
##      BlackHole required.
##    Native macOS AirPlay (13+) covers AirPlay streaming to speakers (replaces Airfoil)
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
			Installs Sound Tools: eqMac
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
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
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-util.sh

if in_os mac; then
	log_verbose "Install eqMac - system-wide EQ and volume mixer (replaces SoundSource)"
	# Free tier installs via standard Homebrew cask — no tap or trust step needed.
	# Upgrade to eqMac Pro ($40 lifetime at https://eqmac.app/#pricing) for true
	# parametric EQ, AutoEQ headphone profiles, per-app volume mixer, and spatial audio.
	package_install eqmac
fi
