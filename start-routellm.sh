#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start RouteLLM difficulty-routing server.
## Ported from lib/include.ai.mk routellm target.
##
## Usage: start-routellm.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
ROUTELLM_PORT="${ROUTELLM_PORT:-6060}"
ROUTELLM_CFG="${ROUTELLM_CFG:-$HOME/.config/routellm/config.yaml}"
WS_DIR="${WS_DIR:-$HOME/ws}"
TNE_LOG_DIR="${TNE_LOG_DIR:-$WS_DIR/logs}"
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

if nc -z localhost "$ROUTELLM_PORT" 2>/dev/null; then
	log "routellm already running on :$ROUTELLM_PORT"
	exit 0
fi

mkdir -p "$TNE_LOG_DIR"
log "Starting routellm on :$ROUTELLM_PORT..."
setsid bash -c "uvx routellm.server --config '$ROUTELLM_CFG' --port $ROUTELLM_PORT \
	</dev/null >>$TNE_LOG_DIR/routellm.log 2>&1" &>/dev/null &

timeout=20
until nc -z localhost "$ROUTELLM_PORT" 2>/dev/null; do
	sleep 1
	timeout=$((timeout - 1))
	[[ $timeout -gt 0 ]] || {
		echo "routellm did not start within 20s" >&2
		exit 1
	}
done
log "routellm ready on :$ROUTELLM_PORT"
