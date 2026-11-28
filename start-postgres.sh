#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start PostgreSQL via `brew services run` (no login auto-start) and ensure the litellm database exists.
## Ported from lib/include.ai.mk postgres target.
##
## Usage: start-postgres.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
POSTGRES_PORT="${POSTGRES_PORT:-5432}"
LITELLM_DB="${LITELLM_DB:-litellm}"
VERBOSE="${VERBOSE:-false}"

while [[ $# -gt 0 ]]; do
	case "$1" in
	-v) VERBOSE=true ;;
	-h | --help)
		grep "^##" "$0" | sed 's/^## \{0,1\}//'
		exit 0
		;;
	*)
		echo "Unknown flag: $1" >&2
		exit 1
		;;
	esac
	shift
done

# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

log() { if $VERBOSE; then echo "  $*"; fi; }

if nc -z localhost "$POSTGRES_PORT" 2>/dev/null; then
	log "postgres already running on :$POSTGRES_PORT"
else
	if ! command -v psql >/dev/null 2>&1; then
		echo "psql not found — run: install-ai.sh" >&2
		exit 1
	fi
	brew services run postgresql@17 2>/dev/null || brew services run postgresql 2>/dev/null || true
	timeout=30
	until nc -z localhost "$POSTGRES_PORT" 2>/dev/null; do
		sleep 1
		timeout=$((timeout - 1))
		[[ $timeout -gt 0 ]] || {
			echo "postgres did not become ready" >&2
			exit 1
		}
	done
	log "postgres ready on :$POSTGRES_PORT"
fi

psql -lqt 2>/dev/null | grep -q "$LITELLM_DB" || createdb "$LITELLM_DB" 2>/dev/null || true
