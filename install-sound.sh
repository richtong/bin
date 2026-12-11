#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Install Sound applications
##    SystemEQ (free/OSS, GPLv3) - system-wide parametric EQ (10/31-band, biquad,
##      7 filter types) with AutoEQ support; replaces paid SoundSource (Rogue Amoeba)
##      macOS 14.4+ taps system audio natively (Process Tap), so no virtual driver is needed.
##      On macOS 13-14.3 it routes through BlackHole 2ch, installed here as a prereq.
##    Native macOS AirPlay (13+) covers AirPlay streaming to speakers (replaces Airfoil)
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
	log_verbose "Install SystemEQ - free parametric EQ system-wide (replaces SoundSource)"
	# macOS 14.4+ exposes a system audio tap, so SystemEQ needs no virtual driver there
	# (per denzam/SystemEQ-for-Mac README). Older macOS needs the BlackHole 2ch virtual sink to route audio through the EQ.
	if ! vergte "$(mac_version)" 14.4; then
		log_verbose "macOS $(mac_version) < 14.4: install BlackHole 2ch prereq"
		package_install blackhole-2ch
	fi
	# SystemEQ ships only from a third-party tap (no Homebrew core cask); tap + trust first.
	tap_install denzam/systemeq
	# `brew trust` exists only in Homebrew 6+; skip it on older versions so set -e does not abort
	if brew trust --help >/dev/null 2>&1; then brew trust --cask denzam/systemeq/systemeq; fi
	package_install denzam/systemeq/systemeq
fi
