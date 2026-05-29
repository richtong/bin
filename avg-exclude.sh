#!/usr/bin/env bash
set -euo pipefail

##
## avg-exclude.sh — AVG Antivirus path exclusion management
## Wraps com.avg.cfgctl for use from CIO skills and other non-Make contexts.
## Source of truth for targets: lib/include.avg.mk
##
## Usage:
##   avg-exclude.sh add    [PATH]   # add PATH (default: $WS_DIR or ~/ws/git/src) to exclusions
##   avg-exclude.sh remove [PATH]   # remove PATH from exclusions
##   avg-exclude.sh status          # show current exclusions
##

AVG_CFGCTL="/Applications/AVGAntivirus.app/Contents/Backend/utils/com.avg.cfgctl"
AVG_CONF="/Library/Application Support/AVGAntivirus/config/com.avg.fileshield.conf"
AVG_SECTION="fileshield"
AVG_KEY="pathExclusions"
AVG_PATH="${2:-${WS_DIR:-$HOME/ws/git/src}}"

if [[ ! -x "$AVG_CFGCTL" ]]; then
	echo "AVG not found: $AVG_CFGCTL" >&2
	exit 1
fi

case "${1:-}" in
add)
	sudo "$AVG_CFGCTL" -f "$AVG_CONF" -t "$AVG_SECTION" -v "$AVG_KEY" -a "$AVG_PATH"
	echo "Added: $AVG_PATH"
	;;
remove)
	sudo "$AVG_CFGCTL" -f "$AVG_CONF" -t "$AVG_SECTION" -v "$AVG_KEY" -r "$AVG_PATH"
	echo "Removed: $AVG_PATH"
	;;
status)
	"$AVG_CFGCTL" -f "$AVG_CONF" -t "$AVG_SECTION" -v "$AVG_KEY" -d 2>/dev/null || echo "(none)"
	;;
*)
	echo "Usage: $(basename "$0") add|remove|status [PATH]" >&2
	exit 1
	;;
esac
