#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Check AI provider API keys by curling each provider's /v1/models endpoint.
## Reports valid / expired / missing for every configured provider key.
##
## Sources lib-ai.sh and delegates to ai_check_api_keys() for parallel checks.
## Safe to call from install-ai.sh at the end as a verification step.
##
## @author Rich Tong
## @returns 0 if all configured providers respond 200, 1 if any fail
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
QUIET="${QUIET:-false}"
export FLAGS="${FLAGS:-""}"

OPTIND=1
while getopts "hdvq" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Check AI provider API keys — curl each provider's /v1/models
			usage: $SCRIPTNAME [ flags ]
			flags:
			       -h help
			       -d $($DEBUGGING && echo "no ")debugging
			       -v $($VERBOSE && echo "not ")verbose
			       -q $($QUIET && echo "not ")quiet (suppress per-key output; only print failures)
			exit codes:
			       0  all configured providers responded HTTP 200
			       1  one or more providers returned an error or are unreachable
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
	q)
		QUIET="$($QUIET && echo false || echo true)"
		export QUIET
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-ai.sh

# ── Run the key check ─────────────────────────────────────────────────────────
log_verbose "check-ai-keys: checking all configured AI provider API keys"

if $QUIET; then
	# Suppress stdout (valid lines), only stderr (failures) shows through
	if ai_check_api_keys "$@" >/dev/null; then
		log_verbose "check-ai-keys: all configured providers — valid"
		exit 0
	else
		exit 1
	fi
else
	if ai_check_api_keys "$@"; then
		log_verbose "check-ai-keys: all configured providers — valid"
		exit 0
	else
		log_warning "check-ai-keys: one or more providers failed — see above for details"
		exit 1
	fi
fi
