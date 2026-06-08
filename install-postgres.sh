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

# ── 2. Enable auto-start via brew services ───────────────────────────────────
# brew services enable writes a LaunchAgent plist and loads it — no custom plist needed.
log_verbose "install-postgres: enabling postgresql@17 auto-start at login"
brew services enable postgresql@17 2>/dev/null || true

# Ensure it is running now
if ! pg_isready -q 2>/dev/null; then
	brew services start postgresql@17 2>/dev/null || true
fi

# ── 3. Wait for pg_isready (timeout ${PG_TIMEOUT}s) ─────────────────────────
log_verbose "install-postgres: waiting for pg_isready (timeout ${PG_TIMEOUT}s)"
_pg_tries="$PG_TIMEOUT"
until pg_isready -q 2>/dev/null || [[ $_pg_tries -le 0 ]]; do
	sleep 1
	((_pg_tries--))
done

if ! pg_isready -q 2>/dev/null; then
	log_warning "install-postgres: PostgreSQL did not become ready within ${PG_TIMEOUT}s"
	exit 1
fi
log_verbose "install-postgres: PostgreSQL is ready"

# ── 4. Create litellm database (idempotent) ───────────────────────────────────
log_verbose "install-postgres: ensuring database '$LITELLM_DB' exists"
createdb "$LITELLM_DB" 2>/dev/null || true

# ── 5. Post-install verification ──────────────────────────────────────────────
log_verbose "install-postgres: running post-install checks"
_ok=true

if pg_isready -q 2>/dev/null; then
	log_verbose "✅ pg_isready — PostgreSQL is accepting connections"
else
	log_warning "❌ pg_isready failed"
	_ok=false
fi

if psql -lqt 2>/dev/null | grep -q "^\s*${LITELLM_DB}\s*|"; then
	log_verbose "✅ database '$LITELLM_DB' — exists"
else
	log_warning "❌ database '$LITELLM_DB' — not found"
	_ok=false
fi

if $_ok; then
	log_verbose "install-postgres.sh: all checks passed"
else
	log_warning "install-postgres.sh: one or more checks failed"
	exit 1
fi

log_verbose "install-postgres.sh complete"
