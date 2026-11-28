#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install and configure MLflow tracking server (installed only; compass.sh starts it).
##
## mlflow vs litellm startup model:
##   mlflow   — no secrets; started by compass.sh on demand (never a LaunchAgent). Port :5001.
##   litellm  — requires API keys (CLAUDE_CODE_OAUTH_TOKEN, MOONSHOT_API_KEY,
##              etc.) that are only available after direnv loads .envrc. A
##              LaunchAgent has no direnv environment, so litellm CANNOT use
##              brew services. It must be started by start-ai.sh after the
##              shell environment is set up.
##
## Owns everything that must happen ONCE at install time:
##   1. Installs mlflow via the tne-ai/tne-tap Homebrew formula (r-cto-dev104
##      Law VII: brew owns anything with a formula; r-cto-ops92 Pattern B).
##      mlflow is imported into litellm at runtime from litellm's own brew venv
##      (the tap litellm formula installs mlflow), so no pipx inject is needed.
##   2. Creates $TNE_DB_DIR parent directory
##   3. Does NOT start the service (compass.sh is the only starter)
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

# -- 1. Install mlflow via the tne-ai/tne-tap Homebrew formula -----------------
# r-cto-dev104 Law VII: brew owns anything with a formula — never uv tool /
# pipx (they shadow the brew binary under mise). r-cto-ops92 Pattern B: mlflow
# is a secret-free brew service.
log_verbose "install-mlflow: installing mlflow via tne-ai/tne-tap"
if ! command -v brew >/dev/null 2>&1; then
	log_warning "brew not found -- skipping mlflow install (install Homebrew first)"
	exit 1
fi
brew tap tne-ai/tne-tap git@github.com:tne-ai/homebrew-tne-tap 2>/dev/null || true
brew trust tne-ai/tne-tap 2>/dev/null || true
if brew list --formula 2>/dev/null | grep -qx mlflow && ! $FORCE; then
	log_verbose "mlflow already installed via brew -- skipping"
else
	if $FORCE; then
		brew reinstall tne-ai/tne-tap/mlflow || log_warning "mlflow brew reinstall failed"
	else
		brew install tne-ai/tne-tap/mlflow || log_warning "mlflow brew install failed"
	fi
	log_verbose "mlflow installed via brew"
fi

# NOTE: no pipx inject. litellm imports mlflow from ITS OWN brew venv — the tap
# litellm formula installs mlflow into libexec/venv for the success_callback.

# -- 2. Create DB and artifact directories -------------------------------------
log_verbose "install-mlflow: creating DB directory $TNE_DB_DIR"
mkdir -p "$TNE_DB_DIR"
mkdir -p "$TNE_DB_DIR/mlflow-artifacts"
mkdir -p "$LOG_DIR"
log_verbose "DB directory ready: $TNE_DB_DIR"

# -- 3. Do NOT start the service ------------------------------------------------
# Services start only via compass.sh (TNE_SERVICES=1); never via launchd/brew services.
log_verbose "mlflow installed; start it with compass.sh"

log_verbose "install-mlflow.sh complete -- DB: $TNE_DB_DIR/mlflow.db, started only by compass.sh"
