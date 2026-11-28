#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install PostgreSQL 17 via Homebrew, enable auto-start at login, and
## create the litellm database (used by LiteLLM spend tracking).
##
## brew services handles the LaunchAgent — no custom plist needed.
## Idempotent: safe to re-run.
##
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

LITELLM_DB="${LITELLM_DB:-litellm}"
PG_TIMEOUT="${PG_TIMEOUT:-15}"

OPTIND=1
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install PostgreSQL 17 and create the litellm database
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
		;&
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
source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh

# ── 1. Install ────────────────────────────────────────────────────────────────
log_verbose "install-postgres: installing postgresql@17"
package_install postgresql@17

# ── 2. No auto-start ────────────────────────────────────────────────────────
# Services start only via compass.sh (TNE_SERVICES=1), never at login.

log_verbose "install-postgres.sh complete (not started; compass.sh starts it)"
