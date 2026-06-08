#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install Redis via Homebrew and enable auto-start at login.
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

REDIS_TIMEOUT="${REDIS_TIMEOUT:-15}"

OPTIND=1
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install Redis and enable auto-start at login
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
log_verbose "install-redis: installing redis"
package_install redis

# ── 2. Enable auto-start via brew services ───────────────────────────────────
# brew services enable writes a LaunchAgent plist and loads it — no custom plist needed.
log_verbose "install-redis: enabling redis auto-start at login"
brew services enable redis 2>/dev/null || true

# Ensure it is running now
if ! redis-cli ping 2>/dev/null | grep -q PONG; then
	brew services start redis 2>/dev/null || true
fi

# ── 3. Wait for redis-cli ping (timeout ${REDIS_TIMEOUT}s) ───────────────────
log_verbose "install-redis: waiting for redis PONG (timeout ${REDIS_TIMEOUT}s)"
_redis_tries="$REDIS_TIMEOUT"
until redis-cli ping 2>/dev/null | grep -q PONG || [[ $_redis_tries -le 0 ]]; do
	sleep 1
	((_redis_tries--))
done

if ! redis-cli ping 2>/dev/null | grep -q PONG; then
	log_warning "install-redis: Redis did not become ready within ${REDIS_TIMEOUT}s"
	exit 1
fi
log_verbose "install-redis: Redis is ready"

# ── 4. Post-install verification ──────────────────────────────────────────────
log_verbose "install-redis: running post-install checks"
_ok=true

if redis-cli ping 2>/dev/null | grep -q PONG; then
	log_verbose "✅ redis-cli ping — PONG (Redis is accepting connections)"
else
	log_warning "❌ redis-cli ping did not return PONG"
	_ok=false
fi

if $_ok; then
	log_verbose "install-redis.sh: all checks passed"
else
	log_warning "install-redis.sh: one or more checks failed"
	exit 1
fi

log_verbose "install-redis.sh complete"
