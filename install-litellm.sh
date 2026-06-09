#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install and configure LiteLLM proxy as a launchd-managed service.
##
## Owns everything that must happen ONCE at install time:
##   1. Seeds ~/.config/litellm/config.yaml from repo template
##   2. Merges provider model_list entries (PROVIDERS list)
##   3. Adds lls/* llama-server entries (from LM Studio GGUF models)
##   4. Sets ANTHROPIC_BASE_URL + ANTHROPIC_CUSTOM_HEADERS in shell configs
##   5. Runs Prisma generate + db push (once, stamped)
##   6. Writes ~/Library/LaunchAgents/ai.tne.litellm.plist
##   7. Loads plist via launchctl
##
## After running, `make litellm` in include.ai.mk is a thin start-only wrapper.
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

PROVIDERS="${PROVIDERS:-claude,codex,gemini,kimi,qwen,glm,sambanova}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
TNE_REPO="${TNE_REPO:-${WS_DIR:-$HOME/ws}/git/src/sys/tne-plugins}"
LITELLM_DB="${LITELLM_DB:-litellm}"
PRISMA_STAMP="${PRISMA_STAMP:-$HOME/.local/share/make-ai/.stamp-prisma-generated}"

OPTIND=1
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install and configure LiteLLM proxy (config, Prisma, LaunchAgent)
			usage: $SCRIPTNAME [ flags ]
			flags:
			       -h help
			       -d $($DEBUGGING && echo "no ")debugging
			       -v $($VERBOSE && echo "not ")verbose
			       -f $($FORCE && echo "do not ")force reinstall even if config already exists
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
source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh lib-ai.sh

# ── 1. Seed config ────────────────────────────────────────────────────────────
log_verbose "install-litellm: configuring LiteLLM proxy"
if ! command -v yq >/dev/null 2>&1; then
	log_warning "yq not found — skipping litellm config generation (install yq first)"
	exit 0
fi
if [[ ! -d "$TNE_REPO" ]]; then
	log_warning "TNE_REPO=$TNE_REPO not found — skipping litellm config generation"
	exit 0
fi

mkdir -p "$HOME/.config/litellm"
LITELLM_CFG="$HOME/.config/litellm/config.yaml"

if [[ ! -f "$LITELLM_CFG" && -f "$TNE_REPO/litellm_config.yaml" ]]; then
	cp "$TNE_REPO/litellm_config.yaml" "$LITELLM_CFG"
	log_verbose "Seeded $LITELLM_CFG from repo template"
fi

config_set_yaml "$LITELLM_CFG" '.general_settings' '{}'
config_set_yaml "$LITELLM_CFG" '.general_settings.port' "${LITELLM_PORT:-4000}"
config_set_yaml "$LITELLM_CFG" '.litellm_settings.forward_client_headers_to_llm_api' 'true'
config_set_yaml "$LITELLM_CFG" '.litellm_settings.drop_params' 'true'
config_set_yaml "$LITELLM_CFG" '.litellm_settings.success_callback[0]' '"mlflow"'
config_set_yaml "$LITELLM_CFG" '.litellm_settings.mlflow_tracking_uri' "\"http://localhost:${MLFLOW_PORT}\""
config_set_yaml "$LITELLM_CFG" '.litellm_settings.mlflow_experiment_name' '"ai-usage"'

# ── 2. Provider model_list entries ────────────────────────────────────────────
ai_resolve_model_names
_QWEN="${AI_MODEL_DASHSCOPE_LATEST:-qwen3.6-plus}"
_KIMI="${AI_MODEL_KIMI_LATEST:-kimi-k2.6}"
_GLM="${AI_MODEL_Z_AI_LATEST:-glm-5.1}"
_MINIMAX="${AI_MODEL_MINIMAX_LATEST:-MiniMax-M2.7}"
_GEMINI="${AI_MODEL_GEMINI_LATEST:-gemini-2.5-flash}"
log_verbose "resolved models: qwen=$_QWEN kimi=$_KIMI glm=$_GLM minimax=$_MINIMAX gemini=$_GEMINI"

declare -A _LITELLM_PROVIDERS=(
	[qwen]="{\"model_name\":\"${_QWEN,,}\",\"litellm_params\":{\"model\":\"openai/${_QWEN}\",\"api_base\":\"https://token-plan.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1\",\"api_key\":\"os.environ/ALIBABA_PLAN_KEY\"}}"
	[kimi]="{\"model_name\":\"${_KIMI,,}\",\"litellm_params\":{\"model\":\"openai/${_KIMI}\",\"api_base\":\"https://api.moonshot.cn/v1\",\"api_key\":\"os.environ/MOONSHOT_API_KEY\"}}"
	[glm]="{\"model_name\":\"${_GLM,,}\",\"litellm_params\":{\"model\":\"openai/${_GLM}\",\"api_base\":\"https://api.z.ai/api/anthropic/v1/messages\",\"api_key\":\"os.environ/ZHIPUAI_API_KEY\"}}"
	[minimax]="{\"model_name\":\"${_MINIMAX,,}\",\"litellm_params\":{\"model\":\"openai/${_MINIMAX}\",\"api_base\":\"https://api.minimax.io/v1\",\"api_key\":\"os.environ/MINIMAX_API_KEY\"}}"
	[gemini]="{\"model_name\":\"${_GEMINI,,}\",\"litellm_params\":{\"model\":\"gemini/${_GEMINI}\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
	[claude]='{"model_name":"claude-sonnet-4-6","litellm_params":{"model":"anthropic/claude-sonnet-4-6","api_key":"os.environ/ANTHROPIC_API_KEY"}}'
	[codex]='{"model_name":"gpt-5.5","litellm_params":{"model":"openai/gpt-5.5","api_base":"http://localhost:8317","api_key":"os.environ/CLIPROXYAPI_KEY"}}'
	[ollama]='{"model_name":"ollama-local","litellm_params":{"model":"ollama/devstral","api_base":"http://localhost:11434"}}'
	[sambanova]='{"model_name":"deepseek-v3","litellm_params":{"model":"sambanova/DeepSeek-V3-0324","api_key":"os.environ/SAMBANOVA_API_KEY"}}'
)

IFS=',' read -ra _PROVIDER_LIST <<<"$PROVIDERS"
for _p in "${_PROVIDER_LIST[@]}"; do
	_p="${_p// /}"
	if [[ -n "${_LITELLM_PROVIDERS[$_p]:-}" ]]; then
		config_upsert_yaml "$LITELLM_CFG" .model_list model_name "${_LITELLM_PROVIDERS[$_p]}"
		log_verbose "litellm_config.yaml: upserted provider $_p"
	fi
done

_ROUTELLM_ENTRY='{"model_name":"routellm","litellm_params":{"model":"openai/router-mf-claude-sonnet-4-6-kimi-k2.6","api_base":"http://localhost:6060/v1","api_key":"dummy"}}'
config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_ROUTELLM_ENTRY"
log_verbose "litellm_config.yaml: upserted routellm"

ROUTELLM_CFG="$HOME/.config/routellm/config.yaml"
mkdir -p "$(dirname "$ROUTELLM_CFG")"
if [[ ! -f "$ROUTELLM_CFG" ]]; then
	cat >"$ROUTELLM_CFG" <<-'ROUTELLM_EOF'
		routers:
		  mf:
		    strong_model: http://localhost:4000/v1
		    weak_model: http://localhost:4000/v1
		    strong_model_name: claude-sonnet-4-6
		    weak_model_name: kimi-k2.6
		    threshold: 0.116
		server:
		  host: localhost
		  port: 6060
	ROUTELLM_EOF
	log_verbose "RouteLLM config written to $ROUTELLM_CFG"
fi

# ── 3. lls/* llama-server entries from LM Studio GGUF models ─────────────────
LLS_PRESETS="$HOME/.config/litellm/llama-presets.ini"
LLS_PORT="${LLS_PORT:-8081}"
LLS_CTX=100000
LMS_CACHE="$HOME/.cache/lm-studio/models"
mkdir -p "$(dirname "$LLS_PRESETS")"

if ! command -v lms >/dev/null 2>&1; then
	log_warning "lms CLI not found — skipping llama-server setup (install LM Studio)"
else
	_lms_json=$(lms ls --json 2>/dev/null | jq '[.[] | select(.type=="llm" and .format=="gguf")]')
	_lls_fallback_models=()
	_lls_first_model=""

	while IFS=$'\t' read -r model_key _ _ path; do
		_gguf_file=$(find "$LMS_CACHE" -name "*.gguf" -path "*${path}*" 2>/dev/null | head -1)
		[[ -z "$_gguf_file" ]] && {
			log_warning "lls: no GGUF for $model_key — skipping"
			continue
		}
		_gguf_basename=$(basename "$_gguf_file" .gguf)

		if ! grep -qF "[$_gguf_basename]" "$LLS_PRESETS" 2>/dev/null; then
			cat >>"$LLS_PRESETS" <<-EOF

				[$_gguf_basename]
				model = $_gguf_file
				ctx-size = $LLS_CTX
				flash-attn = on
				cache-type-k = q8_0
				cache-type-v = q8_0
			EOF
		fi

		_lls_name="lls/${model_key}"
		_entry='{"model_name":"'"$_lls_name"'","litellm_params":{"model":"openai/'"$_gguf_basename"'","api_base":"http://localhost:'"$LLS_PORT"'/v1","api_key":"none","extra_body":{"cache_prompt":true}}}'
		config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_entry"
		_lls_fallback_models+=("$_lls_name")
		[[ -z "$_lls_first_model" ]] && _lls_first_model="$_gguf_basename"
	done < <(echo "$_lms_json" | jq -r '.[] | [.modelKey, .selectedVariant, .quantization.name, .path] | @tsv')

	if [[ -n "$_lls_first_model" ]]; then
		_auto_entry='{"model_name":"lls/auto","litellm_params":{"model":"openai/'"$_lls_first_model"'","api_base":"http://localhost:'"$LLS_PORT"'/v1","api_key":"none","extra_body":{"cache_prompt":true}}}'
		config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_auto_entry"
	fi

	config_set_yaml "$LITELLM_CFG" '.router_settings.routing_strategy' '"simple-shuffle"'
	if [[ "$(yq '.router_settings.fallbacks' "$LITELLM_CFG")" == "null" ]] &&
		[[ ${#_lls_fallback_models[@]} -gt 0 ]]; then
		_fallback_json=$(printf '%s\n' "${_lls_fallback_models[@]}" | jq -R . | jq -sc '{"lls/auto": .}' | jq -c '[.]')
		yq -i '.router_settings.fallbacks = '"$_fallback_json" "$LITELLM_CFG"
	fi
fi
log_verbose "litellm_config.yaml written to $LITELLM_CFG"

# ── 4. ANTHROPIC_BASE_URL + ANTHROPIC_CUSTOM_HEADERS in shell configs ─────────
_LITELLM_URL="http://localhost:${LITELLM_PORT:-4000}"
for _shell_cfg in \
	"$HOME/.config/fish/conf.d/tne-ai.fish" \
	"$HOME/.zshrc" "$HOME/.zshrc.local" "$HOME/.bashrc.local"; do
	[[ -f "$_shell_cfg" ]] || continue
	grep -q "ANTHROPIC_BASE_URL" "$_shell_cfg" && {
		log_verbose "ANTHROPIC_BASE_URL already in $_shell_cfg"
		continue
	}
	# shellcheck disable=SC2016
	if [[ "$_shell_cfg" == *.fish ]]; then
		printf '\n# LiteLLM proxy — Claude Code Max plan passthrough\nset -gx ANTHROPIC_BASE_URL "%s"\nset -gx ANTHROPIC_CUSTOM_HEADERS "x-litellm-api-key: Bearer $LITELLM_MASTER_KEY"\n' "$_LITELLM_URL" >>"$_shell_cfg"
	else
		printf '\n# LiteLLM proxy — Claude Code Max plan passthrough\nexport ANTHROPIC_BASE_URL="%s"\nexport ANTHROPIC_CUSTOM_HEADERS="x-litellm-api-key: Bearer $LITELLM_MASTER_KEY"\n' "$_LITELLM_URL" >>"$_shell_cfg"
	fi
	log_verbose "ANTHROPIC_BASE_URL set in $_shell_cfg"
done

# ── 4b. Ensure PostgreSQL DB exists (needed for spend tracking + Prisma) ──────
# Idempotent: skip if DB already exists.
if command -v psql >/dev/null 2>&1; then
	_pg_timeout=15
	until pg_isready -q 2>/dev/null || [[ _pg_timeout -le 0 ]]; do
		brew services start postgresql@17 2>/dev/null || brew services start postgresql 2>/dev/null || true
		sleep 1
		((_pg_timeout--))
	done
	if pg_isready -q 2>/dev/null; then
		if psql -lqt 2>/dev/null | grep -q "^\s*${LITELLM_DB}\s*|"; then
			log_verbose "PostgreSQL DB '$LITELLM_DB' already exists"
		else
			if createdb "$LITELLM_DB" 2>/dev/null; then
				log_verbose "Created PostgreSQL DB '$LITELLM_DB'"
			else
				log_warning "createdb $LITELLM_DB failed — spend tracking will be disabled"
			fi
		fi
	else
		log_warning "PostgreSQL not running — skipping DB creation (spend tracking disabled)"
	fi
else
	log_warning "psql not found — skipping DB creation (install postgresql via brew)"
fi

# ── 5. Prisma generate + db push (stamped) ───────────────────────────────────
# WHY venv Python: litellm uses Prisma Client Python inside its pipx venv.
# Running system prisma writes to the wrong env — always use the venv's prisma.
# Step 5a: inject prisma into the litellm venv so python -m prisma is available.
if command -v litellm >/dev/null 2>&1; then
	if ! pipx list | grep -q "^package litellm" 2>/dev/null; then
		log_warning "litellm not in pipx — skipping prisma inject"
	elif ! pipx runpip litellm show prisma >/dev/null 2>&1; then
		log_verbose "injecting prisma into litellm venv"
		pipx inject litellm prisma
	else
		log_verbose "prisma already injected in litellm venv"
	fi
fi
if command -v litellm >/dev/null 2>&1; then
	_venv=$(pipx environment --value PIPX_LOCAL_VENVS 2>/dev/null)/litellm
	_schema=$(echo "$_venv"/lib/python*/site-packages/litellm/proxy/schema.prisma)
	if [[ -f "$_schema" ]]; then
		_schema_hash=$(md5 -q "$_schema" 2>/dev/null || md5sum "$_schema" 2>/dev/null | awk '{print $1}')
		if [[ "$(cat "$PRISMA_STAMP" 2>/dev/null)" != "$_schema_hash" ]]; then
			log_verbose "prisma generate (schema changed or first run)"
			PATH="$_venv/bin:$PATH" "$_venv/bin/python" -m prisma generate --schema "$_schema"
			DATABASE_URL="${DATABASE_URL:-postgresql://$USER@localhost/$LITELLM_DB}" \
				PATH="$_venv/bin:$PATH" "$_venv/bin/prisma" db push --schema "$_schema" --accept-data-loss
			mkdir -p "$(dirname "$PRISMA_STAMP")" && echo "$_schema_hash" >"$PRISMA_STAMP"
			log_verbose "Prisma stamp updated"
		else
			log_verbose "Prisma schema unchanged — skipping"
		fi
	else
		log_warning "Prisma schema not found — litellm may not be installed yet"
	fi
else
	log_warning "litellm not installed — skipping Prisma setup (run: make litellm-install)"
fi

# ── 5b. Write litellm-start.sh from api-keys.yaml (single source of truth) ──────
# r-coo92: op inject inline — op:// URIs live in versioned script, not on-disk env file.
API_KEYS_YAML="${API_KEYS_YAML:-${WS_DIR:-$HOME/ws}/git/src/lib/api-keys.yaml}"
LITELLM_START="${SCRIPT_DIR}/litellm-start.sh"
if [[ -f "$API_KEYS_YAML" ]] && command -v yq >/dev/null 2>&1; then
	_inject_block=$(yq 'to_entries | .[] | select(.value.litellm == true) |
		"export " + .key + "=\"op://" + (.value.op_vault // "DevOps") + "/" + .value.op_item + "/" + (.value.op_field // "api key") + "\""
		' "$API_KEYS_YAML" 2>/dev/null)
	_port="${LITELLM_PORT:-4000}"
	cat >"$LITELLM_START" <<-SCRIPT_EOF
		#!/usr/bin/env bash
		# litellm-start.sh — start LiteLLM with secrets from 1Password
		# Auto-generated by install-litellm.sh from api-keys.yaml — re-run to refresh.
		# r-coo92: op inject for non-interactive services; op:// URIs are pointers, not secrets.
		set -euo pipefail
		LITELLM_PORT="\${LITELLM_PORT:-$_port}"
		LITELLM_CFG="\${LITELLM_CFG:-\$HOME/.config/litellm/config.yaml}"
		LOG="\${TNE_LOG_DIR:-\$HOME/ws/logs}/litellm.log"
		mkdir -p "\$(dirname "\$LOG")"
		eval "\$(printf '%s\n' '$_inject_block' | op inject)"
		exec litellm --config "\$LITELLM_CFG" --port "\$LITELLM_PORT" --host 127.0.0.1 >>"\$LOG" 2>&1
	SCRIPT_EOF
	chmod +x "$LITELLM_START"
	log_verbose "Generated $LITELLM_START"
else
	log_warning "api-keys.yaml or yq not found — litellm-start.sh not updated"
fi

# ── 6. Write LaunchAgent plist ────────────────────────────────────────────────
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST="$PLIST_DIR/ai.tne.litellm.plist"
LITELLM_BIN="${LITELLM_BIN:-$(command -v litellm 2>/dev/null || echo "$HOME/.local/bin/litellm")}"
LOG_DIR="${TNE_LOG_DIR:-${WS_DIR:-$HOME/ws}/logs}"
mkdir -p "$PLIST_DIR" "$LOG_DIR"

if [[ ! -f "$PLIST" ]] || $FORCE; then
	cat >"$PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>KeepAlive</key><true/>
  <key>Label</key><string>ai.tne.litellm</string>
  <key>RunAtLoad</key><true/>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>/opt/homebrew/bin:$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin</string>
    <key>HOME</key><string>$HOME</string>
  </dict>
  <!-- r-coo92: secrets injected via op inject inside litellm-start.sh -->
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$LITELLM_START</string>
  </array>
  <key>StandardErrorPath</key><string>$LOG_DIR/litellm.log</string>
  <key>StandardOutPath</key><string>$LOG_DIR/litellm.log</string>
</dict>
</plist>
PLIST_EOF
	log_verbose "Wrote LaunchAgent plist: $PLIST"
else
	log_verbose "LaunchAgent plist already exists (use -f to force rewrite)"
fi

# ── 7. Load via launchctl ─────────────────────────────────────────────────────
if launchctl list ai.tne.litellm >/dev/null 2>&1; then
	log_verbose "ai.tne.litellm already loaded"
	if $FORCE; then
		launchctl unload "$PLIST" 2>/dev/null || true
		launchctl load "$PLIST"
		log_verbose "Reloaded ai.tne.litellm (force)"
	fi
else
	launchctl load "$PLIST"
	log_verbose "Loaded ai.tne.litellm — litellm starts now and on every login"
fi

# ── 8. Post-install verification ──────────────────────────────────────────────
log_verbose "install-litellm.sh: running post-install checks"
_ok=true
_check_service() {
	local name=$1 port=$2 url=${3:-}
	if [[ -n "$url" ]]; then
		if curl -sf "$url" >/dev/null 2>&1; then
			log_verbose "✅ $name :$port — healthy"
		else
			log_warning "❌ $name :$port — not responding at $url"
			_ok=false
		fi
	elif nc -z localhost "$port" 2>/dev/null; then
		log_verbose "✅ $name :$port — reachable"
	else
		log_warning "❌ $name :$port — not reachable"
		_ok=false
	fi
}

_check_service "litellm" "${LITELLM_PORT:-4000}" "http://localhost:${LITELLM_PORT:-4000}/health/readiness"
_check_service "mlflow" "${MLFLOW_PORT:-5001}" "http://localhost:${MLFLOW_PORT:-5001}/health"
_check_service "postgres" "${POSTGRES_PORT:-5432}"
_check_service "redis" "${REDIS_PORT:-6379}"
_check_service "temporal" "${TEMPORAL_PORT:-7233}"

# DB connectivity check (spend tracking)
if pg_isready -q 2>/dev/null; then
	if psql -lqt 2>/dev/null | grep -q "^\s*${LITELLM_DB}\s*|"; then
		log_verbose "✅ postgres DB '$LITELLM_DB' — exists (spend tracking enabled)"
	else
		log_warning "❌ postgres DB '$LITELLM_DB' — missing (spend tracking disabled)"
		_ok=false
	fi
fi

if $_ok; then
	log_verbose "install-litellm.sh: all checks passed"
else
	log_warning "install-litellm.sh: some services not ready — run 'make ai' to start missing services"
fi

log_verbose "install-litellm.sh complete — config: $LITELLM_CFG, service: ai.tne.litellm"
