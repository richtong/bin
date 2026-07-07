#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Install Sound applications
##    SystemEQ (free/OSS, GPLv3) - true parametric EQ (10/31-band, biquad,
##      7 filter types) with AutoEQ support; replaces paid SoundSource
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
			Installs Sound Tools: SystemEQ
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
	log_verbose "Install SystemEQ - free true parametric EQ system-wide (replaces SoundSource)"
	# SystemEQ ships only from a third-party tap as of 2026-06-23; no Homebrew/cask formula.
	# Tap + trust required before the cask resolves.
	tap_install denzam/systemeq
	brew trust --cask denzam/systemeq/systemeq
	package_install denzam/systemeq/systemeq
fi
