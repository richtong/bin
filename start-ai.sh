#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Start the full AI stack: postgres, redis, mlflow, litellm, temporal,
## cliproxyapi, kimi proxy. Ported from lib/include.ai.mk `make ai`.
##
## Usage: start-ai.sh [--stop] [--status] [-v] [-q]
##   (no flags)  Start all services
##   --stop      Stop all sidecars (keep brew services running)
##   --status    Print port status and exit (no changes)
##
## Called by: check-ai.sh --start, make ai (delegates here)
##
## Service start patterns (r-cto-ops92-brew-service):
##   A. Secret-free services (postgres, redis, temporal) → brew services start.
##      launchd-managed, auto-restart, no env-injection needed.
##   B. Secret-requiring services (litellm) → foreground via litellm-start.sh.
##      .envrc resolves op:// into shell env once; we exec the service from a
##      shell that already has the secrets. NO launchd plist with resolved
##      secrets on disk. The brew formula ships WITHOUT a service block; users
##      who don't care about plaintext at rest can still author their own plist.
##
## Why not launchd for litellm:
##   - op inject at install-time → plist leaves resolved secrets in
##     ~/Library/LaunchAgents/*.plist (plaintext at rest, perms 600 only).
##   - op inject at service start violates r-coo92 Principle VIII AND fails
##     from launchd ctx (no user Touch ID, no op daemon in service env).
##   Foreground exec keeps secrets in process env only — never on disk.
##
## @author Rich Tong
## @returns 0 if all required services are up
#
set -uo pipefail && SCRIPTNAME="${BASH_SOURCE[0]}"
SCRIPTNAME="$(basename "$SCRIPTNAME")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
# Exported so child scripts (litellm-install.sh, etc.) inherit the same
# verbosity/debug state — the lib-debug.sh convention is env-var based.
export DEBUGGING="${DEBUGGING:-false}"
export VERBOSE="${VERBOSE:-false}"
QUIET="${QUIET:-false}"
export FLAGS="${FLAGS:-""}"

# ── Config (mirrors include.ai.mk defaults) ───────────────────────────────────
POSTGRES_PORT="${POSTGRES_PORT:-5432}"
REDIS_PORT="${REDIS_PORT:-6379}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
TEMPORAL_PORT="${TEMPORAL_PORT:-7233}"
TEMPORAL_UI_PORT="${TEMPORAL_UI_PORT:-8233}"
CLIPROXYAPI_PORT="${CLIPROXYAPI_PORT:-8317}"
KIMI_CLAUDE_PROXY_PORT="${KIMI_CLAUDE_PROXY_PORT:-3457}"
LLS_PORT="${LLS_PORT:-8081}"
ROUTELLM_PORT="${ROUTELLM_PORT:-6060}"
SVC_GRAPH_PORT="${SVC_GRAPH_PORT:-8002}"

WS_DIR="${WS_DIR:-$HOME/ws}"
TNE_LOG_DIR="${TNE_LOG_DIR:-$WS_DIR/logs}"
TNE_DB_DIR="${TNE_DB_DIR:-$WS_DIR/db}"
MLFLOW_DIR="${TNE_DB_DIR}/mlflow"
LITELLM_CFG="${LITELLM_CFG:-$HOME/.config/litellm/config.yaml}"
LITELLM_DB="${LITELLM_DB:-litellm}"
LITELLM_START="${LITELLM_START:-$SCRIPT_DIR/litellm-start.sh}"
LITELLM_INSTALL="${LITELLM_INSTALL:-$SCRIPT_DIR/litellm-install.sh}"
MODEL_SYNC="${MODEL_SYNC:-$SCRIPT_DIR/model-sync.sh}"

MODE="start"
OPTIND=1
while [[ $# -gt 0 ]]; do
	case "$1" in
	--stop) MODE="stop" ;;
	--status) MODE="status" ;;
	-h | --help)
		grep "^##" "$0" | sed 's/^## \{0,1\}//'
		exit 0
		;;
	-d) DEBUGGING="$($DEBUGGING && echo false || echo true)" ;;
	-v) VERBOSE=true ;;
	-q) QUIET=true ;;
	*)
		echo "Unknown flag: $1" >&2
		exit 1
		;;
	esac
	shift
done

# shellcheck source=./include.sh
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

port_ready() { nc -z localhost "$1" 2>/dev/null; }
log() { $QUIET || echo "  $*"; }
log_ok() { $QUIET || echo "  ✓ $*"; }
log_skip() { $QUIET || echo "  – $* (already running)"; }

wait_port() {
	local port="$1" label="${2:-service}" timeout="${3:-30}"
	local i=0
	until port_ready "$port" || [[ $i -ge $timeout ]]; do
		sleep 1
		((i++)) || true
	done
	if port_ready "$port"; then
		log_ok "$label :$port ready"
	else
		echo "  ✗ $label :$port did not start within ${timeout}s" >&2
		return 1
	fi
}

# ── Stop ──────────────────────────────────────────────────────────────────────
do_stop() {
	log "Stopping sidecars..."
	# Kill by port: mlflow, litellm, cliproxyapi, kimi proxy, lls
	for port in "$MLFLOW_PORT" "$LITELLM_PORT" "$CLIPROXYAPI_PORT" "$KIMI_CLAUDE_PROXY_PORT" "$LLS_PORT" "$SVC_GRAPH_PORT" "$ROUTELLM_PORT"; do
		lsof -ti :"$port" -sTCP:LISTEN 2>/dev/null | xargs kill 2>/dev/null || true
	done
	pkill -f "litellm-start.sh" 2>/dev/null || true
	pkill -f "claude-code-proxy serve" 2>/dev/null || true
	log_ok "Sidecars stopped (postgres/redis/temporal-dev remain managed by brew services)"
}

# ── Status ────────────────────────────────────────────────────────────────────
do_status() {
	local services=(
		"postgres:$POSTGRES_PORT"
		"redis:$REDIS_PORT"
		"mlflow:$MLFLOW_PORT"
		"litellm:$LITELLM_PORT"
		"temporal:$TEMPORAL_PORT"
		"cliproxyapi:$CLIPROXYAPI_PORT"
		"kimi-proxy:$KIMI_CLAUDE_PROXY_PORT"
		"llama-server:$LLS_PORT"
		"svc-graph:$SVC_GRAPH_PORT"
		"routellm:$ROUTELLM_PORT"
	)
	echo "  AI stack status:"
	for svc in "${services[@]}"; do
		local name="${svc%%:*}" port="${svc##*:}"
		if port_ready "$port"; then
			echo "    ✓ $name :$port"
		else
			echo "    ✗ $name :$port"
		fi
	done
}

# ── Start ─────────────────────────────────────────────────────────────────────
start_postgres() {
	if port_ready "$POSTGRES_PORT"; then
		log_skip "postgres"
		return 0
	fi
	log "Starting postgres..."
	brew services start postgresql@17 2>/dev/null ||
		brew services start postgresql 2>/dev/null ||
		{
			echo "  ✗ postgres: brew services failed" >&2
			return 1
		}
	wait_port "$POSTGRES_PORT" postgres 30
	# Ensure litellm DB exists
	if pg_isready -q 2>/dev/null; then
		psql -lqt 2>/dev/null | grep -q "^\s*${LITELLM_DB}\s*|" ||
			createdb "$LITELLM_DB" 2>/dev/null ||
			echo "  ⚠ createdb $LITELLM_DB failed — spend tracking disabled"
	fi
}

start_redis() {
	if port_ready "$REDIS_PORT"; then
		log_skip "redis"
		return 0
	fi
	log "Starting redis..."
	brew services start redis 2>/dev/null ||
		{
			echo "  ✗ redis: brew services failed" >&2
			return 1
		}
	wait_port "$REDIS_PORT" redis 30
}

start_mlflow() {
	if port_ready "$MLFLOW_PORT"; then
		log_skip "mlflow"
		return 0
	fi
	mkdir -p "$MLFLOW_DIR/artifacts"
	local cmd
	cmd=$(command -v mlflow 2>/dev/null || echo "uvx mlflow")
	log "Starting mlflow ($cmd)..."
	# Double-fork: setsid + stdin redirect prevents SIGTERM on tool-call exit
	setsid bash -c "
		$cmd server \
			--host 127.0.0.1 --port $MLFLOW_PORT \
			--backend-store-uri sqlite:///$MLFLOW_DIR/mlflow.db \
			--default-artifact-root $MLFLOW_DIR/artifacts \
			</dev/null >>$TNE_LOG_DIR/mlflow.log 2>&1
	" &>/dev/null &
	# Don't wait — overlaps with postgres/redis startup
}

wait_mlflow() {
	wait_port "$MLFLOW_PORT" mlflow 60
}

start_litellm() {
	# NB: match the exact `litellm --config` invocation (litellm-start.sh's
	# own exec line), not a loose "litellm.*--port" pattern — the latter also
	# matches llama-server's command line (.../config/litellm/llama-presets.ini
	# --models-max 1 --port 8081), causing a false-positive skip that leaves
	# litellm never actually started.
	if curl -sf "http://localhost:$LITELLM_PORT/health/readiness" >/dev/null 2>&1 ||
		pgrep -f "litellm --config" >/dev/null 2>&1; then
		log_skip "litellm"
		return 0
	fi

	# Regenerate config before starting — the litellm config is a derived
	# artifact (r-cdao7), not persistent state. Provider endpoint/model
	# migrations (e.g. Moonshot .cn→.ai) drift the live config until it is
	# regenerated; doing it here means every start-ai.sh picks up the current
	# provider table. litellm-install.sh is idempotent (skips brew when
	# installed, prisma when stamped) and catches probe failures (r-cto-dev162),
	# so this is cheap and safe. Non-fatal: a stale config still starts.
	if [[ -x "$LITELLM_INSTALL" ]]; then
		log_verbose "start-ai: regenerating litellm config via litellm-install.sh"
		# litellm-install.sh logs via the shared log_* framework; let its output
		# flow through rather than capturing a bespoke file. Non-fatal on failure.
		"$LITELLM_INSTALL" ${VERBOSE:+-v} ||
			log_warning "litellm config regen reported issues — starting with existing config"
	fi

	if [[ -x "$MODEL_SYNC" ]]; then
		log_verbose "start-ai: syncing provider + local model names via model-sync.sh (-n: no downloads on start)"
		"$MODEL_SYNC" -n ${VERBOSE:+-v} ||
			log_warning "model sync reported issues — continuing with existing names"
	fi

	# Kill stale processes
	lsof -ti :"$LITELLM_PORT" -sTCP:LISTEN 2>/dev/null | xargs kill 2>/dev/null || true
	pkill -f "bin/litellm" 2>/dev/null || true
	sleep 1

	if [[ -x "$LITELLM_START" ]]; then
		log "Starting litellm via $LITELLM_START..."
		setsid op run -- bash -c "$LITELLM_START </dev/null >>$TNE_LOG_DIR/litellm.log 2>&1" &>/dev/null &
	else
		echo "  ✗ litellm-start.sh not found at $LITELLM_START — run: litellm-install.sh" >&2
		return 1
	fi
	wait_port "$LITELLM_PORT" litellm 60
}

start_temporal() {
	if port_ready "$TEMPORAL_PORT"; then
		log_skip "temporal-dev"
		return 0
	fi
	# Pattern A (r-cto-ops92): formula owns the launchd plist.
	# temporal-dev (not core temporal) — see tap PR #19 for the rename rationale.
	log "Starting temporal-dev..."
	brew services start temporal-dev >/dev/null 2>&1 ||
		{
			echo "  ✗ temporal-dev: brew services failed" >&2
			return 1
		}
	wait_port "$TEMPORAL_PORT" temporal-dev 30
}

start_cliproxyapi() {
	if port_ready "$CLIPROXYAPI_PORT"; then
		log_skip "cliproxyapi"
		return 0
	fi
	command -v cliproxyapi >/dev/null 2>&1 ||
		{
			echo "  ✗ cliproxyapi not installed — brew install cliproxyapi" >&2
			return 1
		}
	# Seed XDG config from homebrew default if not present (never read from homebrew at runtime)
	local _cfg="$HOME/.config/cliproxyapi/config.yaml"
	if [[ ! -f "$_cfg" ]]; then
		mkdir -p "$(dirname "$_cfg")"
		cp /opt/homebrew/etc/cliproxyapi.conf "$_cfg" 2>/dev/null ||
			{
				echo "  ✗ cliproxyapi config not found — run: chezmoi apply" >&2
				return 1
			}
		log "Seeded $_cfg from homebrew default"
	fi
	# Harden OAuth token files — cliproxyapi writes them 644 by default
	chmod 600 "$HOME/.cli-proxy-api"/*.json 2>/dev/null || true
	log "Starting cliproxyapi..."
	setsid bash -c "cliproxyapi -config $_cfg \
		</dev/null >>$TNE_LOG_DIR/cliproxyapi.log 2>&1" &>/dev/null &
	wait_port "$CLIPROXYAPI_PORT" cliproxyapi 15
}

start_kimi_proxy() {
	if port_ready "$KIMI_CLAUDE_PROXY_PORT"; then
		log_skip "kimi proxy"
		return 0
	fi
	command -v claude-code-proxy >/dev/null 2>&1 ||
		{
			echo "  ⚠ claude-code-proxy not installed — kimi model unavailable"
			return 0
		}
	# Auth check: re-login if session expired (interactive TTY only)
	if ! claude-code-proxy kimi auth status >/dev/null 2>&1; then
		if [[ -t 0 ]]; then
			log "kimi proxy not authenticated — running auth login..."
			claude-code-proxy kimi auth login || {
				log_warning "kimi auth login failed — kimi models unavailable"
				return 1
			}
		else
			log_warning "kimi proxy not authenticated and no TTY — run: install-ai-auth.sh -p kimi"
			return 1
		fi
	fi
	log "Starting kimi proxy (claude-code-proxy)..."
	setsid bash -c "PORT=$KIMI_CLAUDE_PROXY_PORT claude-code-proxy serve \
		</dev/null >>$TNE_LOG_DIR/kimi-proxy.log 2>&1" &>/dev/null &
	wait_port "$KIMI_CLAUDE_PROXY_PORT" "kimi proxy" 15
}

start_routellm() {
	if port_ready "$ROUTELLM_PORT"; then
		log_skip "routellm"
		return 0
	fi
	local start_script="$SCRIPT_DIR/start-routellm.sh"
	if [[ ! -x "$start_script" ]]; then
		log_warning "start-routellm.sh not found — routellm skipped"
		return 0
	fi
	log "Starting routellm on :$ROUTELLM_PORT..."
	"$start_script" ${VERBOSE:+-v} || log_warning "routellm failed to start"
}

start_svc_graph() {
	if port_ready "$SVC_GRAPH_PORT"; then
		log_skip "svc-graph"
		return 0
	fi
	local svc_graph_dir="${WS_DIR}/git/src/sys/svc-graph"
	if [[ ! -d "$svc_graph_dir" ]]; then
		log "svc-graph not installed at $svc_graph_dir — skipping"
		return 0
	fi
	log "Starting svc-graph..."
	setsid bash -c "
		cd '$svc_graph_dir'
		[[ ! -d dist ]] && npm run build
		GRAPH_SERVICE_URL=http://localhost:$SVC_GRAPH_PORT \
		npm start \
			</dev/null >>$TNE_LOG_DIR/svc-graph.log 2>&1
	" &>/dev/null &
	wait_port "$SVC_GRAPH_PORT" svc-graph 30
}

check_brew_staleness() {
	# Non-blocking warning — does not auto-upgrade (r-cto-ops92: install vs lifecycle separation)
	local _outdated
	_outdated=$(brew outdated --formula 2>/dev/null | grep -E "^(litellm|temporal-dev|postgresql|redis)" || true)
	if [[ -n "$_outdated" ]]; then
		echo "  ⚠ AI-stack formulae outdated — run: brew upgrade $(echo "$_outdated" | tr '\n' ' ')" >&2
	fi
}

do_start() {
	mkdir -p "$TNE_LOG_DIR" "$TNE_DB_DIR"
	echo "Starting AI stack..."
	check_brew_staleness
	# Start mlflow early (slow); overlaps with postgres/redis
	start_mlflow
	start_postgres
	start_redis
	wait_mlflow
	start_litellm
	start_temporal
	start_cliproxyapi
	start_kimi_proxy
	start_routellm
	start_svc_graph
	echo ""
	do_status
}

case "$MODE" in
start) do_start ;;
stop) do_stop ;;
status) do_status ;;
esac
