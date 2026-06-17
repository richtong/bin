#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Full AI stack health check — 3-phase cascade per r-cto-dev97-test-gates Law VIII.
## Startup-cadence gate: bias complete over fast.
##
## Phase 1 — unit:   binaries present, config valid, provider API keys
## Phase 2 — system: all sidecar ports + health endpoints
## Phase 3 — e2e:    live model round-trips + quality probe (delegates to ai-test.sh)
##
## Usage:  check-ai.sh [--unit|--system|--e2e|--all] [-v] [-q]
##
## @author Rich Tong
## @returns 0 on success
#
set -uo pipefail && SCRIPTNAME="${BASH_SOURCE[0]}"
SCRIPTNAME="$(basename "$SCRIPTNAME")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
QUIET="${QUIET:-false}"
export FLAGS="${FLAGS:-""}"

POSTGRES_PORT="${POSTGRES_PORT:-5432}"
REDIS_PORT="${REDIS_PORT:-6379}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
TEMPORAL_PORT="${TEMPORAL_PORT:-7233}"
CLIPROXYAPI_PORT="${CLIPROXYAPI_PORT:-8317}"
KIMI_CLAUDE_PROXY_PORT="${KIMI_CLAUDE_PROXY_PORT:-3457}"
ROUTELLM_PORT="${ROUTELLM_PORT:-6060}"
LLS_PORT="${LLS_PORT:-8081}"
LITELLM_CFG="${LITELLM_CFG:-$HOME/.config/litellm/config.yaml}"
TEMPORAL_DB="${TEMPORAL_DB:-${WS_DIR:-$HOME/ws}/db/temporal/temporal.db}"

# Locate ai-test.sh — try sibling lib, then absolute path
_find_ai_test() {
	local candidates=(
		"${AI_TEST_SCRIPT:-}"
		"$SCRIPT_DIR/../lib/scripts/ai-test.sh"
		"$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null | xargs -I{} echo {}/scripts/ai-test.sh)"
		"${WS_DIR:-$HOME/ws}/git/src/lib/scripts/ai-test.sh"
	)
	for c in "${candidates[@]}"; do
		[[ -x "$c" ]] && echo "$c" && return
	done
	return 1
}

PHASE="all"
START_FIRST=false
OPTIND=1
while [[ $# -gt 0 ]]; do
	case "$1" in
	--unit) PHASE="unit" ;;
	--system) PHASE="system" ;;
	--e2e) PHASE="e2e" ;;
	--all) PHASE="all" ;;
	--start) START_FIRST=true ;;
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

# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

# ── Counters + helpers ────────────────────────────────────────────────────────
_pass=0
_fail=0
_warn=0

_ok() {
	((_pass++)) || true
	$QUIET || echo "  ✓ $*"
}
_fail() {
	((_fail++)) || true
	echo "  ✗ $*" >&2
}
_warn() {
	((_warn++)) || true
	echo "  ⚠ $*"
}
_section() {
	echo ""
	echo "══ $* ══"
}

port_ready() { nc -z localhost "$1" 2>/dev/null; }

http_ok() {
	local url="$1" auth_header="${2:-}"
	local code
	if [[ -n "$auth_header" ]]; then
		code=$(curl -sf -o /dev/null -w "%{http_code}" --max-time 5 -H "$auth_header" "$url" 2>/dev/null || echo "000")
	else
		code=$(curl -sf -o /dev/null -w "%{http_code}" --max-time 5 "$url" 2>/dev/null || echo "000")
	fi
	[[ "$code" == "200" ]]
}

_litellm_key() {
	# Per r-coo92 Principle VIII: scripts must assume secrets are pre-resolved
	# in env by .envrc/launchd. Never call `op read` directly — that triggers a
	# Touch ID storm. Unresolved op:// literals indicate a missing .envrc source.
	local k="${LITELLM_MASTER_KEY:-}"
	if [[ -z "$k" || "$k" == op://* ]]; then
		echo ""
	else
		echo "$k"
	fi
}

# ── Phase 1: Unit ─────────────────────────────────────────────────────────────
run_unit() {
	_section "Phase 1 — unit: binaries + config + keys"

	echo "  binaries:"
	for bin in litellm mlflow temporal op yq curl nc; do
		if command -v "$bin" >/dev/null 2>&1; then
			_ok "$bin"
		else
			case "$bin" in
			litellm | mlflow) _fail "$bin missing — run: make ai-install" ;;
			temporal) _fail "temporal missing — brew install temporal" ;;
			op) _fail "op (1Password CLI) missing — brew install 1password-cli" ;;
			yq) _fail "yq missing — brew install yq" ;;
			*) _warn "$bin missing" ;;
			esac
		fi
	done

	echo "  config:"
	if [[ -f "$LITELLM_CFG" ]]; then
		if yq e '.' "$LITELLM_CFG" >/dev/null 2>&1; then
			local count
			count=$(yq '.model_list | length' "$LITELLM_CFG" 2>/dev/null || echo "?")
			_ok "litellm config: $count models ($LITELLM_CFG)"
		else
			_fail "litellm config invalid YAML: $LITELLM_CFG"
		fi
	else
		_fail "litellm config missing — run: litellm-install.sh"
	fi

	echo "  provider keys:"
	if [[ -x "$SCRIPT_DIR/check-ai-keys.sh" ]]; then
		if "$SCRIPT_DIR/check-ai-keys.sh" ${QUIET:+-q} 2>&1; then
			_ok "check-ai-keys.sh passed"
		else
			_fail "check-ai-keys.sh: one or more provider keys invalid"
		fi
	else
		_warn "check-ai-keys.sh not found — skipping"
	fi

	echo "  claude code:"
	if command -v claude &>/dev/null; then
		if claude auth status 2>/dev/null | grep -q '"loggedIn": true'; then
			_ok "claude auth: logged in"
		else
			_fail "claude auth: not logged in — run: claude login"
		fi
		for _p in tne claude-mem pyright-lsp; do
			if claude plugin list 2>/dev/null | grep -q "$_p"; then
				_ok "claude plugin: $_p"
			else
				_fail "claude plugin: $_p missing — run: claude plugin install $_p"
			fi
		done
		unset _p
		_mcp_fail=$(claude mcp list 2>/dev/null | grep -c "✗" || echo 0)
		if [[ "$_mcp_fail" -eq 0 ]]; then
			_ok "claude mcp: all servers connected"
		else
			_warn "claude mcp: $_mcp_fail server(s) unhealthy — run: claude mcp list"
		fi
	else
		_warn "claude not in PATH — install: https://claude.ai/download"
	fi
}

# ── Phase 2: System ───────────────────────────────────────────────────────────
run_system() {
	_section "Phase 2 — system: ports + health"

	echo "  infrastructure:"
	if port_ready "$POSTGRES_PORT"; then
		if pg_isready -q 2>/dev/null; then _ok "postgres :$POSTGRES_PORT"; else _warn "postgres :$POSTGRES_PORT port open, pg_isready failed"; fi
	else
		_fail "postgres :$POSTGRES_PORT stopped — brew services start postgresql@17"
	fi

	if port_ready "$REDIS_PORT"; then
		if redis-cli -p "$REDIS_PORT" ping 2>/dev/null | grep -q "PONG"; then _ok "redis :$REDIS_PORT"; else _warn "redis :$REDIS_PORT port open, ping failed"; fi
	else
		_fail "redis :$REDIS_PORT stopped — brew services start redis"
	fi

	echo "  sidecars:"
	if port_ready "$MLFLOW_PORT"; then
		if http_ok "http://localhost:$MLFLOW_PORT/health"; then _ok "mlflow :$MLFLOW_PORT"; else _warn "mlflow :$MLFLOW_PORT port open, /health failed"; fi
	else
		_fail "mlflow :$MLFLOW_PORT stopped — run: make ai"
	fi

	local _key
	_key=$(_litellm_key)
	if port_ready "$LITELLM_PORT"; then
		if http_ok "http://localhost:$LITELLM_PORT/health/readiness"; then _ok "litellm :$LITELLM_PORT /health/readiness"; else _warn "litellm :$LITELLM_PORT port open, /health/readiness failed"; fi
		if [[ -n "$_key" ]]; then
			local health_json healthy unhealthy
			health_json=$(curl -sf --max-time 10 "http://localhost:$LITELLM_PORT/health" \
				-H "Authorization: Bearer $_key" 2>/dev/null || echo "{}")
			healthy=$(echo "$health_json" | python3 -c \
				"import sys,json; d=json.load(sys.stdin); print(len(d.get('healthy_endpoints',[])))" 2>/dev/null || echo "?")
			unhealthy=$(echo "$health_json" | python3 -c \
				"import sys,json; d=json.load(sys.stdin); print(len(d.get('unhealthy_endpoints',[])))" 2>/dev/null || echo "?")
			if [[ "$unhealthy" == "0" ]]; then
				_ok "litellm endpoints: $healthy healthy, 0 unhealthy"
			elif [[ "$healthy" != "?" && "$unhealthy" != "?" ]]; then
				# claude-* skip by design (Max OAuth), so partial unhealthy is expected
				local claude_count
				claude_count=$(echo "$health_json" | python3 -c \
					"import sys,json; d=json.load(sys.stdin); print(len([e for e in d.get('unhealthy_endpoints',[]) if 'claude' in str(e.get('model_name', e.get('model','')))]))" 2>/dev/null || echo "0")
				local real_unhealthy=$((unhealthy - claude_count))
				if [[ "$real_unhealthy" -le 0 ]]; then
					_ok "litellm endpoints: $healthy healthy ($claude_count claude-* skipped by design)"
				else
					_warn "litellm endpoints: $healthy healthy, $real_unhealthy non-claude unhealthy — check provider keys"
				fi
			fi
		else
			_warn "LITELLM_MASTER_KEY not resolved — skipping endpoint health"
		fi
	else
		_fail "litellm :$LITELLM_PORT stopped — run: make ai"
	fi

	if port_ready "$TEMPORAL_PORT"; then
		local _tpid
		_tpid=$(pgrep -f "temporal server start-dev" | head -1)
		if [[ -n "$_tpid" ]] && lsof -p "$_tpid" 2>/dev/null | grep -q "$TEMPORAL_DB"; then
			_ok "temporal :$TEMPORAL_PORT (persistent DB)"
		else
			_warn "temporal :$TEMPORAL_PORT running but DB may be in-memory"
		fi
	else
		_fail "temporal :$TEMPORAL_PORT stopped — run: make ai"
	fi

	echo "  subscription bridges:"
	if port_ready "$CLIPROXYAPI_PORT"; then
		local _ckey="${CLIPROXYAPI_KEY:-}"
		if [[ -n "$_ckey" ]]; then
			if http_ok "http://localhost:$CLIPROXYAPI_PORT/v1/models" "Authorization: Bearer $_ckey"; then
				_ok "cliproxyapi :$CLIPROXYAPI_PORT"
			else
				_warn "cliproxyapi :$CLIPROXYAPI_PORT auth failed — run: make ai-auth PROVIDER=gemini"
			fi
		else
			_ok "cliproxyapi :$CLIPROXYAPI_PORT port open (CLIPROXYAPI_KEY unset — skipping auth)"
		fi
	else
		_fail "cliproxyapi :$CLIPROXYAPI_PORT stopped — run: make ai"
	fi

	if port_ready "$KIMI_CLAUDE_PROXY_PORT"; then
		_ok "kimi proxy :$KIMI_CLAUDE_PROXY_PORT"
	else
		_fail "kimi proxy :$KIMI_CLAUDE_PROXY_PORT stopped — run: make ai"
	fi

	echo "  optional:"
	# shellcheck disable=SC2015
	port_ready "$ROUTELLM_PORT" &&
		_ok "routellm :$ROUTELLM_PORT" ||
		_warn "routellm :$ROUTELLM_PORT not running (run: make routellm)"
	# shellcheck disable=SC2015
	port_ready "$LLS_PORT" &&
		_ok "llama-server :$LLS_PORT" ||
		_warn "llama-server :$LLS_PORT not running (run: make lls-start)"
}

# ── Phase 3: E2E ──────────────────────────────────────────────────────────────
run_e2e() {
	_section "Phase 3 — e2e: live model calls + quality gate"

	if ! port_ready "$LITELLM_PORT"; then
		_fail "litellm :$LITELLM_PORT not running — skipping e2e"
		return 1
	fi

	local _script
	if ! _script=$(_find_ai_test); then
		_fail "ai-test.sh not found — check lib submodule (AI_TEST_SCRIPT to override)"
		return 1
	fi

	echo "  delegate: $_script"
	local _e2e_fail=0
	LITELLM_CFG="$LITELLM_CFG" "$_script" models || ((_e2e_fail++)) || true
	LITELLM_CFG="$LITELLM_CFG" "$_script" quality || ((_e2e_fail++)) || true
	[[ "$_e2e_fail" -eq 0 ]] || _fail "e2e: $_e2e_fail phase(s) failed"
}

# ── Summary ───────────────────────────────────────────────────────────────────
_summary() {
	echo ""
	echo "══ Summary ══"
	echo "   passed: $_pass | failed: $_fail | warnings: $_warn"
	if [[ "$_fail" -gt 0 ]]; then
		echo "   RESULT: FAIL ✗"
		return 1
	fi
	echo "   RESULT: PASS ✓"
}

if $START_FIRST; then
	_start_script="$SCRIPT_DIR/start-ai.sh"
	if [[ -x "$_start_script" ]]; then
		echo "Starting AI stack before checks..."
		"$_start_script" || echo "  ⚠ start-ai.sh exited non-zero — continuing checks"
	else
		echo "  ⚠ start-ai.sh not found — skipping startup"
	fi
fi

case "$PHASE" in
unit)
	run_unit
	_summary
	;;
system)
	run_system
	_summary
	;;
e2e)
	run_e2e
	_summary
	;;
all)
	run_unit
	run_system
	run_e2e
	_summary
	;;
esac
