#!/usr/bin/env bash
## Grant macOS TCC privacy permissions to the current uv binary.
##
## Problem: TCC entries are keyed by the exact versioned Cellar path
## (e.g. /opt/homebrew/Cellar/uv/0.11.23/bin/uv). Every `brew upgrade uv`
## creates a new path with zero grants, triggering "uv would like to access
## data from other apps" prompts at login from LaunchAgents that call uv
## (tne-engine-worker, litellm, mlflow).
##
## Fix: grant TCC to BOTH the stable Homebrew symlink (/opt/homebrew/bin/uv)
## AND the current resolved Cellar path. The symlink path is stable across
## upgrades; the real path covers the currently running OS (which resolves
## symlinks when checking TCC). A WatchPath launchd agent (ai.tne.uv-tcc-grant)
## re-runs this after every `brew upgrade uv` to keep the real path current.
##
## This script is idempotent. Safe to re-run; uses INSERT OR REPLACE.
##
## Usage:
##   uv-tcc-grant.sh           # grant for current uv (auto-detected)
##   uv-tcc-grant.sh /path/uv  # grant for explicit path
##
##@author Rich Tong
##@returns 0 on success
set -ueo pipefail

UV_BIN="${1:-$(command -v uv 2>/dev/null)}"
if [[ -z "$UV_BIN" ]]; then
	echo "uv-tcc-grant: uv not found — install with: brew install uv" >&2
	exit 1
fi

# Resolve the real Cellar path (changes on every brew upgrade uv)
UV_REAL="$(python3 -c "import os,sys; print(os.path.realpath(sys.argv[1]))" "$UV_BIN" 2>/dev/null ||
	readlink -f "$UV_BIN" 2>/dev/null || echo "$UV_BIN")"

TCC_DB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
if [[ ! -f "$TCC_DB" ]]; then
	echo "uv-tcc-grant: TCC.db not found at $TCC_DB" >&2
	exit 1
fi

# Services that uv needs. auth_value=2 (allow), auth_reason=2 (user set),
# client_type=1 (absolute path), auth_version=1.
# kTCCServiceSystemPolicyAppData = "access data from other apps" — the prompt trigger.
SERVICES=(
	kTCCServiceSystemPolicyAppData
	kTCCServiceSystemPolicyDocumentsFolder
	kTCCServiceSystemPolicyDesktopFolder
	kTCCServiceSystemPolicyDownloadsFolder
	kTCCServiceMediaLibrary
)

_grant() {
	local path="$1"
	local NOW
	NOW=$(date +%s)
	echo "uv-tcc-grant: granting TCC for $path"
	for SERVICE in "${SERVICES[@]}"; do
		sqlite3 "$TCC_DB" \
			"INSERT OR REPLACE INTO access
			  (service, client, client_type, auth_value, auth_reason, auth_version,
			   csreq, policy_id, indirect_object_identifier_type,
			   indirect_object_identifier, flags, last_modified)
			 VALUES
			  ('$SERVICE', '$path', 1, 2, 2, 1,
			   NULL, NULL, 0, 'UNUSED', 0, $NOW);" 2>/dev/null &&
			echo "  ✓ $SERVICE" ||
			echo "  ✗ $SERVICE (grant Terminal Full Disk Access in System Settings → Privacy & Security)" >&2
	done
}

# Grant the stable Homebrew keg symlink — survives brew upgrade uv unchanged.
# macOS may or may not resolve symlinks for TCC; granting both paths is belt-and-suspenders.
_grant "$UV_BIN"

# Grant the resolved Cellar path — covers macOS versions that resolve symlinks in TCC.
# This path changes on every brew upgrade uv; the WatchPath launchd agent re-runs
# this script automatically so the new Cellar path is always granted.
if [[ "$UV_REAL" != "$UV_BIN" ]]; then
	_grant "$UV_REAL"
fi

echo "uv-tcc-grant: done (symlink=$UV_BIN, real=$(basename "$(dirname "$UV_REAL")")/uv)"
