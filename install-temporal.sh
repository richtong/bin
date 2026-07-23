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
##   7. Pre-fetch the pytest time-skipping test-server binary (temporal-test-server)
##      into $WS_CACHE/temporal/ via the SDK's own downloader, so `make test` in
##      plugins/tne/engine never has to hit temporal.download on a cold cache.
##      Non-fatal: if temporal.download is unreachable, warns and skips -- the
##      affected tests already skip gracefully when this binary is absent.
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

# -- 7. Pre-fetch pytest time-skipping test-server binary ----------------------
# temporalio.testing.WorkflowEnvironment.start_time_skipping() lazily downloads
# a separate Go test-server binary from https://temporal.download/ on first use,
# with no timeout -- when that endpoint is down, affected pytest fixtures either
# hang or (if guarded) skip. Pre-fetch once at install time via the SDK's own
# downloader (it owns platform/arch + version resolution -- do not hand-roll a
# mirror URL) and cache it under $WS_CACHE so tests never touch the network.
WS_CACHE="${WS_CACHE:-${WS_DIR:-$HOME/ws}/cache}"
TEST_SERVER_CACHE_DIR="$WS_CACHE/temporal"
TEST_SERVER_STABLE_PATH="$TEST_SERVER_CACHE_DIR/temporal-test-server"
ENGINE_DIR="${TNE_REPO:-${WS_DIR:-$HOME/ws}/git/src/sys/tne-plugins}/plugins/tne/engine"

log_verbose "install-temporal: pre-fetching pytest time-skipping test-server binary"
if [[ -f "$TEST_SERVER_STABLE_PATH" ]] && ! $FORCE; then
	log_verbose "test-server binary already cached at $TEST_SERVER_STABLE_PATH -- skipping fetch"
elif [[ ! -d "$ENGINE_DIR" ]]; then
	log_warning "engine dir not found at $ENGINE_DIR -- skipping test-server pre-fetch"
else
	mkdir -p "$TEST_SERVER_CACHE_DIR"
	if timeout 30 uv run --project "$ENGINE_DIR" python3 -c "
import asyncio
from temporalio.testing import WorkflowEnvironment

async def main():
    env = await WorkflowEnvironment.start_time_skipping(download_dest_dir='$TEST_SERVER_CACHE_DIR')
    await env.shutdown()

asyncio.run(main())
" 2>&1 | while read -r line; do log_verbose "$line"; done; then
		_FOUND=$(find "$TEST_SERVER_CACHE_DIR" -maxdepth 1 -type f -perm -u+x -iname "*test-server*" 2>/dev/null | head -1)
		if [[ -n "$_FOUND" ]]; then
			cp -f "$_FOUND" "$TEST_SERVER_STABLE_PATH"
			chmod +x "$TEST_SERVER_STABLE_PATH"
			log_verbose "test-server binary cached at $TEST_SERVER_STABLE_PATH"
		else
			log_warning "test-server download reported success but no executable found under $TEST_SERVER_CACHE_DIR -- skipping"
		fi
	else
		log_warning "test-server pre-fetch failed or timed out (temporal.download may be unreachable) -- affected pytest fixtures will skip gracefully"
	fi
fi

log_verbose "install-temporal.sh complete -- DB: $TEMPORAL_DB, service: io.temporal.server"
