#!/usr/bin/env bash
## Grant macOS TCC privacy permissions to the current uv binary.
##
## Problem: TCC entries are keyed by the exact versioned Cellar path
## (e.g. /opt/homebrew/Cellar/uv/0.11.23/bin/uv). Every `brew upgrade uv`
## creates a new path with zero grants, triggering "uv would like to access
## data from other apps" prompts at login from LaunchAgents that call uv
## (tne-engine-worker, litellm, mlflow).
##
## This script upserts all needed TCC services for the current uv real path
## into the user TCC database. Safe to re-run; uses INSERT OR REPLACE.
##
## Usage:
##   uv-tcc-grant.sh           # grant for current uv
##   uv-tcc-grant.sh /path/uv  # grant for explicit path
##
##@author Rich Tong
##@returns 0 on success
set -ueo pipefail

UV_BIN="${1:-$(command -v uv 2>/dev/null)}"
if [[ -z "$UV_BIN" ]]; then
	echo "uv-tcc-grant: uv not found — install via: curl -LsSf https://astral.sh/uv/install.sh | sh" >&2
	exit 1
fi

# Grant TCC to the stable path (symlink or ~/.local/bin/uv), NOT the resolved
# Cellar path. macOS TCC keys grants to the exact path presented. The standalone
# installer places uv at ~/.local/bin/uv (never changes). If installed via
# Homebrew, use the stable keg symlink /opt/homebrew/bin/uv — NOT the versioned
# Cellar path which changes on every `brew upgrade uv` and resets all grants.
UV_REAL="$UV_BIN"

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

NOW=$(date +%s)
echo "uv-tcc-grant: granting TCC for $UV_REAL"

for SERVICE in "${SERVICES[@]}"; do
	sqlite3 "$TCC_DB" \
		"INSERT OR REPLACE INTO access
		  (service, client, client_type, auth_value, auth_reason, auth_version,
		   csreq, policy_id, indirect_object_identifier_type,
		   indirect_object_identifier, flags, last_modified)
		 VALUES
		  ('$SERVICE', '$UV_REAL', 1, 2, 2, 1,
		   NULL, NULL, 0, 'UNUSED', 0, $NOW);" 2>/dev/null &&
		echo "  ✓ $SERVICE" ||
		echo "  ✗ $SERVICE (may need Full Disk Access for Terminal in System Settings)" >&2
done

echo "uv-tcc-grant: done for $(basename "$(dirname "$UV_REAL")")"
