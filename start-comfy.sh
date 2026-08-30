#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start ComfyUI Desktop.
## Ported from lib/include.ai.mk comfy target.
##
## Usage: start-comfy.sh [-v]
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

if [[ ! -d "/Applications/ComfyUI.app" ]]; then
	echo "ComfyUI.app not found in /Applications — run install-comfyui.sh" >&2
	exit 1
fi

log "Starting ComfyUI Desktop..."
open -a "ComfyUI.app"
