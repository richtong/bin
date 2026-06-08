#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install and configure MLflow tracking server as a launchd-managed service.
##
## Owns everything that must happen ONCE at install time:
##   1. Installs mlflow via uv tool install (idempotent)
##   2. Injects mlflow into the litellm pipx venv (for success_callback)
##   3. Creates $TNE_DB_DIR parent directory
##   4. Writes ~/Library/LaunchAgents/ai.tne.mlflow.plist
##   5. Loads plist via launchctl
##   6. Post-install verify: curl http://localhost:5001/health
##
## After running, `make mlflow` is a thin start-only wrapper.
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

MLFLOW_PORT="${MLFLOW_PORT:-5001}"
TNE_DB_DIR="${TNE_DB_DIR:-${WS_DIR:-$HOME/ws}/db}"
LOG_DIR="${TNE_LOG_DIR:-${WS_DIR:-$HOME/ws}/logs}"

OPTIND=1
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install and configure MLflow tracking server (uv install, LaunchAgent)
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

# -- 1. Install mlflow via uv tool ---------------------------------------------
log_verbose "install-mlflow: installing mlflow via uv tool"
if ! command -v uv >/dev/null 2>&1; then
	log_warning "uv not found -- skipping mlflow install (install uv first)"
	exit 1
fi

if command -v mlflow >/dev/null 2>&1 && ! $FORCE; then
	log_verbose "mlflow already installed at $(command -v mlflow) -- skipping uv tool install"
else
	log_verbose "running: uv tool install mlflow"
	uv tool install mlflow
	log_verbose "mlflow installed"
fi

# -- 2. Inject mlflow into litellm pipx venv -----------------------------------
log_verbose "install-mlflow: injecting mlflow into litellm venv (for success_callback)"
if ! command -v pipx >/dev/null 2>&1; then
	log_warning "pipx not found -- skipping mlflow injection into litellm venv"
elif ! pipx list 2>/dev/null | grep -q "^package litellm"; then
	log_warning "litellm not in pipx -- skipping mlflow inject (run install-litellm.sh first)"
elif pipx runpip litellm show mlflow >/dev/null 2>&1; then
	log_verbose "mlflow already injected in litellm venv"
else
	log_verbose "injecting mlflow into litellm venv"
	pipx inject litellm mlflow
	log_verbose "mlflow injected into litellm venv"
fi

# -- 3. Create DB and artifact directories -------------------------------------
log_verbose "install-mlflow: creating DB directory $TNE_DB_DIR"
mkdir -p "$TNE_DB_DIR"
mkdir -p "$TNE_DB_DIR/mlflow-artifacts"
log_verbose "DB directory ready: $TNE_DB_DIR"

# -- 4. Write LaunchAgent plist ------------------------------------------------
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST="$PLIST_DIR/ai.tne.mlflow.plist"
MLFLOW_BIN="${MLFLOW_BIN:-$(command -v mlflow 2>/dev/null || echo "$HOME/.local/bin/mlflow")}"
mkdir -p "$PLIST_DIR" "$LOG_DIR"

if [[ ! -f "$PLIST" ]] || $FORCE; then
	cat >"$PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>KeepAlive</key><true/>
  <key>Label</key><string>ai.tne.mlflow</string>
  <key>RunAtLoad</key><true/>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>/opt/homebrew/bin:$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin</string>
    <key>HOME</key><string>$HOME</string>
  </dict>
  <key>ProgramArguments</key>
  <array>
    <string>$MLFLOW_BIN</string>
    <string>server</string>
    <string>--host</string><string>127.0.0.1</string>
    <string>--port</string><string>${MLFLOW_PORT}</string>
    <string>--backend-store-uri</string><string>sqlite:///$HOME/ws/db/mlflow.db</string>
    <string>--default-artifact-root</string><string>$HOME/ws/db/mlflow-artifacts</string>
  </array>
  <key>StandardErrorPath</key><string>$LOG_DIR/mlflow.log</string>
  <key>StandardOutPath</key><string>$LOG_DIR/mlflow.log</string>
</dict>
</plist>
PLIST_EOF
	log_verbose "Wrote LaunchAgent plist: $PLIST"
else
	log_verbose "LaunchAgent plist already exists (use -f to force rewrite)"
fi

# -- 5. Load via launchctl -----------------------------------------------------
if launchctl list ai.tne.mlflow >/dev/null 2>&1; then
	log_verbose "ai.tne.mlflow already loaded"
	if $FORCE; then
		launchctl unload -F "$PLIST" 2>/dev/null || true
		launchctl load -F "$PLIST"
		log_verbose "Reloaded ai.tne.mlflow (force)"
	fi
else
	launchctl load -F "$PLIST"
	log_verbose "Loaded ai.tne.mlflow -- mlflow starts now and on every login"
fi

# -- 6. Post-install verification ----------------------------------------------
log_verbose "install-mlflow.sh: running post-install checks"
_ok=true
sleep 2

if curl -sf "http://localhost:${MLFLOW_PORT}/health" >/dev/null 2>&1; then
	log_verbose "mlflow :${MLFLOW_PORT} -- healthy"
else
	log_warning "mlflow :${MLFLOW_PORT} -- not responding at http://localhost:${MLFLOW_PORT}/health (may still be starting)"
	_ok=false
fi

if $_ok; then
	log_verbose "install-mlflow.sh: all checks passed"
else
	log_warning "install-mlflow.sh: mlflow not yet ready -- check logs at $LOG_DIR/mlflow.log"
fi

log_verbose "install-mlflow.sh complete -- DB: $TNE_DB_DIR/mlflow.db, service: ai.tne.mlflow"
