#!/usr/bin/env bash
set -euo pipefail

##
## sys-optimize.sh — disable CPU-hungry background services for AI/dev sessions
## Wraps include.sys.mk targets for use from install scripts and CIO skills.
##
## Usage:
##   sys-optimize.sh optimize   # disable AVG scanning + Spotlight (default)
##   sys-optimize.sh restore    # re-enable both
##   sys-optimize.sh status     # show current state
##   sys-optimize.sh sudoers    # install NOPASSWD rules (run once)
##

SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
SYS_MK="${SCRIPT_DIR}/../lib/include.sys.mk"
AVG_PATH="${AVG_PATH:-${WS_DIR:-$HOME/ws/git/src}}"

if [[ ! -f "$SYS_MK" ]]; then
	echo "include.sys.mk not found: $SYS_MK" >&2
	exit 1
fi

_make() {
	make -f "$SYS_MK" AVG_PATH="$AVG_PATH" "$@"
}

case "${1:-optimize}" in
optimize)
	_make sys-optimize
	;;
restore)
	_make sys-restore
	;;
status)
	_make sys-status
	;;
sudoers)
	_make sys-sudoers
	;;
*)
	echo "Usage: $(basename "$0") optimize|restore|status|sudoers" >&2
	exit 1
	;;
esac
