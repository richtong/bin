#!/usr/bin/env bash
## nstvim: set noet ts=4 sw=4:
##
## install desktop AI tools like ChatGPT and Stability Diffusion
##
## https://www.digitaltrends.com/computing/how-to-run-stable-diffusion-on-your-mac/
#
## ##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"

CIVITAI_CLI_CONFIG_DIR="${CIVITAI_CLI_CONFIG_DIR:-"$HOME/.config/civit-cli-manager"}"
COMFYUI_USER_DIR="${COMFYUI_USER_DIR:-"$HOME/ComfyUI"}"
EXTRAS="${EXTRAS:-false}"
FORCE="${FORCE:-false}"

# AI observability stack settings
PROVIDERS="${PROVIDERS:-claude,codex,gemini,kimi,qwen,glm}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
GEMINI_SUB="${GEMINI_SUB:-false}"
TNE_REPO="${TNE_REPO:-${WS_DIR:-$HOME/ws}/git/src/sys/tne-plugins}"

SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvxf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs AI Tools including Ollama, Open WebUI
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
			           -x $(! $EXTRAS || echo "no ")extras like Comfy etc
			           -f $(! $FORCE || echo "no ")force update of JSON config files
		EOF
		exit 0
		;;
	d)
		# invert the variable when flag is set
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		# add the -v which works for many commands
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	x)
		EXTRAS="$($EXTRAS && echo false || echo true)"
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
# l
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh lib-ai.sh

log_verbose "disable AVG scanning and Spotlight indexing for AI dev session"
"$SCRIPT_DIR/sys-optimize.sh" optimize || log_warning "sys-optimize failed — continuing"

# https://lobehub.com/blog/5-ollama-web-ui-recommendation

PACKAGE+=(
	# huggingface-cli # hf.co download files use huggingface_hub instead
	# aider                   # https://openalternative.co/alternatives/cursor
	# charmbracelet/tap/crush # They tried to hijack opencode, do not use
	antigravity # XKCD #353 - fly with brew install antigravity
	# auto-claude             # moved to install-claude.sh
	# claude                  # moved to install-claude.sh
	# claude-code             # moved to install-claude.sh
	# claude-code-router      # moved to install-claude.sh
	# claude-code-templates   # redundant with plugin marketplace and superpowers plugin
	# claude-squad            # moved to install-claude.sh
	cliproxyapi                               # CLIProxyAPI — bridges codex/gemini CLI as OpenAI endpoint (:8080)
	codex                                     # openai cli tool
	raine/claude-code-proxy/claude-code-proxy # bridges kimi Coding Plan as Anthropic endpoint (:3457)
	# comfyui                 # ComfyUI - local audio/video
	# cursor                  # pair programming using VScode, takes over the $(code)
	ffmpeg        # needed by open-webui and whisper
	google-gemini # Desktop app
	gemini-cli    # gemini coder
	git-crypt     # at-rest encryption for PII data stores (r-cdao1 Principle IX)
	llama.cpp     # underlying server to ollama
	# llm                     # Simon Willison llm system
	logrotate             # rotate ~/ws/logs/sidecar-*.log (LiteLLM DEBUG fills disk fast)
	loom                  # screen and demo recording (GUI, macOS/Windows)
	asciinema             # TUI/terminal session recording → shareable player
	charmbracelet/tap/vhs # TUI→GIF/MP4 from a .tape script (CI-friendly)
	ollama                # ollama replacing with llama.cpp or mlx
	microsoft-edge        # browser has ai features in it
	google-chrome         # has google ai features in it
	googleworkspace-cli   # gws — Gmail, Drive, Calendar CLI for AI agent skills (cio21)
	mostlygeek/llama-swap # dynamic swap llama.cpp
	opencode              # opencode not to be confused with charm
	# raycast                 # spotlight super charged -- free till Aug 2026
	# tabbyml/tabby/tabby     # tabby serve --device metal --model StarCoder-1B
	# pearai                  # powered by Roo Code auto routing by Y-Cominator
	# tika                    # Apache tika content extractor command line
	# void                    # ai coder
	# warp                    # ai-based shell
	yt-dlp    # Youtube Subtitles downloader
	bats-core # Bash Automated Testing System — shell script unit tests (r-cco91-shell-testing)
	# zed                     # yet another ai editor

)

if $EXTRAS; then
	PACKAGE+=(
		db-browser-for-sqlite # Edit the open-webui webui.db
		ngrok                 # local ssh gateway for open-webui
		parquet-cli           # command line opening parquet data files
		coder/coder/coder

	)

fi

# https://stackoverflow.com/questions/34286515/how-to-install-visual-studio-code-extensions-from-command-line
VSCODE+=(
	# amazonwebservices.amazon-q-vscode   # Amazon Q AI Coder
	# asvetliakov.vscodaterial-icon-theme # pretty icon  # no longer avialable
	continue.continue          # continue.dev ai coder
	eamodio.gitlens            # supercharge gito
	formulahendry.code-runner  # run C, and other langauages
	lee2py.aider-composer      # connects to aider
	mintlify.document          # documentation writer
	nicepkg.aide-pro           # another aider tool
	rooveterinaryinc.roo-cline # Roo Code

)

package_install "${PACKAGE[@]}"
log_verbose "packages installed"

# no longer needed
# log_verbose "Claude does not autoupdate"
# claude config set -g autoUpdates false

command -v llm >/dev/null 2>&1 && llm install "${LLM_PLUGIN[@]}" || log_verbose "llm not installed -- skipping llm plugins"

code_install "${VSCODE[@]}"

echo "util_os=$(util_os)"

log_verbose "To install perplexity comet, you must login and manually download"

if in_os mac; then
	log_verbose "Mac installs"

	PACKAGE+=(
		# openclaw     # moved to install-openclaw.sh
		# openclaw-cli # moved to install-openclaw.sh
		qwen-code #  claude with qwen backend
		# appflowy        # project manager based on ai (don't ever use)
		# fig - command completion and dotfile manager (bought by Amazon and closed)
		# gpt4all - lm-studio local runner (lm-studio now does this as well nicer us)
		# jan             # grafical front-end for llama.cpp (deprecate for ollama)
		# lm-studio       # lm-studio -  run different LLMs from Hugging Face locally (deprecated)
		# macgpt - ChatGPT in menubar (pretty useless, deprecated)
		# ollamac # ollamac is a mac app crashes on startup deprecated
		# poe - a chatbot aggregator by Quora, allows multiple chats (not using)
		# shell-gpt - cli including running shell commands (never use deprecated)
		# vincelwt-chatgpt - ChatGPT in menubar (not using)
	)

	# Grafana Alloy — OTel collector for Gemini CLI Google One subscription path
	# Only needed when routing Gemini via OAuth plan (not API key); set GEMINI_SUB=true to install
	GEMINI_SUB="${GEMINI_SUB:-false}"
	# LiteLLM sidecar deps — postgres for spend tracking, redis for caching
	# temporal CLI — required for tne-engine workflow orchestration (r-cto-dev129)
	PACKAGE+=(
		postgresql@17 # LiteLLM spend logs + budget guardrails
		redis         # LiteLLM response cache (TTL 3600s)
		temporal      # Temporal CLI — tne-engine workflow orchestration (r-cto-dev129)
	)

	if [[ "$GEMINI_SUB" == "true" ]]; then
		PACKAGE+=(grafana/grafana/alloy) # native OTel collector (no Docker); port 4318 OTLP + 12345 UI
		brew_install grafana/grafana/alloy
		log_verbose "Grafana Alloy installed — configure alloy-config.alloy for Gemini OTel pipeline"
	fi

	if $EXTRAS; then
		PACKAGE+=(
			# ollama-app          # Mac app version of ollama cli does not ollama restarts
			codeedit        # Mac only code editor
			cody            # Enterprise ai code assistant
			diffusionbee    # diffusionbee - Stability diffusion on Mac
			block-goose-cli # goose runtime
			block-goose     # goose apps
			mochi-diffusion # mochi-diffusion - Stability diffusion on Mac (haven't used)
			pearai          # powered by Roo Code auto routing by Y-Combinator

		)
	fi
	brew_install "${PACKAGE[@]}"

	# ── logrotate config + service ──────────────────────────────────────────────
	# Pairs with lib include.ai.mk LITELLM_LOG=DEBUG. brew-installed logrotate
	# reads /opt/homebrew/etc/logrotate.conf which includes /opt/homebrew/etc/logrotate.d/.
	# Drop our LiteLLM config there, then enable the brew service (idempotent).
	if command -v logrotate >/dev/null 2>&1; then
		LOGROTATE_DIR="$(brew --prefix)/etc/logrotate.d"
		mkdir -p "$LOGROTATE_DIR"
		cat >"$LOGROTATE_DIR/litellm.conf" <<EOF
# LiteLLM sidecar log — rotates when 50MB, keeps 5, copytruncate so the
# running LiteLLM process keeps writing without needing SIGHUP.
$HOME/ws/logs/sidecar-4000.log {
    size 50M
    rotate 5
    copytruncate
    compress
    delaycompress
    missingok
    notifempty
    su $USER staff
}
EOF
		brew services start logrotate >/dev/null 2>&1 ||
			log_warning "brew services start logrotate failed — run manually"
	fi

	log_verbose "current lm-studio bug magic file needed"
	touch "$HOME/.lmstudio/.internal/http-server-config.json"

	MAS+=(
		6738511300 # Microsoft Copilot
	)

	mas_install "${MAS[@]}"

	PYTHON_PACKAGE+=(
		# open-webui  ## deprecating use of open-webui/ollama, use lm-studio instead
		# civitai-models-manager # download image generation models use comfy instead
		"crawl4ai[all]"        # crwl https://tongfamily.com --deep-crawl bfs --max-pages 10
		"huggingface_hub[cli]" # download huggingface models
		kimi-cli               # Moonshot AI Kimi Code CLI agent (command: kimi)
		"litellm[proxy]"       # litellm proxy: cost routing, caching, fallback chains
		"routellm[serve]"      # RouteLLM: learned router (query difficulty → model selection)
		mlflow                 # MLflow tracking server — AI CLI token usage dashboard (:5001)
		mcpo                   # openAPI/swagger interface to mcp servers using claude-desktop.json
		"mcp[cli]"             # cli for mcp for managing claude-desktop.json (not for roo code)
		mlx                    # Apple silicon optimized LMM
		mlx_lm                 # mlx_lm.server to serve mlx
		open-interpreter       # let's LLMs run code locally
		"docling-serve[ui]"    # docling
		kaggle                 # download kaggle data make sure
		# temporalio: in engine/pyproject.toml, installed via uv sync (not pipx)
	)

	# tne-engine-worker: write wrapper script directly (r-cto-dev129)
	# The brew formula writes this exact script; we skip brew to avoid the
	# HTTPS clone of tne-plugins that fails without GitHub credentials.
	_worker_bin="$(brew --prefix)/bin/tne-engine-worker"
	if [[ ! -x "$_worker_bin" ]]; then
		mkdir -p "$(brew --prefix)/bin"
		cat > "$_worker_bin" <<'WORKER_EOF'
#!/bin/bash
ENGINE_DIR="${TNE_ENGINE_DIR:-$HOME/.claude/plugins/marketplaces/tne-plugins/plugins/tne/engine}"
if [[ ! -f "$ENGINE_DIR/pyproject.toml" ]]; then
  echo "tne-engine not found at $ENGINE_DIR" >&2
  echo "Run: /marketplace -> tne-plugins -> Install" >&2
  exit 1
fi
export TNE_ENGINE_ALLOWED=1
cd "$(dirname "$ENGINE_DIR")" || exit 1
exec uv run --project engine python -m engine.temporal_worker "$@"
WORKER_EOF
		chmod 0755 "$_worker_bin"
		log_verbose "tne-engine-worker wrapper installed to $_worker_bin"
	fi

	PYTHON_PACKAGE+=(

	)

	# tne-engine-worker: write wrapper script directly (r-cto-dev129)
	# The brew formula writes this exact script; we skip brew to avoid the
	# HTTPS clone of tne-plugins that fails without GitHub credentials.
	_worker_bin="$(brew --prefix)/bin/tne-engine-worker"
	if [[ ! -x "$_worker_bin" ]]; then
		mkdir -p "$(brew --prefix)/bin"
		cat > "$_worker_bin" <<'WORKER_EOF'
#!/bin/bash
ENGINE_DIR="${TNE_ENGINE_DIR:-$HOME/.claude/plugins/marketplaces/tne-plugins/plugins/tne/engine}"
if [[ ! -f "$ENGINE_DIR/pyproject.toml" ]]; then
  echo "tne-engine not found at $ENGINE_DIR" >&2
  echo "Run: /marketplace -> tne-plugins -> Install" >&2
  exit 1
fi
export TNE_ENGINE_ALLOWED=1
cd "$(dirname "$ENGINE_DIR")" || exit 1
exec uv run --project engine python -m engine.temporal_worker "$@"
WORKER_EOF
		chmod 0755 "$_worker_bin"
		log_verbose "tne-engine-worker wrapper installed to $_worker_bin"
	fi

	PYTHON_PACKAGE+=(
		# cio ExternalSystem adapter SDKs (cio21-27 skills — r-cio91 domain)
		# cio23-github-adapter: uses gh CLI (already installed) — no PyGithub needed
		tweepy    # cio25-x-twitter-adapter: X/Twitter API v2 stream + search
		atproto   # cio27-bluesky-adapter: AT Protocol / Bluesky SDK
		py-trello # cio24-trello-adapter: Trello cards/boards management
		# linkedin-api         # cio26-linkedin-adapter: uses direct HTTP (requests), no extra SDK
		# google-api-python-client already installed via google-cloud-aiplatform

	)

	NODE_PACKAGE+=(
		@receptron/graphai_cli # graphAI command line interpreter
		# @anthropic-ai/claude-code        # command line ai -- use brew instead
		# @musistudio/claude-code-router   # moved to install-claude.sh
		# @dashscope-js/claude-code-config # moved to install-claude.sh
		ccusage            # AI CLI token usage parser — Claude Code + Codex log aggregator
		playwright         # browser automation (web; built-in video recording for demos)
		"@nut-tree/nut-js" # cross-platform desktop automation CLI (macOS/Linux/Windows)
		pptxgenjs          # Claude Code pptx skill uses this to generate PowerPoint decks
		mulmocast          # graphAI based multimedia presentation, podcast and video tool
		@google/gemini-cli # adding the gemini-cli
		# @googleworkspace/cli # moved to BREW_PACKAGE — brew install googleworkspace-cli
	)

	DMG_PACKAGE+=(
		https://dl.wisprflow.ai/mac-apple/latest                        # wisprflow voic app
		https://go.granola.so/download                                  # note taker
		https://persistent.oaistatic.com/atlas/public/ChatGPT_Atlas.dmg # ChatGPT Atlas browser
	)

	# https://github.com/microsoft/amplifier
	UVX_PACKAGE+=(
		git+https://github.com/microsoft/amplifier                # Microsoft agent tool
		git+https://github.com/microsoft/amplifier-app-log-viewer # debug tool

	)

fi

# guard: UVX_PACKAGE only populated inside "if in_os mac", unset on non-Mac
# ${arr[@]+"${arr[@]}"} avoids "unbound variable" error under set -u
for package in "${UVX_PACKAGE[@]+"${UVX_PACKAGE[@]}"}"; do
	uv tool install "$package"
done

if command -v amplifier >/dev/null; then
	log_verbose "Install amplifer"
	amplifier provider use anthropic --model claude-opus-4-5
fi

# guard: NODE_PACKAGE only populated inside "if in_os mac", unset on non-Mac
for package in "${NODE_PACKAGE[@]+"${NODE_PACKAGE[@]}"}"; do
	log_verbose "npm_install $package"
	npm_install -g "$package"
done

# Install Playwright browser binaries (chromium) for CLI screenshot/visual evaluation
# Skills use: npx playwright screenshot --browser chromium --full-page <url> <out.png>
# Playwright also records demo videos natively: use { video: 'on' } in config → WebM output
log_verbose "playwright install chromium"
playwright install chromium 2>/dev/null || true

# nut.js — cross-platform desktop automation (screenshot, mouse, keyboard, window mgmt)
# Portable replacement for computer-use MCP (macOS+Windows only) — works on Linux too
# Native deps: macOS needs Xcode CLT; Linux needs libxtst-dev libpng++-dev
# Usage: npx @nut-tree/nut-js (or import in Node scripts for desktop automation/demos)
log_verbose "nut.js native deps check"
if in_os mac; then
	xcode-select -p &>/dev/null || xcode-select --install 2>/dev/null || true
elif in_os linux; then
	log_verbose "nut.js on Linux requires: sudo apt-get install -y libxtst-dev libpng++-dev"
fi

log_verbose "claude-code-router install moved to install-claude.sh"

# No longer required I think
# "open-interpreter[local]"
# "open-interpreter[os]"

declare -A PYTHON_PACKAGE_FLAG+=(
	# ["open-webui"]="-p 3.12" # include the required python version
)

# guard: PYTHON_PACKAGE only populated inside "if in_os mac", unset on non-Mac
for package in "${PYTHON_PACKAGE[@]+"${PYTHON_PACKAGE[@]}"}"; do
	log_verbose "pipx_install ${PYTHON_PACKAGE_FLAG[$package]:-} $package"
	# shellcheck disable=SC2086
	pipx_install ${PYTHON_PACKAGE_FLAG[$package]:-} "$package"
done

# mlflow is installed standalone (above) AND injected into the litellm venv so
# litellm's success_callback: mlflow can import it at runtime without a ModuleNotFoundError.
if pipx list | grep -q "^package litellm"; then
	log_verbose "pipx inject litellm mlflow — makes mlflow importable inside litellm venv"
	pipx inject litellm mlflow
fi

# guard: DMG_PACKAGE only populated inside "if in_os mac", unset on non-Mac
for download in "${DMG_PACKAGE[@]+"${DMG_PACKAGE[@]}"}"; do
	log_verbose "download_url_open $download"
	download_url_open "$download"
done

if $EXTRAS; then
	# https://docs.crawl4ai.com
	crawl4ai-setup
	crawl4ai-download-models
	crawl4ai-doctor
	log_verbose "yml: crwl https://tongfamily.com -C crawler.yml -f filter_bm25.yml"
	log_verbose "     -e extract_[css|llm].yaml -s css_schema.json -o md-fit"
	log_verbose "api tokens in $HOME/.crawl4ai/global.yml"
	log_verbose "use ollama/llama3.2:1b in crwl https://tne.ai -q summarize"
	log_verbose "crwl"

	log_verbose "Kaggle requires a kaggle.json downloaded from kaggle.com to ~/.kaggle"

fi
#
# Usage: download_url_open url [[[file] [download_directory]] [destination_directory]]

log_verbose "install current shell completion"
open-webui --install-completion

if ! config_mark "$(config_profile_interactive)"; then
	config_add "$(config_profile_interactive)" <<-EOF
		if command -v open-webui > /dev/null; then open-webui --install-completion >/dev/null; fi
	EOF
fi

if ! config_mark "$(config_profile_nonexportable_zsh)"; then
	config_add "$(config_profile_nonexportable_zsh)" <<-"EOF"
		# Auto-Warpify -- only send hook when actually inside Warp.
		# Without TERM_PROGRAM check this fires in iTerm2/Terminal too,
		# causing p10k instant prompt warning (DCS escape sequence on stdout).
		[[ -e /Applications/Warp.app ]] && [[ "$TERM_PROGRAM" == "WarpTerminal" ]] && [[ "$-" == *i* ]] && printf 'P$f{"hook": "SourcedRcFileForWarp", "value": { "shell": "zsh", "uname": "Darwin" }}'
	EOF
fi

if $EXTRAS; then
	# https://comfyorg.notion.site/ComfyUI-Desktop-User-Guide-1146d73d365080a49058e8d629772f0a#1486d73d3650800089f3fca8e5c94203
	# replaced by brewinstall
	# log_verbose "Install Alpha version of ComfyUI Desktop"
	# download_url_open "https://download.comfy.org/mac/dmg/arm64"

	log_verbose "find open-interpreter models at https://docs.litellm.ai/docs/providers/"
	log_verbose "gemini-pro o1-mini claude-3-5-sonnet"

# not needed use the comfyui installer
# mkdir -p "$CIVITAI_CLI_CONFIG_DIR"
# if ! config_mark "$CIVITAI_CLI_CONFIG_DIR/.env"; then
# 	log_verbose "installing CivitAI cli"
# 	config_add "$CIVITAI_CLI_CONFIG_DIR/.env" <<-EOF
# 		# CIVITAI_TOKEN do a 1Password item get in .bash_profile
# 		MODELS_DIR="$COMFYUI_USER_DIR/models"
# 		OLLAMA_API_BASE=http://localhost:11434
# 		# OLLAMA_API_BASE=http://host.docker.internal:11434
# 		CIVITAI_BASE_URL=https://civitai.com
# 	EOF
# fi

# not needed with the brew installation
# log_verbose "install Jar for open-webui"
# TIKA_VERSION="${TIKA_VERSION:-2.9.2}"
# TIKA_JAR_FILE="${TIKA_JAR_FILE:-tika-server-standard-$TIKA_VERSION.jar}"
# TIKA_JAR_URL+=(
# 	"https://dlcdn.apache.org/tika/$TIKA_VERSION/$TIKA_JAR_FILE"
# )
# TIKA_JAR_DIR="${TIKA_JAR_DIR:-$HOME/jar}"
# TIKA_JAR_PATH="${TIKA_JAR_PATH:-$TIKA_JAR_DIR/$TIKA_JAR_FILE}"
# # usage: download_url url [dest_file [dest_dir [md5 [sha256]]]]
# for url in "${TIKA_JAR_URL[@]}"; do
# 	download_url "$url" "$TIKA_JAR_PATH" "$TIKA_JAR_DIR"
# done
fi

log_verbose "tne.ai Orion settings"
if ! config_mark "$WS_DIR/git/src/.envrc"; then
	config_add "$WS_DIR/git/src/.envrc" <<-'ENVRC'
		          cat <<'EOF' | op inject

		              [[ -v AWS_ACCESS_KEY_ID ]] || export AWS_ACCESS_KEY_ID="op://<vault>/AWS Access Key/access key id"
		              # for open-webui and comfyui integration and tne ui
		              [[ -v COMFYUI_BASE_URL ]] || COMFYUI_BASE_URL="https://localhost:8188"
		              [[ -v GOOGLE_DRIVE_API_KEY ]] || export "GOOGLE_DRIVE_API_KEY"="op://<vault>/Google Drive and Picker API Key Dev/api key"
		              [[ -v GOOGLE_DRIVE_CLIENT_ID ]] || export "GOOGLE_DRIVE_CLIENT_ID"="op://<vault>/Google OAuth Client ID Dev/client id"
		              # For tne.ai orion
		              [[ -v VITE_AWS_KEY ]] || export VITE_AWS_KEY="$AWS_ACCESS_KEY_ID"
		              [[ -v VITE_AWS_SECRET ]] || export VITE_AWS_SECRET="$AWS_SECRET_ACCESS_KEY"
		              [[ -v VITE_OPEN_API_KEY ]] || export VITE_OPEN_API_KEY="$OPENAI_API_KEY"
		              [[ -v VITE_ENDPOINT ]] || export VITE_ENDPOINT="https://wahook.dev.tne.ai"
		              [[ -v WEBUI_SECRET_KEY ]] || export WEBUI_SECRET_KEY="op://<vault>/Open WebUI Secret Key Dev/secret key"
		              [[ -v MODEL_API_KEY ]] || export MODEL_API_KEY="op://<vault>/Open WebUI API Key Dev/api key"
		              [[ -v JUPYTERLAB_TOKEN ]] || export JUPYTERLAB_TOKEN="op://<vault>/JupyterLab Local Token Dev/token"
		              # for ./src/app
		              [[ -v VITE_DB_HOST ]] || export VITE_DB_HOST="op://<vault>/Supabase App-Whiskey/VITE_DB_HOST"
		              [[ -v VITE_DB_NAME ]] || export VITE_DB_NAME="op://<vault>/Supabase App-Whiskey/VITE_DB_NAME"
		              [[ -v VITE_DB_USER ]] || export VITE_DB_USER="op://<vault>/Supabase App-Whiskey/VITE_DB_USER"
		              [[ -v VITE_DB_PASSWORD ]] || export VITE_DB_PASSWORD="op://<vault>/Supabase App-Whiskey/password"
		              [[ -v VITE_DB_PORT ]] || export VITE_DB_PORT="op://<vault>/Supabase App-Whiskey/VITE_DB_PORT"
		              [[ -v VITE_DB_SSL ]] || export VITE_DB_SSL="op://<vault>/Supabase App-Whiskey/VITE_DB_SSL"
		              [[ -v VITE_PORT ]] || export VITE_PORT="6573"
		              [[ -v MODEL_API_URL ]] || export MODEL_API_URL="http://localhost:8081/api/chat/completions"
		              # open code
		              [[ -v LOCAL_ENDPOINT ]] || export LOCAL_ENDPOINT="http://localhost:11434"
		              # for mulmo;cast
		              [[ -v DEFAULT_OPENAI_IMAGE_MODEL ]] || export DEFAULT_OPENAI_IMAGE_MODEL="gpt-image-1"
		              [[ -v GOOGLE_PROJECT_ID ]] || export GOOGLE_PROJECT_ID="op://<vault>/Google Project ID Dev/project id"

		          EOF
		# MLflow: HTTP when server is running, SQLite fallback (same DB) when not
		if nc -z localhost 5001 2>/dev/null; then
		    [[ -v MLFLOW_TRACKING_URI ]] || export MLFLOW_TRACKING_URI="http://localhost:5001"
		else
		    [[ -v MLFLOW_TRACKING_URI ]] || export MLFLOW_TRACKING_URI="sqlite:///${WS_DIR:-\$HOME/ws}/db/mlflow.db"
		fi
	ENVRC
fi

if ! config_mark "$(config_profile)"; then
	config_add "$(config_profile)" <<-'EOF'
		# claude-mem context injection settings — keep at 0/false to suppress auto-injection
		[[ -v CLAUDE_MEM_CONTEXT_OBSERVATIONS ]] || export CLAUDE_MEM_CONTEXT_OBSERVATIONS="0"
		[[ -v CLAUDE_MEM_CONTEXT_FULL_COUNT ]] || export CLAUDE_MEM_CONTEXT_FULL_COUNT="0"
		[[ -v CLAUDE_MEM_CONTEXT_SESSION_COUNT ]] || export CLAUDE_MEM_CONTEXT_SESSION_COUNT="0"
		[[ -v CLAUDE_MEM_CONTEXT_SHOW_LAST_SUMMARY ]] || export CLAUDE_MEM_CONTEXT_SHOW_LAST_SUMMARY="false"
	EOF
fi

log_verbose "OpenClaw setup moved to install-openclaw.sh"
# openclaw onboard moved to install-openclaw.sh

log_verbose "Claude code router config moved to install-claude.sh"

# ── AI Observability + Routing: generate litellm_config.yaml ─────────────────
# LiteLLM replaces CCR as the unified proxy for all AI coding plans.
# Claude Code points to LiteLLM via ANTHROPIC_BASE_URL=http://localhost:4000.
#
# ALWAYS USE CODING PLANS — never raw API keys for primary workload.
# Coding plans give flat-rate monthly quotas; API keys bill per token.
# Priority order (best value first):
#
#   # | Provider     | Plan                    | Price/mo | Req/5hr | Top Model          | Compatible Tools           | Notes
#   --|--------------|-------------------------|----------|---------|--------------------|----------------------------|--------------------------------
#   1 | Qwen         | Alibaba Model Studio Pro| $50      | 6,000   | qwen3.6-plus       | Claude Code, Cursor, Cline | Anthropic-compat URL; Lite $10 discontinued
#   2 | Kimi         | Kimi Code               | $19      | 1,200   | kimi-k2.6          | Claude Code, Kimi CLI      | Anthropic-protocol native; platform.kimi.ai
#   3 | GLM / Z.ai   | GLM Coding Plan         | $10      | 300     | glm-5.1            | Claude Code, 10+ tools     | Anthropic-protocol native; z.ai
#   4 | MiniMax      | MiniMax Token Plan      | $10      | 100     | MiniMax-M2.7       | Claude Code, Cursor        | OpenAI-compat
#   5 | Volcengine   | Doubao Pro (Ark)        | ~$28     | 6,000   | Doubao-Seed-2.0    | Claude Code, Cline         | Multi-model: Kimi/GLM/MiniMax included
#   6 | Tencent      | Tencent Cloud Pro       | ~$28     | 6,000   | HY 2.0             | Claude Code, Cursor        | Multi-model bundle
#   7 | Gemini       | Google AI Pro           | $20      | —       | gemini-2.5-flash   | Claude Code, Gemini CLI    | API key or OAuth
#   8 | Claude       | Claude Max              | $100     | —       | claude-sonnet-4-6  | Claude Code (native)       | OAuth passthrough via LiteLLM
#   9 | Codex (OAI)  | ChatGPT Pro + CLIProxy  | $200     | —       | gpt-5.5            | Claude Code via CLIProxyAPI| CLIProxyAPI wraps codex CLI as OpenAI endpoint
#  10 | LM Studio    | local                   | free     | —       | any GGUF           | Claude Code                | Offline fallback; localhost:1234
#  11 | Ollama       | local                   | free     | —       | devstral           | Claude Code                | Offline fallback; localhost:11434
#
# Qwen Coding Plan API base (Anthropic-compatible):
#   https://coding-intl.dashscope.aliyuncs.com/apps/anthropic
#   API key format: sk-sp-xxxxx  (plan-specific key from Model Studio)
#
# CLIProxyAPI wraps the Codex/Gemini CLIs as an OpenAI-compatible API endpoint:
#   https://github.com/router-for-me/CLIProxyAPI  (runs at localhost:8317)
#
log_verbose "Generating litellm_config.yaml at $TNE_REPO"
if [[ -d "$TNE_REPO" ]] && command -v yq >/dev/null 2>&1; then
	# Install to XDG standard location; keep repo copy as template
	mkdir -p "$HOME/.config/litellm"
	LITELLM_CFG="$HOME/.config/litellm/config.yaml"
	# Seed from repo template if not yet present
	if [[ ! -f "$LITELLM_CFG" && -f "$TNE_REPO/litellm_config.yaml" ]]; then
		cp "$TNE_REPO/litellm_config.yaml" "$LITELLM_CFG"
		log_verbose "Seeded $LITELLM_CFG from repo template"
	fi

	# general_settings — no master_key for local single-user use.
	# master_key requires Prisma DB initialization (DATABASE_URL env var + litellm db migrate).
	# Without it, LiteLLM returns 400 "No connected db" on every request.
	# To add auth later: set DATABASE_URL, run `litellm --db_url ... --config ...` once, then
	# add master_key back. For now, local proxy is unauthenticated (safe for localhost-only).
	config_set_yaml "$LITELLM_CFG" '.general_settings' '{}'
	config_set_yaml "$LITELLM_CFG" '.general_settings.port' "${LITELLM_PORT:-4000}"
	config_set_yaml "$LITELLM_CFG" '.litellm_settings.forward_client_headers_to_llm_api' 'true'
	config_set_yaml "$LITELLM_CFG" '.litellm_settings.drop_params' 'true'

	# MLflow observability callback
	config_set_yaml "$LITELLM_CFG" '.litellm_settings.success_callback[0]' '"mlflow"'
	config_set_yaml "$LITELLM_CFG" '.litellm_settings.mlflow_tracking_uri' "\"http://localhost:${MLFLOW_PORT}\""
	config_set_yaml "$LITELLM_CFG" '.litellm_settings.mlflow_experiment_name' '"ai-usage"'

	# Provider model_list entries — keyed by PROVIDERS list token
	# Priority: qwen > kimi > glm > minimax > gemini > claude > codex > lmstudio > ollama
	# Always prefer coding-plan API keys/URLs over raw PAYG API keys.
	# qwen:   Alibaba Model Studio Coding Plan Pro ($50/mo) — Anthropic-compat URL
	# kimi:   Kimi Code plan ($19/mo) — Anthropic-protocol native
	# glm:    GLM Coding Plan ($10/mo, z.ai) — Anthropic-protocol native
	# minimax: MiniMax Token Plan ($10/mo) — OpenAI-compat
	# gemini: Google AI Pro ($20/mo) — API key or OAuth
	# claude: Claude Max ($100/mo) — OAuth forwarded from client via LiteLLM
	# codex:  CLIProxyAPI wrapping codex CLI at localhost:3100 (ChatGPT Pro $200/mo)

	# Resolve latest model names from provider APIs (7-day cache at ~/.cache/tne/model-ids.yaml)
	ai_resolve_model_names
	_QWEN="${AI_MODEL_DASHSCOPE_LATEST:-qwen3.6-plus}"
	_KIMI="${AI_MODEL_KIMI_LATEST:-kimi-k2.6}"
	_GLM="${AI_MODEL_Z_AI_LATEST:-glm-5.1}"
	_MINIMAX="${AI_MODEL_MINIMAX_LATEST:-MiniMax-M2.7}"
	_GEMINI="${AI_MODEL_GEMINI_LATEST:-gemini-2.5-flash}"
	log_verbose "resolved models: qwen=$_QWEN kimi=$_KIMI glm=$_GLM minimax=$_MINIMAX gemini=$_GEMINI"

	declare -A _LITELLM_PROVIDERS=(
		[qwen]="{\"model_name\":\"${_QWEN,,}\",\"litellm_params\":{\"model\":\"openai/${_QWEN}\",\"api_base\":\"https://coding-intl.dashscope.aliyuncs.com/apps/anthropic\",\"api_key\":\"os.environ/QWEN_CODING_API_KEY\"}}"
		[kimi]="{\"model_name\":\"${_KIMI,,}\",\"litellm_params\":{\"model\":\"openai/${_KIMI}\",\"api_base\":\"https://api.moonshot.cn/v1\",\"api_key\":\"os.environ/MOONSHOT_API_KEY\"}}"
		[glm]="{\"model_name\":\"${_GLM,,}\",\"litellm_params\":{\"model\":\"openai/${_GLM}\",\"api_base\":\"https://api.z.ai/api/anthropic/v1/messages\",\"api_key\":\"os.environ/ZHIPUAI_API_KEY\"}}"
		[minimax]="{\"model_name\":\"${_MINIMAX,,}\",\"litellm_params\":{\"model\":\"openai/${_MINIMAX}\",\"api_base\":\"https://api.minimax.io/v1\",\"api_key\":\"os.environ/MINIMAX_API_KEY\"}}"
		[gemini]="{\"model_name\":\"${_GEMINI,,}\",\"litellm_params\":{\"model\":\"gemini/${_GEMINI}\",\"api_key\":\"os.environ/GEMINI_API_KEY\"}}"
		[claude]='{"model_name":"claude-sonnet-4-6","litellm_params":{"model":"anthropic/claude-sonnet-4-6","api_key":"os.environ/ANTHROPIC_API_KEY"}}'
		[codex]='{"model_name":"gpt-5.5","litellm_params":{"model":"openai/gpt-5.5","api_base":"http://localhost:8317","api_key":"os.environ/CLIPROXYAPI_KEY"}}'
		[lmstudio]='{"model_name":"lms-local","litellm_params":{"model":"openai/local","api_base":"http://localhost:1234/v1","api_key":"os.environ/LM_STUDIO_API_TOKEN"}}'
		[ollama]='{"model_name":"ollama-local","litellm_params":{"model":"ollama/devstral","api_base":"http://localhost:11434"}}'
	)

	IFS=',' read -ra _PROVIDER_LIST <<<"$PROVIDERS"
	for _p in "${_PROVIDER_LIST[@]}"; do
		_p="${_p// /}" # trim whitespace
		if [[ -n "${_LITELLM_PROVIDERS[$_p]:-}" ]]; then
			config_upsert_yaml "$LITELLM_CFG" .model_list model_name "${_LITELLM_PROVIDERS[$_p]}"
			log_verbose "litellm_config.yaml: upserted provider $_p"
		fi
	done

	# ── RouteLLM config — learned difficulty router ──────────────────────────
	# RouteLLM classifies prompt difficulty and routes to weak/strong model.
	# Runs as a separate OpenAI-compatible server on :6060.
	# Add 'routellm' to PROVIDERS list to include it in the model_list.
	# Start: python -m routellm.server --config ~/.config/routellm/config.yaml --port 6060
	ROUTELLM_CFG="$HOME/.config/routellm/config.yaml"
	mkdir -p "$(dirname "$ROUTELLM_CFG")"
	if [[ ! -f "$ROUTELLM_CFG" ]]; then
		cat >"$ROUTELLM_CFG" <<-'ROUTELLM_EOF'
			# RouteLLM config — learned difficulty-based router
			# Docs: https://github.com/lm-sys/RouteLLM
			# Start: python -m routellm.server --config ~/.config/routellm/config.yaml --port 6060
			#
			# Integration with LiteLLM:
			#   Add to litellm config.yaml model_list:
			#     - model_name: routellm
			#       litellm_params:
			#         model: openai/router-mf-strong-weak
			#         api_base: http://localhost:6060/v1
			#         api_key: dummy
			#   Then: claude.sh -c routellm
			#
			# Router model format: router-<type>-<strong>-<weak>
			#   mf  = matrix factorization (fastest, default)
			#   sw  = similarity weighted (good quality signal)
			#   casc = cascade (simple threshold)

			routers:
			  mf:
			    # Matrix factorization router — best cost/quality tradeoff
			    strong_model: http://localhost:4000/v1   # LiteLLM — routes to claude-sonnet-4-6
			    weak_model: http://localhost:4000/v1     # LiteLLM — routes to kimi-k2.6 or gemini-2.5-flash
			    strong_model_name: claude-sonnet-4-6
			    weak_model_name: kimi-k2.6
			    # Threshold: 0.0 = always weak, 1.0 = always strong, 0.116 = ~28% cost vs strong-only
			    threshold: 0.116

			server:
			  host: localhost
			  port: 6060
		ROUTELLM_EOF
		log_verbose "RouteLLM config written to $ROUTELLM_CFG"
	else
		log_verbose "RouteLLM config already exists at $ROUTELLM_CFG — skipping"
	fi

	# Add routellm model entry to litellm config (routes via RouteLLM server)
	_ROUTELLM_ENTRY='{"model_name":"routellm","litellm_params":{"model":"openai/router-mf-claude-sonnet-4-6-kimi-k2.6","api_base":"http://localhost:6060/v1","api_key":"dummy"}}'
	config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_ROUTELLM_ENTRY"
	log_verbose "litellm_config.yaml: upserted routellm entry"

	log_verbose "litellm_config.yaml written to $LITELLM_CFG"

	# ── llama-server (lls/*): presets INI + LiteLLM model entries + lls/auto fallback ──
	# Discovers models via `lms ls --json` (CLI > filesystem scan, r-cto-dev114).
	# Filters to GGUF-format LLMs only — llama-server cannot load safetensors.
	# Each model: modelKey (vendor/name) → lls/vendor/name in LiteLLM;
	#             selectedVariant contains the GGUF filename used as the preset header.
	# llama-presets.ini pins ctx-size=100000 (matches Sonnet), flash-attn, KV quant.
	# lls/auto: alias to the smallest GGUF with the full fallback chain (opt-in escalation).
	# All writes are idempotent: INI sections by header, model_list by model_name.
	LLS_PRESETS="$HOME/.config/litellm/llama-presets.ini"
	LLS_PORT="${LLS_PORT:-8081}"
	LLS_CTX=100000
	LMS_CACHE="$HOME/.cache/lm-studio/models"
	mkdir -p "$(dirname "$LLS_PRESETS")"

	if ! command -v lms >/dev/null 2>&1; then
		log_warning "lms CLI not found — skipping llama-server setup (install LM Studio)"
	else
		# Read GGUF LLMs from lms CLI; safetensors are LM Studio-only, skip for llama-server
		_lms_json=$(lms ls --json 2>/dev/null | jq '[.[] | select(.type=="llm" and .format=="gguf")]')
		_lms_count=$(echo "$_lms_json" | jq 'length')
		log_verbose "lms ls: found $_lms_count GGUF LLMs"

		_lls_fallback_models=()
		_lls_first_model=""

		while IFS=$'\t' read -r model_key _ _ path; do
			# variant format: vendor/name@q4_k_m  → GGUF basename = last path component of path
			# path from lms is relative (e.g. nvidia/nemotron-3-nano-4b); actual file is under
			# ~/.cache/lm-studio/models/<publisher>/<model>/<file>.gguf — find it.
			_gguf_file=$(find "$LMS_CACHE" -name "*.gguf" -path "*${path}*" 2>/dev/null | head -1)
			if [[ -z "$_gguf_file" ]]; then
				log_warning "lls: no GGUF file found for $model_key — skipping"
				continue
			fi
			_gguf_basename=$(basename "$_gguf_file" .gguf)

			# llama-presets.ini: write section idempotently
			if ! grep -qF "[$_gguf_basename]" "$LLS_PRESETS" 2>/dev/null; then
				cat >>"$LLS_PRESETS" <<-EOF

					[$_gguf_basename]
					model = $_gguf_file
					ctx-size = $LLS_CTX
					flash-attn = on
					cache-type-k = q8_0
					cache-type-v = q8_0
				EOF
				log_verbose "llama-presets.ini: added [$_gguf_basename]"
			else
				log_verbose "llama-presets.ini: [$_gguf_basename] already present"
			fi

			# LiteLLM model entry: lls/vendor/name → openai/<gguf-basename>
			_lls_name="lls/${model_key}"
			_entry='{"model_name":"'"$_lls_name"'","litellm_params":{"model":"openai/'"$_gguf_basename"'","api_base":"http://localhost:'"$LLS_PORT"'/v1","api_key":"none","extra_body":{"cache_prompt":true}}}'
			config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_entry"
			log_verbose "litellm_config.yaml: upserted $_lls_name"

			_lls_fallback_models+=("$_lls_name")
			[[ -z "$_lls_first_model" ]] && _lls_first_model="$_gguf_basename"
		done < <(echo "$_lms_json" | jq -r '.[] | [.modelKey, .selectedVariant, .quantization.name, .path] | @tsv')

		# lls/auto: points to the first (smallest by lms ls order) GGUF; fallback chain covers all.
		# Use MODEL=lls/auto to opt into escalation; individual lls/* names load exactly one model.
		if [[ -n "$_lls_first_model" ]]; then
			_auto_entry='{"model_name":"lls/auto","litellm_params":{"model":"openai/'"$_lls_first_model"'","api_base":"http://localhost:'"$LLS_PORT"'/v1","api_key":"none","extra_body":{"cache_prompt":true}}}'
			config_upsert_yaml "$LITELLM_CFG" .model_list model_name "$_auto_entry"
			log_verbose "litellm_config.yaml: upserted lls/auto → $_lls_first_model"
		fi

		# router_settings: simple-shuffle + lls/auto fallback chain (idempotent)
		config_set_yaml "$LITELLM_CFG" '.router_settings.routing_strategy' '"simple-shuffle"'
		if [[ "$(yq '.router_settings.fallbacks' "$LITELLM_CFG")" == "null" ]] &&
			[[ ${#_lls_fallback_models[@]} -gt 0 ]]; then
			_fallback_json=$(printf '%s\n' "${_lls_fallback_models[@]}" | jq -R . | jq -sc '{"lls/auto": .}' | jq -c '[.]')
			yq -i '.router_settings.fallbacks = '"$_fallback_json" "$LITELLM_CFG"
			log_verbose "litellm_config.yaml: set lls/auto fallback chain (${#_lls_fallback_models[@]} models)"
		else
			log_verbose "litellm_config.yaml: router_settings.fallbacks already set"
		fi
	fi

	# ── Verify litellm config entries ────────────────────────────────────────
	# Check required sections exist and warn on missing env vars
	log_verbose "Verifying litellm config entries"
	_cfg_ok=true
	# Required top-level sections
	for _section in model_list litellm_settings general_settings; do
		if ! yq ".$_section" "$LITELLM_CFG" | grep -q .; then
			log_warning "litellm config missing section: $_section"
			_cfg_ok=false
		fi
	done
	# Required litellm_settings keys
	for _key in forward_client_headers_to_llm_api drop_params; do
		if [[ "$(yq ".litellm_settings.$_key" "$LITELLM_CFG")" == "null" ]]; then
			log_warning "litellm_settings.$_key not set in $LITELLM_CFG"
			_cfg_ok=false
		fi
	done
	# Check forward_client_headers is true (required for Max plan OAuth passthrough)
	_fwd=$(yq '.litellm_settings.forward_client_headers_to_llm_api' "$LITELLM_CFG")
	if [[ "$_fwd" != "true" ]]; then
		log_warning "forward_client_headers_to_llm_api=$_fwd — must be true for Max plan OAuth passthrough"
		_cfg_ok=false
	fi
	# Warn if ANTHROPIC_API_KEY is set (would override Max plan OAuth)
	if [[ -v ANTHROPIC_API_KEY ]] && [[ -n "${ANTHROPIC_API_KEY:-}" ]]; then
		log_warning "ANTHROPIC_API_KEY is set — this overrides Claude Max plan OAuth and enables PAYG billing."
		log_warning "Unset ANTHROPIC_API_KEY to use the Max plan. See: docs.litellm.ai/docs/tutorials/claude_code_max_subscription"
	fi
	# Verify each configured provider has its env var available
	_provider_env_map=(
		"MOONSHOT_API_KEY:kimi"
		"QWEN_CODING_API_KEY:qwen/coding-plan"
		"ALIBABA_API_KEY:qwen/payg"
		"Z_AI_API_KEY:glm"
		"MINIMAX_API_KEY:minimax"
		"GEMINI_API_KEY:gemini"
		"DEEPSEEK_API_KEY:deepseek"
		"OPENROUTER_API_KEY:openrouter"
		"LM_STUDIO_API_TOKEN:lms-local"
	)
	for _entry in "${_provider_env_map[@]}"; do
		_env_var="${_entry%%:*}"
		_provider="${_entry##*:}"
		# Only warn if the model_list references this var
		if grep -q "$_env_var" "$LITELLM_CFG"; then
			if [[ -z "${!_env_var:-}" ]]; then
				log_warning "$_env_var not set — $_provider models in litellm config will fail"
			else
				log_verbose "$_env_var: ok (provider: $_provider)"
			fi
		fi
	done
	# Check Redis is reachable (caching)
	if redis-cli ping 2>/dev/null | grep -q PONG; then
		log_verbose "Redis: ok (caching enabled)"
	else
		log_warning "Redis not running — LiteLLM caching disabled. Run: brew services start redis"
	fi
	# Check PostgreSQL is reachable (spend tracking + budget guardrails)
	if pg_isready -q 2>/dev/null; then
		log_verbose "PostgreSQL: ok (spend tracking enabled)"
	else
		log_warning "PostgreSQL not running — LiteLLM spend tracking disabled. Run: brew services start postgresql@17"
	fi
	if $_cfg_ok; then
		log_verbose "litellm config verification passed"
	else
		log_warning "litellm config has issues — check warnings above"
	fi

	# ── ANTHROPIC_BASE_URL + ANTHROPIC_CUSTOM_HEADERS: point Claude Code at LiteLLM ──
	# How Claude Code Max plan passthrough works:
	#   1. Claude Code sends its Max plan OAuth token as the Authorization header.
	#   2. ANTHROPIC_CUSTOM_HEADERS passes x-litellm-api-key for proxy authentication.
	#   3. LiteLLM validates x-litellm-api-key against master_key, then forwards the
	#      original Authorization (OAuth token) to Anthropic via forward_client_headers_to_llm_api.
	#   4. Anthropic sees the real OAuth token → Max plan billing, not PAYG.
	# ANTHROPIC_API_KEY must NOT be set — it would override OAuth with API key mode.
	# Ref: https://docs.litellm.ai/docs/tutorials/claude_code_max_subscription
	_LITELLM_URL="http://localhost:${LITELLM_PORT:-4000}"
	# LITELLM_MASTER_KEY is resolved at shell login via op inject (install-1password.sh).
	# We reference it as $LITELLM_MASTER_KEY here so the shell expands it at runtime.
	for _shell_cfg in \
		"$HOME/.config/fish/conf.d/tne-ai.fish" \
		"$HOME/.zshrc" \
		"$HOME/.zshrc.local" \
		"$HOME/.bashrc.local"; do
		if [[ -f "$_shell_cfg" ]]; then
			if ! grep -q "ANTHROPIC_BASE_URL" "$_shell_cfg"; then
				# SC2016: $LITELLM_MASTER_KEY intentionally unexpanded here — it must
				# expand at shell startup after op inject resolves it, not at install time.
				# shellcheck disable=SC2016
				if [[ "$_shell_cfg" == *.fish ]]; then
					printf '\n# LiteLLM proxy — Claude Code Max plan passthrough\n# Ref: https://docs.litellm.ai/docs/tutorials/claude_code_max_subscription\nset -gx ANTHROPIC_BASE_URL "%s"\nset -gx ANTHROPIC_CUSTOM_HEADERS "x-litellm-api-key: Bearer $LITELLM_MASTER_KEY"\n' "$_LITELLM_URL" >>"$_shell_cfg"
				else
					printf '\n# LiteLLM proxy — Claude Code Max plan passthrough\n# Ref: https://docs.litellm.ai/docs/tutorials/claude_code_max_subscription\nexport ANTHROPIC_BASE_URL="%s"\nexport ANTHROPIC_CUSTOM_HEADERS="x-litellm-api-key: Bearer $LITELLM_MASTER_KEY"\n' "$_LITELLM_URL" >>"$_shell_cfg"
				fi
				log_verbose "ANTHROPIC_BASE_URL + ANTHROPIC_CUSTOM_HEADERS set in $_shell_cfg"
			else
				log_verbose "ANTHROPIC_BASE_URL already set in $_shell_cfg"
			fi
		fi
	done

else
	log_warning "Skipping litellm_config.yaml generation: TNE_REPO=$TNE_REPO not found or yq missing"
fi

# LiteLLM secret wiring: LITELLM_MASTER_KEY, ALIBABA_API_KEY, QWEN_CODING_API_KEY,
# LM_STUDIO_API_TOKEN, and ANTHROPIC_API_KEY_REAL are resolved at login via the
# op inject block in ~/.zshrc (added by install-1password.sh). ANTHROPIC_CUSTOM_HEADERS
# references $LITELLM_MASTER_KEY — the shell expands it after op inject runs.
# Do NOT add op:// references or sed-inject into shell profiles here.

log_verbose "Install MCP protocols using and insert 1Password secrets"
log_verbose "Playwrite needs extension to use tabs"

log_verbose "Graphiti requires full setup for graphrag, mindsdb applications"
# Skyvern local isntallation
# "SKYVERN_API_URL": "http://localhost:8000" if running locally
# "SKYVERN_API_KEY": "YOUR_SKYVERN_API_KEY" # find the local SKYVERN_API_KEY in the .env file after running `skyvern init`
# https://github.com/mindsdb/mindsdb
# note you do not need to insert these if you have them set by environment
# variable
# using cat with Heredoc to avoid quote salads
# https://mcpmarket.com/leaderboards for most popular
# https://github.com/punkpeye/awesome-mcp-servers
# could not get apify to works
# exa lost its other modes this uses remote but we a re using local here
# "exa_remote": {
#   "command": "npx",
#   "args": [
#     "-y",
#     "mcp-remote",
#     "https://mcp.exa.ai/mcp?exaApiKey=REDACTED-EXA-KEY"
#   ],
#   "disabled": false,
#   "alwaysAllow": [
#     "web_search_exa",
#     "research_paper_search_exa",
#     "company_research_exa",
#     "crawling_exa",
#     "competitor_finder_exa",
#     "wikipedia_search_exa",
#     "github_search_exa",
#     "deep_researcher_start",
#     "deep_researcher_check",
#     "linkedin_search_exa",
#     "search",
#     "get_code_context_exa"
#   ]
# },
# The old exa interface
# "exa": {
#       "comment": "2.0.9 just to get npx to work, 2.0.4 for all tools working",
#   "command": "npx",
#   "args": [
#         "-y",
#         "exa-mcp-server",
#         "--tools=get_code_context_exa,web_search_exa,company_research,crawling,linkedin_search,deep_researcher_start,deep_researcher_check"
#   ],
#   "env": {
#     "EXA_API_KEY" : "\${env:EXA_API_KEY}"
#     "EXA_API_KEY": "$(op item get "Exa API Key Dev" --fields "api key" --vault "DevOps" --reveal)",
#   }
# },

MCP_SERVERS+=$(
	cat <<-EOF
		{
		  "mcpServers": {
		        "tne-ci": {
		                  "command": "npx",
		                      "args": [
		                        "tne-ci-mcp@latest"
		                      ],
		                      "disabled": true,
		                      "env": {
		                        "AWS_PROFILE": "default"
		                      },
		                      "alwaysAllow": [
		                        "deploy-app"
		                      ]
		                },
		    "browserbase": {
		      "command": "npx",
		      "args": [
		        "-y",
		        "@browserbasehq/mcp"
		      ],
		      "disabled": true,
		      "env": {
		        "BROWSERBASE_API_KEY": "$(op item get "Browserbase API Key Dev" --fields "api key" --vault "DevOps" --reveal)",
		        "BROWSERBASE_PROJECT_ID": "$(op item get "Browserbase Project ID Dev" --fields "project id" --vault "DevOps" --reveal)"
		      },
		      "alwaysAllow": [
		        "load",
		        "browserbase_navigate",
		        "browserbase_click",
		        "browserbase_session_create",
		        "browserbase_type",
		        "browserbase_hover",
		        "browserbase_close",
		        "browserbase_wait",
		        "browserbase_get_text",
		        "browserbase_take_screenshot",
		        "browserbase_snapshot"

		      ]
		    },
		    "arxiv": {
		      "command": "uvx",
		      "args": [
		        "arxiv-mcp-server",
		        "--storage-path",
		        "/Users/rich/.arxiv-mcp-server/papers"
		      ],
		      "disabled": true,
		      "alwaysAllow": [
		        "search_papers",
		        "download_paper",
		        "read_paper",
		        "list_papers"
		      ]
		    },
		    "brave-search": {
		      "command": "npx",
		      "args": [
		        "-y",
		        "@modelcontextprotocol/server-brave-search"
		      ],
		      "disabled": true,
		      "env": {
		        "BRAVE_API_KEY": "$(op item get "Brave API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
		      },
		      "alwaysAllow": [
		        "search",
		        "brave_web_search"
		      ]
		    },
		    "cli-mcp-server": {
		      "command": "uvx",
		      "args": ["cli-mcp-server"],
		      "disabled": true,
		      "alwaysAllow": []
		    },
		  "memory": {
		      "command": "npx",
		      "args": [
		        "-y",
		        "@modelcontextprotocol/server-memory"
		      ],
		      "env": {},
		      "disabled": true,
		      "alwaysAllow": [
		        "memory_read",
		        "memory_write",
		        "memory_search",
		        "read_graph"
		      ]
		    },
		    "time": {
		      "command": "uvx",
		      "args": [
		        "mcp-server-time",
		        "--local-timezone=America/Los_Angeles"
		      ],
		      "env": {},
		      "disabled": true,
		      "alwaysAllow": [
		        "get_current_time",
		        "get_timezone"
		      ]
		    },
		    "firecrawl": {
		      "command": "npx",
		      "args": [
		        "-y",
		        "firecrawl-mcp"
		      ],
		      "env": {
		        "FIRECRAWL_API_KEY": "$(op item get "FireCrawl API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
		      },
		      "disabled": true,
		      "alwaysAllow": [
		        "firecrawl_map",
		        "firecrawl_crawl",
		        "firecrawl_check_crawl_status",
		        "firecrawl_search",
		        "firecrawl_extract",
		        "firecrawl_deep_research",
		        "firecrawl_generate_llmstxt",
		        "firecrawl_scrape",
		            "search",
		            "firecrawl_map"
		      ]
		    },
		            "context7": {
		              "command": "npx",
		              "args": [
		                "-y",
		                "@upstash/context7-mcp"
		              ],
		              "env": {
		                "DEFAULT_MINIMUM_TOKENS": ""
		              },
		              "disabled": true,
		              "alwaysAllow": [
		                "resolve-library-id",
		                "get-library-docs"
		              ]
		            },
		                  "playwright": {
		                        "command": "npx",
		                        "args": [
		                          "@playwright/mcp@latest"
		                        ],
		                        "disabled": true
		                    }
		    }
		  }
	EOF
)

# Note this uses brace expansion
MCP_LOCATIONS+=(
	# Gemini Code
	"$HOME/.gemini/settings.json"
	# OpenWebUI MCPO server converts MCP to an OpenAI API Comaptible Server
	"$HOME/.config/mcp/claude-desktop.json"
	# Claude Code MCP servers are installed via "claude mcp add-json" below
	# Claude Desktop MCP config files
	"$HOME/Library/Application Support/Claude Desktop/claude-desktop.json"
	# Roo Code, Cline, TNE Compass in VSCode or Code
	"$HOME/Library/Application Support/{VSCodium,Code}/User/globalStorage/{rooveterinaryinc.roo-cline,tne-ai.tne-code,saoudrizwan.claude-dev}/settings/mcp_settings.json"
	# LM Studio
	"$HOME/.lmstudio/mcp.json"
)
for config in "${MCP_LOCATIONS[@]}"; do
	$FORCE && rm -f "$config"
	if ! config_mark "$config" "{ _comment: " "},"; then
		config_add "$config" <<-EOF
			    $MCP_SERVERS
		EOF
	fi
done

log_verbose "Claude Code MCP servers moved to install-claude.sh"

# https://github.com/opencode-ai/opencode
# https://github.com/charmbracelet/crush do not use
$FORCE && rm -f "$HOME/.config/crush/crush.json"
mkdir -p "$HOME/.config/crush"
if ! config_mark "$HOME/.config/crush/crush.json"; then
	# Merge initial config into the _managed_by-seeded file; existing keys are preserved
	jq --argjson mcp "$MCP_SERVERS" \
		'. * {
			"$schema": "https://charm.land/crush.json",
			"lsp": {
				"go":         {"disabled": false, "command": "gopls"},
				"typescript": {"disabled": false, "command": "typescript-language-server", "args": ["--stdio"]}
			}
		} * $mcp' \
		"$HOME/.config/crush/crush.json" >"$HOME/.config/crush/crush.json.tmp" &&
		mv "$HOME/.config/crush/crush.json.tmp" "$HOME/.config/crush/crush.json"
fi

# https://github.com/sst/opencode
# The TUI version of Claude Code
$FORCE && rm -f "$HOME/.config/opencode/opencode.jsonc"
mkdir -p "$HOME/.config/opencode"
if ! config_mark "$HOME/.config/opencode/opencode.jsonc"; then
	# Merge initial config into the _managed_by-seeded file; existing keys are preserved
	jq --argjson mcp "$MCP_SERVERS" \
		'. * {
      "$schema": "https://opencode.ai/config.json",
      "agent": {
        "build": {"mode": "primary", "model": "anthropic/claude-sonnet-4.5", "description": "Full development work using Claude Sonnet 4.5"},
        "plan":  {"mode": "primary", "model": "anthropic/claude-opus-4.5",   "description": "Planning and analysis using Claude Opus 4.5"}
      }
    } * $mcp' \
		"$HOME/.config/opencode/opencode.jsonc" >"$HOME/.config/opencode/opencode.jsonc.tmp" &&
		mv "$HOME/.config/opencode/opencode.jsonc.tmp" "$HOME/.config/opencode/opencode.jsonc"
fi

# note things like neovim code companion will use the first model
# that comes out of ollama list and this is the last one pulled, so this
# pull order has the default at the bottom
# These are too large for a 64GB machine
# note we load latest and also the tagged version

# no need for gp4all
#download_url_open "https://gpt4all.io/installers/gpt4all-installer-darwin.dmg"

# install models needs ollama running so do not run here
# "$BIN_DIR/install-models.sh"

# log_verbose "install comfyUI and models"
# "$BIN_DIR/install-comfyui.sh"

log_verbose "install Claude Code plugins, marketplaces, MCP servers, and config"
"$BIN_DIR/install-claude.sh"

# Model CLI OAuth verification — prefer plan-based logins over API keys.
# API keys OVERRIDE OAuth credentials in the respective CLIs, causing calls to
# bill against pay-as-you-go API quotas instead of flat-rate subscription plans.
# See install-1password.sh OP_API_DISABLE for the matching plan flags.
log_verbose "verify Gemini OAuth login (runs gemini /auth if not logged in)"
if command -v gemini >/dev/null 2>&1; then
	if [[ ! -f "$HOME/.gemini/oauth_creds.json" ]]; then
		log_warning "Gemini OAuth not configured. Run: gemini /auth  (select 'Login with Google')"
		log_warning "Then set GEMINI_OAUTH=true in your shell profile and unset GEMINI_API_KEY / GOOGLE_API_KEY"
	else
		log_verbose "Gemini OAuth credentials found at ~/.gemini/oauth_creds.json"
		if [[ -v GEMINI_API_KEY ]] || [[ -v GOOGLE_API_KEY ]]; then
			log_warning "GEMINI_API_KEY or GOOGLE_API_KEY is set — it will OVERRIDE the OAuth login."
			log_warning "Unset these vars and set GEMINI_OAUTH=true to use the plan quota."
		fi
	fi
fi

log_verbose "verify Codex ChatGPT login (runs codex login if not logged in)"
if command -v codex >/dev/null 2>&1; then
	if ! codex login status 2>&1 | grep -q "Logged in"; then
		log_warning "Codex not logged in. Run: codex login  (select 'Sign in with ChatGPT')"
		log_warning "Then set CODEX_CHATGPT=true in your shell profile and unset OPENAI_API_KEY"
	else
		log_verbose "Codex is logged in: $(codex login status 2>&1)"
		if [[ -v OPENAI_API_KEY ]]; then
			log_warning "OPENAI_API_KEY is set — it may override the Codex ChatGPT session."
			log_warning "Unset OPENAI_API_KEY and set CODEX_CHATGPT=true to use the plan quota."
		fi
	fi
fi

log_verbose "verify Claude Max login (handled by install-claude.sh)"
# ANTHROPIC_API_KEY vs ANTHROPIC_MAX is managed by install-1password.sh OP_API_DISABLE map.

log_verbose "install OpenClaw bridge with Claude Code"
"$BIN_DIR/install-openclaw.sh"

log_verbose "install Jupyter so open-webui can run code there"
"$BIN_DIR/install-jupyter.sh"

# log_verbose "install tailscale for exo networking"
# "$BIN_DIR/install-tailscale.sh"

# https://dashboard.ngrok.com/get-started/setup/macos
log_verbose "configure ngrok as front-end to open-webui with make auth with the right ngrok 1Password item"

# log_warning "shell-gpt requires OPENAI_API_KEY to be set or will store in ~/.config/shell_gpt/.sgptrc
log_verbose "WEBUI_SECRET_KEY and OPENAI_API_KEY should both be defined before running ideally in a .envrc"
log_verbose "Or put the API key into OpenWebUI"
log_verbose "To add Groq to OPen-webui Lower Left > Admin Panel > Settings > Connections > OpenAI API"
log_verbose "Click on + on he right and add URL https://api.groq.com/openai/v1 and your GROQ key"
# https://zohaib.me/extending-openwebui-using-pipelines/
# log_verbose "https://github.com/open-webui/pipelines"
log_verbose "To add Gemini, add functions or pipelines you need to run a docker and add it"
log_verbose 'docker run -d -p 9099:9099 --add-host=host.docker.internal:host-gateway \ '
log_verbose '-v pipelines:/app/pipelines --name pipelines --restart always \ '
log_verbose "ghcr.io/open-webui/pipelines:main"
log_verbose "or fork and submodule add git@githbu.com:open-webui/pipelines"
log_verbose "pip install - requriements.txt && sh .start.sh"

log_verbose "Installing the pipelines interface which allows compatible interfaces"
log_verbose "See https://github.com/open-webui/pipelines"

log_verbose "you can start servers separate with make ai"
