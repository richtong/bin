#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start Apache Tika document extraction server.
## Ported from lib/include.ai.mk tika target.
##
## Usage: start-tika.sh [--wait] [-v]
##   --wait  Block until Tika is ready (default: fire-and-forget)
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
TIKA_PORT="${TIKA_PORT:-9998}"
TIKA_VERSION="${TIKA_VERSION:-2.9.2}"
TIKA_JAR="${TIKA_JAR:-tika-server-standard-$TIKA_VERSION.jar}"
WS_DIR="${WS_DIR:-$HOME/ws}"
TNE_LOG_DIR="${TNE_LOG_DIR:-$WS_DIR/logs}"
VERBOSE="${VERBOSE:-false}"
WAIT=false

while [[ $# -gt 0 ]]; do
	case "$1" in
	--wait) WAIT=true ;;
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

if nc -z localhost "$TIKA_PORT" 2>/dev/null; then
	log "tika already running on :$TIKA_PORT"
	exit 0
fi

TIKA_JAR_PATH="$HOME/jar/$TIKA_JAR"
if [[ ! -f "$TIKA_JAR_PATH" ]]; then
	echo "Tika jar not found: $TIKA_JAR_PATH — download from https://tika.apache.org/download.html" >&2
	exit 1
fi

if ! command -v java >/dev/null 2>&1; then
	echo "java not found — Tika requires a JRE" >&2
	exit 1
fi

mkdir -p "$TNE_LOG_DIR"
log "Starting tika on :$TIKA_PORT..."
setsid bash -c "
	java -jar '$TIKA_JAR_PATH' \
		</dev/null >>$TNE_LOG_DIR/tika.log 2>&1
" &>/dev/null &

if $WAIT; then
	timeout=90
	until nc -z localhost "$TIKA_PORT" 2>/dev/null; do
		sleep 1
		timeout=$((timeout - 1))
		[[ $timeout -gt 0 ]] || {
			echo "tika did not start within 90s — check $TNE_LOG_DIR/tika.log" >&2
			exit 1
		}
	done
	log "tika ready on :$TIKA_PORT"
fi
