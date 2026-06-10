#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start Temporal workflow server with persistent SQLite DB via brew services.
## WHY custom plist: vanilla brew plist has no flags → in-memory mode.
## The plist is regenerated each run so db-filename + ui-port are always current.
## Ported from lib/include.ai.mk temporal target.
##
## Usage: start-temporal.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
WS_DIR="${WS_DIR:-$HOME/ws}"
TNE_DB_DIR="${TNE_DB_DIR:-$WS_DIR/db}"
TNE_LOG_DIR="${TNE_LOG_DIR:-$WS_DIR/logs}"
TEMPORAL_PORT="${TEMPORAL_PORT:-7233}"
TEMPORAL_UI_PORT="${TEMPORAL_UI_PORT:-8233}"
TEMPORAL_DB="${TEMPORAL_DB:-$TNE_DB_DIR/temporal/temporal.db}"
TEMPORAL_PLIST="${TEMPORAL_PLIST:-$HOME/Library/LaunchAgents/homebrew.mxcl.temporal.plist}"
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

mkdir -p "$(dirname "$TEMPORAL_DB")" "$TNE_LOG_DIR" "$(dirname "$TEMPORAL_PLIST")"

# Regenerate plist with current paths on every run
cat >"$TEMPORAL_PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>KeepAlive</key><true/>
  <key>Label</key><string>homebrew.mxcl.temporal</string>
  <key>RunAtLoad</key><true/>
  <key>ProgramArguments</key>
  <array>
    <string>/opt/homebrew/opt/temporal/bin/temporal</string>
    <string>server</string><string>start-dev</string>
    <string>--db-filename</string><string>$TEMPORAL_DB</string>
    <string>--ui-port</string><string>$TEMPORAL_UI_PORT</string>
  </array>
  <key>StandardErrorPath</key><string>$TNE_LOG_DIR/temporal.log</string>
  <key>StandardOutPath</key><string>$TNE_LOG_DIR/temporal.log</string>
  <key>WorkingDirectory</key><string>$(dirname "$TEMPORAL_DB")</string>
</dict>
</plist>
PLIST_EOF

# Skip restart if already running with the correct DB
_tpid=$(pgrep -f 'temporal server start-dev' | head -1)
if [[ -n "$_tpid" ]] && lsof -p "$_tpid" 2>/dev/null | grep -q "$TEMPORAL_DB"; then
	log "temporal already running on :$TEMPORAL_PORT (persistent DB)"
else
	brew services stop temporal >/dev/null 2>&1 || true
	brew services start temporal --file="$TEMPORAL_PLIST" >/dev/null 2>&1 || {
		echo "⚠ brew services failed — starting directly"
		nohup temporal server start-dev \
			--db-filename "$TEMPORAL_DB" \
			--ui-port "$TEMPORAL_UI_PORT" \
			>>"$TNE_LOG_DIR/temporal.log" 2>&1 &
	}
	timeout=30
	until nc -z localhost "$TEMPORAL_PORT" 2>/dev/null; do
		sleep 1
		timeout=$((timeout - 1))
		[[ $timeout -gt 0 ]] || {
			echo "temporal did not start within 30s" >&2
			exit 1
		}
	done
	log "temporal ready on :$TEMPORAL_PORT"
fi

# Start tne-engine-worker if formula installed (r-cto-dev129)
if brew list tne-engine-worker &>/dev/null 2>&1; then
	pgrep -f "engine.temporal_worker" >/dev/null 2>&1 ||
		brew services start tne-engine-worker 2>/dev/null || true
else
	log "(tne-engine-worker formula not installed — run: make ai-install)"
fi
