#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install and configure Temporal dev server as a launchd-managed service.
##
## Owns everything that must happen ONCE at install time:
##   1. brew tap tne-ai/tne-tap (idempotent)
##   2. brew install temporal (tne-tap formula with --db-filename fix)
##   3. Creates $TNE_DB_DIR/temporal/ directory
##   4. Writes ~/Library/LaunchAgents/io.temporal.server.plist
##   5. Loads plist via launchctl
##   6. Post-install verify: nc -z localhost 7233
##
## After running, `make temporal` is a thin start-only wrapper.
##
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

TEMPORAL_PORT="${TEMPORAL_PORT:-7233}"
TEMPORAL_UI_PORT="${TEMPORAL_UI_PORT:-8233}"
TNE_DB_DIR="${TNE_DB_DIR:-${WS_DIR:-$HOME/ws}/db}"
LOG_DIR="${TNE_LOG_DIR:-${WS_DIR:-$HOME/ws}/logs}"
TEMPORAL_DB="${TEMPORAL_DB:-${TNE_DB_DIR}/temporal/temporal.db}"

OPTIND=1
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install and configure Temporal dev server (brew install, LaunchAgent)
			usage: $SCRIPTNAME [ flags ]
			flags:
			       -h help
			       -d $($DEBUGGING && echo "no ")debugging
			       -v $($VERBOSE && echo "not ")verbose
			       -f $($FORCE && echo "do not ")force reinstall even if plist already exists
		EOF
		exit 0
		;;
	d)
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;&
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh

# -- 1. brew tap tne-ai/tne-tap ------------------------------------------------
log_verbose "install-temporal: tapping tne-ai/tne-tap"
if brew tap | grep -q "tne-ai/tne-tap"; then
	log_verbose "tne-ai/tne-tap already tapped"
else
	brew tap tne-ai/tne-tap
	log_verbose "tapped tne-ai/tne-tap"
fi

# -- 2. brew install temporal --------------------------------------------------
log_verbose "install-temporal: installing temporal via brew"
if command -v temporal >/dev/null 2>&1 && ! $FORCE; then
	log_verbose "temporal already installed at $(command -v temporal) -- skipping brew install"
else
	log_verbose "running: brew install temporal"
	brew install temporal
	log_verbose "temporal installed"
fi

# -- 3. Create Temporal DB directory -------------------------------------------
log_verbose "install-temporal: creating DB directory $(dirname "$TEMPORAL_DB")"
mkdir -p "$(dirname "$TEMPORAL_DB")"
log_verbose "Temporal DB directory ready: $(dirname "$TEMPORAL_DB")"

# -- 4. Write LaunchAgent plist ------------------------------------------------
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST="$PLIST_DIR/io.temporal.server.plist"
TEMPORAL_BIN="${TEMPORAL_BIN:-$(command -v temporal 2>/dev/null || echo "/opt/homebrew/bin/temporal")}"
mkdir -p "$PLIST_DIR" "$LOG_DIR"

if [[ ! -f "$PLIST" ]] || $FORCE; then
	cat >"$PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>KeepAlive</key><true/>
  <key>Label</key><string>io.temporal.server</string>
  <key>RunAtLoad</key><true/>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>/opt/homebrew/bin:$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin</string>
    <key>HOME</key><string>$HOME</string>
  </dict>
  <key>ProgramArguments</key>
  <array>
    <string>$TEMPORAL_BIN</string>
    <string>server</string>
    <string>start-dev</string>
    <string>--db-filename</string><string>$TEMPORAL_DB</string>
    <string>--port</string><string>${TEMPORAL_PORT}</string>
    <string>--ui-port</string><string>${TEMPORAL_UI_PORT}</string>
    <string>--headless</string>
  </array>
  <key>StandardErrorPath</key><string>$LOG_DIR/temporal.log</string>
  <key>StandardOutPath</key><string>$LOG_DIR/temporal.log</string>
</dict>
</plist>
PLIST_EOF
	log_verbose "Wrote LaunchAgent plist: $PLIST"
else
	log_verbose "LaunchAgent plist already exists (use -f to force rewrite)"
fi

# -- 5. Load via launchctl -----------------------------------------------------
if launchctl list io.temporal.server >/dev/null 2>&1; then
	log_verbose "io.temporal.server already loaded"
	if $FORCE; then
		launchctl unload -F "$PLIST" 2>/dev/null || true
		launchctl load -F "$PLIST"
		log_verbose "Reloaded io.temporal.server (force)"
	fi
else
	launchctl load -F "$PLIST"
	log_verbose "Loaded io.temporal.server -- temporal starts now and on every login"
fi

# -- 6. Post-install verification ----------------------------------------------
log_verbose "install-temporal.sh: running post-install checks"
_ok=true
sleep 3

if nc -z localhost "${TEMPORAL_PORT}" 2>/dev/null; then
	log_verbose "temporal :${TEMPORAL_PORT} -- reachable"
else
	log_warning "temporal :${TEMPORAL_PORT} -- not reachable (may still be starting)"
	_ok=false
fi

if $_ok; then
	log_verbose "install-temporal.sh: all checks passed"
else
	log_warning "install-temporal.sh: temporal not yet ready -- check logs at $LOG_DIR/temporal.log"
fi

log_verbose "install-temporal.sh complete -- DB: $TEMPORAL_DB, service: io.temporal.server"
