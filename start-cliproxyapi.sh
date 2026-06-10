#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start CLIProxyAPI subscription bridge (Gemini/Codex plan provider).
## Ported from lib/include.ai.mk cliproxyapi target.
##
## Usage: start-cliproxyapi.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
CLIPROXYAPI_PORT="${CLIPROXYAPI_PORT:-8317}"
CLIPROXYAPI_CFG="${CLIPROXYAPI_CFG:-$HOME/.config/cliproxyapi/config.yaml}"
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

if nc -z localhost "$CLIPROXYAPI_PORT" 2>/dev/null; then
	log "cliproxyapi already running on :$CLIPROXYAPI_PORT"
	exit 0
fi

command -v cliproxyapi >/dev/null 2>&1 || {
	echo "cliproxyapi not installed — brew install cliproxyapi" >&2
	exit 1
}

if [[ ! -f "$CLIPROXYAPI_CFG" ]]; then
	mkdir -p "$(dirname "$CLIPROXYAPI_CFG")"
	cp /opt/homebrew/etc/cliproxyapi.conf "$CLIPROXYAPI_CFG" 2>/dev/null ||
		{
			echo "cliproxyapi config not found — run: chezmoi apply" >&2
			exit 1
		}
	log "Seeded $CLIPROXYAPI_CFG from homebrew default"
fi

mkdir -p "$TNE_LOG_DIR"
log "Starting cliproxyapi on :$CLIPROXYAPI_PORT..."
setsid bash -c "cliproxyapi -config '$CLIPROXYAPI_CFG' \
	</dev/null >>$TNE_LOG_DIR/cliproxyapi.log 2>&1" &>/dev/null &

timeout=15
until nc -z localhost "$CLIPROXYAPI_PORT" 2>/dev/null; do
	sleep 1
	timeout=$((timeout - 1))
	[[ $timeout -gt 0 ]] || {
		echo "cliproxyapi did not start within 15s" >&2
		exit 1
	}
done
log "cliproxyapi ready on :$CLIPROXYAPI_PORT"
