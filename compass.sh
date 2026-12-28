#!/usr/bin/env bash
# compass.sh — switchable-backend launcher + harness entrypoint (meta-harness)
#
# Owns litellm + the general model-backend infra (mlflow, postgres, cliproxyapi)
# so Claude Code (and other harnesses) can switch between model backends via
# a single local litellm proxy. Does NOT own Temporal/svc-graph
# — those are tne-plugins-owned runtime dependencies and self-start via its own
# session-start hooks (_session-start-cai-service-monitor.sh), independent of
# this script.
#
# Manual:    op run --env-file ~/.config/tne/op-secrets.env -- compass.sh [-H harness] [-P provider] [-- harness-args...]
#
# With no flags/args: starts/verifies the stack and exits (service-only mode, e.g. LaunchAgent).
# With -H/-P or trailing args: starts/verifies the stack, then execs the resolved
# harness binary so `-p` and other harness flags pass through for batch or interactive use.
#
# Requires env vars listed in ~/.config/tne/op-secrets.env.
# References only brew-installed binaries — no ~/ws/git/src/ paths (general dev-env
# concern, decoupled from any specific plugin's installed location).
#
# Optional tne-plugins integration: if LOCAL_INFERENCE_CFG/LLM_CLI_CFG are set
# (e.g. exported by a tne-plugins hook) these are read for provider-sync drift
# checks and harness binary resolution; when unset/missing those steps just
# no-op. Sets COMPASS_ACTIVE=1 so callers (including tne-plugins skills) can
# sense whether they are running standalone or under compass.sh.
#
# @author Rich Tong

set -uo pipefail

# compass.sh only operates inside a TNE workspace (task #201).
if [[ -z "${WS_DIR:-}" ]]; then
	echo "compass.sh: WS_DIR is not set; it only runs inside a TNE workspace. Export WS_DIR (e.g. \$HOME/ws) and retry." >&2
	exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/lib-debug.sh
source "$SCRIPT_DIR/lib/lib-debug.sh"
# shellcheck source=lib/lib-network.sh
source "$SCRIPT_DIR/lib/lib-network.sh"

TNE_LOG_DIR="${TNE_LOG_DIR:-$HOME/ws/logs}"
TNE_DB_DIR="${TNE_DB_DIR:-$HOME/ws/db}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
POSTGRES_PORT="${POSTGRES_PORT:-5432}"
REDIS_PORT="${REDIS_PORT:-6379}"
CLIPROXYAPI_PORT="${CLIPROXYAPI_PORT:-8317}"
ROUTELLM_PORT="${ROUTELLM_PORT:-6060}"
LMS_PORT="${LMS_PORT:-1234}"
ROUTELLM_CFG="${ROUTELLM_CFG:-$HOME/.config/routellm/config.yaml}"
ROUTELLM_ROUTER="${ROUTELLM_ROUTER:-bert}"
# routellm's strong/weak model names need an explicit provider prefix (openai/)
# since they're proxied through LiteLLM's own OpenAI-compatible /v1 endpoint —
# without a prefix LiteLLM's get_llm_provider() can't infer a provider for
# arbitrary aliases like "kimi-k2.6" and raises BadRequestError.
ROUTELLM_STRONG_MODEL="${ROUTELLM_STRONG_MODEL:-openai/claude-sonnet-5}"
ROUTELLM_WEAK_MODEL="${ROUTELLM_WEAK_MODEL:-openai/kimi-k2.6}"
LITELLM_CFG="${LITELLM_CFG:-$HOME/.config/litellm/config.yaml}"
START_MLFLOW="${START_MLFLOW:-$SCRIPT_DIR/start-mlflow.sh}"
START_POSTGRES="${START_POSTGRES:-$SCRIPT_DIR/start-postgres.sh}"
START_REDIS="${START_REDIS:-$SCRIPT_DIR/start-redis.sh}"
START_CLIPROXYAPI="${START_CLIPROXYAPI:-$SCRIPT_DIR/start-cliproxyapi.sh}"

# Sensing contract for downstream skills/hooks (inherited by every subprocess
# compass.sh execs into, e.g. the Claude Code harness and anything it spawns):
# COMPASS_ACTIVE unset => treat this as a vanilla Claude Code session talking
# directly to Anthropic's API. COMPASS_ACTIVE=1 => backend stack is up at
# these ports; route through it instead of guessing/hardcoding ports.
export COMPASS_ACTIVE=1
export LITELLM_PORT MLFLOW_PORT CLIPROXYAPI_PORT LMS_PORT ROUTELLM_PORT
LITELLM_DB="${LITELLM_DB:-litellm}"
# Optional — only set by callers (e.g. a tne-plugins hook) that want compass.sh
# to drift-check litellm config against a provider catalog / resolve a harness
# binary by name. Unset by default: compass.sh has no hard dependency on any
# plugin's installed config location. Exported so sync-model.sh (invoked as a
# subprocess below) can gate lls/* registration on the same catalog.
LOCAL_INFERENCE_CFG="${LOCAL_INFERENCE_CFG:-}"
LLM_CLI_CFG="${LLM_CLI_CFG:-}"
export LOCAL_INFERENCE_CFG LLM_CLI_CFG

# ── Parse flags (r-cto-dev173-getopts-single-letter-flags) ────────────────────
# -H harness  : which CLI binary to exec (default: claude). Resolved against
#               binaries.<name>.cmd_template[0] in llm-cli.yaml if LLM_CLI_CFG is set.
# -P provider : which model/provider to route to via the litellm proxy. Sets
#               TNE_ACTIVE_PROVIDER and, for the claude harness, is also passed
#               as `--model provider`.
# Everything after the flags (or after a literal `--`) is passed verbatim to
# the resolved harness binary — this is what lets `-p` reach claude untouched.
# port_status LABEL PORT — one line of a --status table, ✓/✗ by TCP port.
port_status() {
	local label="$1" port="$2"
	if port_open "$port"; then
		echo "  ✓ $label :$port"
	else
		echo "  ✗ $label :$port"
	fi
}

do_status() {
	echo "compass.sh backend status:"
	port_status mlflow "$MLFLOW_PORT"
	port_status postgres "$POSTGRES_PORT"
	port_status redis "$REDIS_PORT"
	port_status litellm "$LITELLM_PORT"
	port_status cliproxyapi "$CLIPROXYAPI_PORT"
	port_status routellm "$ROUTELLM_PORT"
	port_status lms-server "$LMS_PORT"
}

# do_stop — kill compass-managed sidecars by port. postgres/redis are left
# running under brew services (same as start-ai.sh's do_stop) since they are
# shared daemons, not compass-owned processes.
do_stop() {
	echo "Stopping compass.sh sidecars..."
	for port in "$MLFLOW_PORT" "$LITELLM_PORT" "$CLIPROXYAPI_PORT" "$ROUTELLM_PORT"; do
		lsof -ti :"$port" -sTCP:LISTEN 2>/dev/null | xargs kill 2>/dev/null || true
	done
	if command -v lms >/dev/null 2>&1; then
		lms server stop &>/dev/null || true
	fi
	echo "  ✓ sidecars stopped (postgres/redis left running)"
	sys_restore
}

# Spotlight + AVG scanning are disabled only while compass.sh is running (they
# eat CPU during AI dev sessions) and restored by --stop. Disabling needs sudo,
# so skip unless passwordless sudo works or we have a tty to prompt on — a
# LaunchAgent run must never hang. COMPASS_SYS_OPTIMIZE=false opts out.
SYS_OPTIMIZE_SH="${SYS_OPTIMIZE_SH:-$SCRIPT_DIR/sys-optimize.sh}"
COMPASS_SYS_OPTIMIZE="${COMPASS_SYS_OPTIMIZE:-true}"
sys_can_sudo() { sudo -n true 2>/dev/null || [[ -t 0 ]]; }
sys_optimize() {
	[[ "$COMPASS_SYS_OPTIMIZE" == "true" ]] || return 0
	if sys_can_sudo; then
		"$SYS_OPTIMIZE_SH" optimize || log_warning "sys-optimize failed — continuing"
	else
		log_warning "skipping sys-optimize: needs sudo and no tty (run sys-optimize.sh sudoers once)"
	fi
}
sys_restore() {
	# Always restore on --stop, even if opted out now, so Spotlight is never left off.
	if sys_can_sudo; then
		"$SYS_OPTIMIZE_SH" restore || log_warning "sys-optimize restore failed — run: sys-optimize.sh restore"
	else
		log_warning "Spotlight may still be off: run sys-optimize.sh restore"
	fi
}

# Master switch: services (and tne-plugins SessionStart hooks) start only when
# this is set, and only compass.sh sets it.
export TNE_SERVICES=1

case "${1:-}" in
--status)
	do_status
	exit 0
	;;
--stop)
	do_stop
	exit 0
	;;
esac

sys_optimize

HARNESS="claude"
PROVIDER=""
INVOKED_WITH_ARGS=0
[[ $# -gt 0 ]] && INVOKED_WITH_ARGS=1

while getopts ":H:P:" opt; do
	case "$opt" in
	H) HARNESS="$OPTARG" ;;
	P) PROVIDER="$OPTARG" ;;
	:) die "-$OPTARG requires an argument" ;;
	\?) die "unknown option -$OPTARG (compass flags: -H harness, -P provider; use -- before harness args)" ;;
	esac
done
shift $((OPTIND - 1))
[[ "${1:-}" == "--" ]] && shift

# wait_healthy URL LABEL [RETRIES] — poll a health endpoint until it returns
# HTTP 200, or report failure. port_open only proves the TCP port accepted a
# connection; it does not prove the app layer is serving requests — e.g.
# litellm's process can be up with a stuck DB connection pool while /v1/models
# 503s with no_db_connection.
# ACCEPT_ANY=true treats any HTTP response (even 401/403) as healthy — for
# endpoints like cliproxyapi's /v1/models that require an API key compass.sh
# doesn't set, where any real HTTP response still proves the app is serving.
wait_healthy() {
	local url="$1" label="$2" retries="${3:-10}" accept_any="${4:-false}" i code
	for ((i = 1; i <= retries; i++)); do
		code=$(curl -s -o /dev/null -w '%{http_code}' -m 2 "$url" 2>/dev/null)
		if [[ "$code" == "200" ]] || { [[ "$accept_any" == "true" ]] && [[ -n "$code" ]] && [[ "$code" != "000" ]]; }; then
			log_message "$label healthy ($url -> $code)"
			return 0
		fi
		sleep 1
	done
	log_warning "$label not healthy after ${retries}s ($url -> ${code:-no response})"
	return 1
}

# ── Validate required secrets ──────────────────────────────────────────────────
for _var in \
	LITELLM_MASTER_KEY MOONSHOT_API_KEY MINIMAX_API_KEY MINIMAX_PLAN_KEY \
	Z_AI_PLAN_KEY ALIBABA_PLAN_KEY DEEPSEEK_API_KEY OPENROUTER_API_KEY \
	GEMINI_API_KEY SAMBANOVA_API_KEY CLIPROXYAPI_KEY OPENAI_API_KEY \
	LM_STUDIO_API_TOKEN; do
	[[ -z "${!_var:-}" ]] && die "$_var unset — run via: op run --env-file ~/.config/tne/op-secrets.env -- compass.sh"
done

# ── Provider-sync sanity check (non-fatal, optional) ───────────────────────────
# Cross-check the lms/lls ports hardcoded in litellm config.yaml against the
# canonical facts in LOCAL_INFERENCE_CFG (a tne-plugins-owned provider catalog,
# r-cto-dev-local-inference Law VIII), if the caller has set that env var.
# Drift here is exactly the class of bug that caused the Gemini/lms naming
# incident — warn loudly but don't block startup on it. No-op when
# LOCAL_INFERENCE_CFG is unset (standalone compass.sh usage).
if [[ -n "$LOCAL_INFERENCE_CFG" && -f "$LOCAL_INFERENCE_CFG" && -f "$LITELLM_CFG" ]]; then
	_LMS_PORT=$(awk '/^  primary:/{f=1} f&&/port:/{print $2; exit}' "$LOCAL_INFERENCE_CFG")
	_LLS_PORT=$(awk '/^  fallback:/{f=1} f&&/port:/{print $2; exit}' "$LOCAL_INFERENCE_CFG")
	_LLS_ENABLED=$(awk '/^  fallback:/{f=1} f&&/enabled:/{print $2; exit}' "$LOCAL_INFERENCE_CFG")
	if [[ -n "$_LMS_PORT" ]] && ! grep -q "localhost:${_LMS_PORT}" "$LITELLM_CFG"; then
		log_warning "litellm config.yaml has no lms/* entry on port $_LMS_PORT (local-inference.yaml primary) — provider sync drift?"
	fi
	if [[ "$_LLS_ENABLED" != "false" ]] && [[ -n "$_LLS_PORT" ]] && ! grep -q "localhost:${_LLS_PORT}" "$LITELLM_CFG"; then
		log_warning "litellm config.yaml has no lls/* entry on port $_LLS_PORT (local-inference.yaml fallback) — provider sync drift?"
	fi
fi

mkdir -p "$TNE_LOG_DIR" "$TNE_DB_DIR"

# ── mlflow ────────────────────────────────────────────────────────────────────
_START_MLFLOW=0
if ! port_open "$MLFLOW_PORT"; then
	_START_MLFLOW=1
	log_message "Starting mlflow..."
	setsid bash -c "'$START_MLFLOW' &>>'$TNE_LOG_DIR/mlflow.log'" &>/dev/null &
fi

# ── lms-server (LM Studio local inference server) ──────────────────────────────
_START_LMS=0
if ! port_open "$LMS_PORT" && command -v lms >/dev/null 2>&1; then
	_START_LMS=1
	log_message "Starting lms-server..."
	"$SCRIPT_DIR/start-lms-server.sh" &>/dev/null &
fi

# ── postgres (brew service — idempotent, delegated) ────────────────────────────
"$START_POSTGRES" || log_warning "start-postgres.sh reported issues"

# ── redis (brew service — idempotent, delegated) ───────────────────────────────
"$START_REDIS" || log_warning "start-redis.sh reported issues"

# ── model sync (non-fatal, optional) ───────────────────────────────────────────
# Resolves/refreshes litellm's model_list from provider catalogs before litellm
# starts, so a fresh boot has current model IDs. Only runs if a MODEL_SYNC
# script is present on this machine (e.g. bin/sync-model.sh) — no-op otherwise.
MODEL_SYNC="${MODEL_SYNC:-$SCRIPT_DIR/sync-model.sh}"
if [[ -x "$MODEL_SYNC" ]]; then
	log_message "Syncing model list..."
	"$MODEL_SYNC" -n ${VERBOSE:+-v} || log_warning "model sync reported issues — continuing with existing names"
fi

# ── litellm ───────────────────────────────────────────────────────────────────
_START_LITELLM=0
if ! port_open "$LITELLM_PORT"; then
	_START_LITELLM=1
	[[ -f "$LITELLM_CFG" ]] || die "litellm config missing at $LITELLM_CFG"
	export DATABASE_URL="postgresql://${USER}@localhost/${LITELLM_DB}"
	log_message "Starting litellm..."
	# Ensure Prisma query engine is present
	_LITELLM_CELLAR="$(brew --cellar litellm 2>/dev/null)/$(brew list --versions litellm 2>/dev/null | awk '{print $2}')"
	_VENV="$_LITELLM_CELLAR/libexec/venv"
	_PRISMA="$_VENV/bin/prisma"
	_SCHEMA="$_VENV/lib/python3.12/site-packages/litellm/proxy/schema.prisma"
	if [[ -x "$_PRISMA" && -f "$_SCHEMA" ]]; then
		_QE=$(find "$HOME/.cache/prisma-python" -name "query-engine-darwin-arm64" 2>/dev/null | head -1)
		if [[ -z "$_QE" || ! -x "$_QE" ]]; then
			PATH="$_VENV/bin:$PATH" "$_PRISMA" generate --schema="$_SCHEMA" >/dev/null 2>&1 || true
		fi
	fi
	setsid bash -c "
        litellm --config $LITELLM_CFG --port $LITELLM_PORT \
            </dev/null >>$TNE_LOG_DIR/litellm.log 2>&1
    " &>/dev/null &
fi

# ── cliproxyapi ───────────────────────────────────────────────────────────────
_START_CLIPROXYAPI=0
if ! port_open "$CLIPROXYAPI_PORT" && command -v cliproxyapi >/dev/null 2>&1; then
	_START_CLIPROXYAPI=1
	log_message "Starting cliproxyapi..."
	setsid bash -c "'$START_CLIPROXYAPI' &>>'$TNE_LOG_DIR/cliproxyapi.log'" &>/dev/null &
fi

# ── routellm (difficulty-routing server; optional) ─────────────────────────────
# Modular, like model-sync above: delegate to start-routellm.sh rather than
# inlining its startup command here, so the routellm launch logic has exactly
# one owner regardless of which entrypoint (compass.sh or start-ai.sh) runs it.
_START_ROUTELLM=0
ROUTELLM_START="${ROUTELLM_START:-$SCRIPT_DIR/start-routellm.sh}"
if ! port_open "$ROUTELLM_PORT" && [[ -x "$ROUTELLM_START" ]]; then
	_START_ROUTELLM=1
	log_message "Starting routellm..."
	# Backgrounded like mlflow/litellm/cliproxyapi above — start-routellm.sh
	# blocks internally until healthy (up to 180s for a cold HF weights
	# download), so run it out-of-line and let the health-wait section below
	# poll the port instead of stalling compass.sh behind it.
	setsid bash -c "$ROUTELLM_START ${VERBOSE:+-v} >>$TNE_LOG_DIR/routellm.log 2>&1" &>/dev/null &
fi

# ── Wait for just-started services in parallel ──────────────────────────────
# Serializing these waits would add each service's full retry budget back to
# back even though the launches above already ran concurrently via setsid —
# backgrounding the health probes too keeps boot latency bounded by the
# slowest single service, not the sum of all of them.
_HEALTH_PIDS=()
[[ "$_START_MLFLOW" -eq 1 ]] && {
	wait_healthy "http://localhost:$MLFLOW_PORT" mlflow &
	_HEALTH_PIDS+=("$!")
}
[[ "$_START_LMS" -eq 1 ]] && {
	wait_healthy "http://localhost:$LMS_PORT/v1/models" lms-server 10 true &
	_HEALTH_PIDS+=("$!")
}
[[ "$_START_LITELLM" -eq 1 ]] && {
	# litellm's cold start (DB connect + provider registration) can exceed the
	# default 10s budget; the real correctness gate is the foreground probe
	# below, so this just needs to avoid false-negative log warnings on a
	# clean boot.
	wait_healthy "http://localhost:$LITELLM_PORT/health/liveliness" litellm 30 true &
	_HEALTH_PIDS+=("$!")
}
[[ "$_START_CLIPROXYAPI" -eq 1 ]] && {
	wait_healthy "http://localhost:$CLIPROXYAPI_PORT/v1/models" cliproxyapi 5 true &
	_HEALTH_PIDS+=("$!")
}
[[ "$_START_ROUTELLM" -eq 1 ]] && {
	# start-routellm.sh's own internal wait already covers the up-to-180s cold
	# HF-weights-download case; this just confirms the port before proceeding.
	wait_healthy "http://localhost:$ROUTELLM_PORT/health" routellm 180 true &
	_HEALTH_PIDS+=("$!")
}
for _pid in "${_HEALTH_PIDS[@]:-}"; do
	if [[ -n "$_pid" ]]; then
		wait "$_pid" 2>/dev/null || true
	fi
done

log_message "Backend stack launched — check logs in $TNE_LOG_DIR"

# ── Wait for litellm + verify secret injection ─────────────────────────────────
# Foreground/authenticated-shell start makes secret injection observable —
# unlike a no-TTY LaunchAgent launch, where op run has silently produced a
# litellm process reparented to launchd with empty provider credentials.
for _ in $(seq 1 30); do
	port_open "$LITELLM_PORT" && break
	sleep 2
done
port_open "$LITELLM_PORT" || die "litellm did not come up on :$LITELLM_PORT after 60s. Check $TNE_LOG_DIR/litellm.log"

_PROBE="$(curl -s -m 15 -X POST "http://localhost:$LITELLM_PORT/v1/chat/completions" \
	-H "Authorization: Bearer $LITELLM_MASTER_KEY" \
	-H "Content-Type: application/json" \
	-d '{"model":"claude-haiku","messages":[{"role":"user","content":"ping"}],"max_tokens":5}')" || {
		log_warning "could not reach litellm to verify secret injection (network error); proceeding anyway."
		_PROBE=""
	}
if echo "$_PROBE" | grep -q "Missing credentials"; then
	log_message "ERROR — litellm is up but running without injected secrets (Missing credentials)."
	log_message "this happens when litellm was started outside an authenticated op run session."
	die "fix — pkill -f 'litellm --config' && rerun compass.sh from an authenticated interactive shell."
fi

# ── litellm silent-degradation check (unconditional) ───────────────────────
# Runs even when compass.sh did not start litellm this invocation (port was
# already up), because a process can pass port_open + the secret-injection
# probe above while its DB connection pool is stuck — /v1/models is the only
# endpoint that actually exercises the auth DB. Discovered in production:
# litellm stayed "up" for hours serving 503 no_db_connection on every request.
# Runs after the secret-injection probe (not before) so a freshly-started
# litellm has already been proven up on its port and given time to warm up
# its DB pool — otherwise this check can fire mid-warmup and log a false
# "possible stuck DB connection" warning on every fresh start.
if port_open "$LITELLM_PORT" && [[ -n "${LITELLM_MASTER_KEY:-}" ]]; then
	_models_resp=$(curl -s -m 5 "http://localhost:$LITELLM_PORT/v1/models" \
		-H "Authorization: Bearer $LITELLM_MASTER_KEY" 2>/dev/null)
	if ! echo "$_models_resp" | grep -q '"data"[[:space:]]*:[[:space:]]*\['; then
		# Truncate before logging — the response body is server-controlled and
		# could echo back header/auth context in an error payload; cap it so a
		# malformed or unexpectedly verbose error never dumps sensitive content
		# into TNE_LOG_DIR in full.
		_models_resp_trunc="${_models_resp:0:200}"
		if echo "$_models_resp" | grep -qi "no_db_connection\|No connected db"; then
			# Specific root cause seen in production: general_settings.master_key /
			# .database_url were missing from config.yaml, so litellm never wired
			# env DATABASE_URL/LITELLM_MASTER_KEY into its Prisma client — every
			# request (including /v1/models) fell through to DB-backed virtual-key
			# auth with no DB connected. Fixed by install-litellm.sh writing both
			# keys as os.environ/ refs; this branch catches the case where an
			# existing config.yaml predates that fix and needs re-running install.
			log_warning "litellm DB not connected — re-run install-litellm.sh to wire general_settings.master_key/database_url (os.environ/ refs), then pkill -f 'litellm --config' && rerun compass.sh: $_models_resp_trunc"
		else
			log_warning "litellm /v1/models did not return a valid model list — possible stuck DB connection: $_models_resp_trunc"
		fi
	fi
fi

# ── Launch harness, if invoked with any flags/args (batch -p or interactive) ──
if [[ "$INVOKED_WITH_ARGS" -eq 1 ]]; then
	_BINARY="$HARNESS"
	if [[ -n "$LLM_CLI_CFG" && -f "$LLM_CLI_CFG" ]] && command -v python3 >/dev/null 2>&1; then
		_RESOLVED=$(python3 -c "
import yaml
cfg = yaml.safe_load(open('$LLM_CLI_CFG'))
b = cfg.get('binaries', {}).get('$HARNESS')
print(b['cmd_template'][0] if b else '')
" 2>/dev/null)
		[[ -n "$_RESOLVED" ]] && _BINARY="$_RESOLVED"
	fi
	command -v "$_BINARY" >/dev/null 2>&1 || die "harness '$HARNESS' (binary '$_BINARY') not found on PATH"

	export ANTHROPIC_BASE_URL="http://localhost:$LITELLM_PORT"
	export ANTHROPIC_API_KEY="$LITELLM_MASTER_KEY"
	[[ -n "$PROVIDER" ]] && export TNE_ACTIVE_PROVIDER="$PROVIDER"
	if [[ -n "$PROVIDER" && "$HARNESS" == "claude" ]]; then
		set -- --model "$PROVIDER" "$@"
	fi
	log_verbose "exec $_BINARY $*"
	exec "$_BINARY" "$@"
fi
