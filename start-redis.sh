#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start Redis via `brew services run` (no login auto-start) (needed for LiteLLM response caching).
## Ported from lib/include.ai.mk redis target.
##
## Usage: start-redis.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
REDIS_PORT="${REDIS_PORT:-6379}"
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

if nc -z localhost "$REDIS_PORT" 2>/dev/null; then
	log "redis already running on :$REDIS_PORT"
else
	if ! command -v redis-cli >/dev/null 2>&1; then
		echo "redis-cli not found — run: install-ai.sh" >&2
		exit 1
	fi
	brew services run redis 2>/dev/null || true
	timeout=30
	until nc -z localhost "$REDIS_PORT" 2>/dev/null; do
		sleep 1
		timeout=$((timeout - 1))
		[[ $timeout -gt 0 ]] || {
			echo "redis did not become ready" >&2
			exit 1
		}
	done
	log "redis ready on :$REDIS_PORT"
fi
