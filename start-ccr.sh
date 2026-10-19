#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start Claude Code Router (CCR) at the configured port.
## BUG(2026-05-10): ccr start exits with code 1 even on success — daemon runs
## fine but the launcher has a wrong exit convention. Track:
##   github.com/musistudio/claude-code-router/issues/544
## Remove the || true below once fixed upstream.
## Ported from lib/include.ai.mk ccr target.
##
## Usage: start-ccr.sh [-v]
## @author Rich Tong
#
## DEPRECATED 2026-10-19 — CCR's only live consumer (claude-squad's ccr-code
## shim) is disabled. Kept, not removed (r-cai-fleet145-disable-dont-delete).
echo "start-ccr.sh: DEPRECATED — claude-squad is disabled; CCR has no active caller." >&2
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
CCR_PORT="${CCR_PORT:-3000}"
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

if nc -z localhost "$CCR_PORT" 2>/dev/null; then
	echo "ccr already running on :$CCR_PORT"
	exit 0
fi

mkdir -p "$TNE_LOG_DIR"
# || true: ccr start exits 1 on success (upstream bug)
setsid bash -c "ccr start </dev/null >>$TNE_LOG_DIR/ccr.log 2>&1 || true" &>/dev/null &
timeout=15
until nc -z localhost "$CCR_PORT" 2>/dev/null; do
	sleep 1
	timeout=$((timeout - 1))
	[[ $timeout -gt 0 ]] || {
		echo "ccr did not start within 15s" >&2
		exit 1
	}
done
echo "ccr ready on :$CCR_PORT"
