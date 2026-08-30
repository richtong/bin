#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start LM Studio's local inference server (lms CLI).
## Ported from lib/include.ai.mk lms-server target.
##
## Usage: start-lms-server.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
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

if ! command -v lms >/dev/null 2>&1; then
	echo "lms CLI not found — install LM Studio and its CLI (lms bootstrap)" >&2
	exit 1
fi

log "Starting LM Studio local server..."
lms server start
