#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}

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

# Verify cfgctl actually wrote to the conf file; fall back to direct JSON edit if not.
# cfgctl exits 0 but silently no-ops when the daemon hasn't initialised the key yet.
# cfgctl stores pathExclusions as {"add": [...], "remove": [...]} not a flat array.
_get_active_paths() {
	python3 -c "
import json, sys
with open('$AVG_CONF') as f: d = json.load(f)
key = d.get('$AVG_SECTION', {}).get('$AVG_KEY', {})
adds = key.get('add', []) if isinstance(key, dict) else list(key)
removes = key.get('remove', []) if isinstance(key, dict) else []
active = [p for p in adds if p not in removes]
print('\n'.join(active) if active else '(none)')
" 2>/dev/null || echo "(none)"
}

_verify_or_fallback_add() {
	local path="$1"
	if python3 -c "
import json, sys
with open('$AVG_CONF') as f: d = json.load(f)
key = d.get('$AVG_SECTION', {}).get('$AVG_KEY', {})
adds = key.get('add', []) if isinstance(key, dict) else list(key)
sys.exit(0 if '$path' in [str(p) for p in adds] else 1)
" 2>/dev/null; then
		return 0
	fi
	# cfgctl did not persist — write directly to the add array
	echo "[fallback] cfgctl did not persist; writing directly to conf JSON" >&2
	sudo python3 -c "
import json
with open('$AVG_CONF') as f: d = json.load(f)
key = d.setdefault('$AVG_SECTION', {}).setdefault('$AVG_KEY', {})
if not isinstance(key, dict):
    key = {'add': list(key), 'remove': []}
    d['$AVG_SECTION']['$AVG_KEY'] = key
adds = key.setdefault('add', [])
if '$path' not in [str(p) for p in adds]:
    adds.append('$path')
with open('$AVG_CONF', 'w') as f:
    json.dump(d, f, indent=4)
    f.write('\n')
"
}

_verify_or_fallback_remove() {
	local path="$1"
	if ! python3 -c "
import json, sys
with open('$AVG_CONF') as f: d = json.load(f)
key = d.get('$AVG_SECTION', {}).get('$AVG_KEY', {})
adds = key.get('add', []) if isinstance(key, dict) else list(key)
removes = key.get('remove', []) if isinstance(key, dict) else []
sys.exit(0 if '$path' in [str(p) for p in adds] and '$path' not in [str(p) for p in removes] else 1)
" 2>/dev/null; then
		return 0 # already absent — nothing to do
	fi
	echo "[fallback] cfgctl did not persist; removing directly from conf JSON" >&2
	sudo python3 -c "
import json
with open('$AVG_CONF') as f: d = json.load(f)
key = d.get('$AVG_SECTION', {}).get('$AVG_KEY', {})
if isinstance(key, dict):
    key['add'] = [p for p in key.get('add', []) if str(p) != '$path']
    key['remove'] = [p for p in key.get('remove', []) if str(p) != '$path']
with open('$AVG_CONF', 'w') as f:
    json.dump(d, f, indent=4)
    f.write('\n')
"
}

case "${1:-}" in
add)
	sudo "$AVG_CFGCTL" -f "$AVG_CONF" -t "$AVG_SECTION" -v "$AVG_KEY" -a "$AVG_PATH" 2>/dev/null || true
	_verify_or_fallback_add "$AVG_PATH"
	echo "Added: $AVG_PATH"
	;;
remove)
	sudo "$AVG_CFGCTL" -f "$AVG_CONF" -t "$AVG_SECTION" -v "$AVG_KEY" -r "$AVG_PATH" 2>/dev/null || true
	_verify_or_fallback_remove "$AVG_PATH"
	echo "Removed: $AVG_PATH"
	;;
status)
	_get_active_paths
	;;
*)
	echo "Usage: $(basename "$0") add|remove|status [PATH]" >&2
	exit 1
	;;
esac
