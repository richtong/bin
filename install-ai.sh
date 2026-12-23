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
## How Claude Code is set up (the old Claude installer is retired; task #201)
## This script installs the binaries (claude, claude-code, claude-code-router,
## the LSP servers, the gws CLI) and the Claude Code plugin chain (brew first, per r-cio99-install-source-priority).
## Everything else comes from the tne plugin, which configures Claude Code itself:
##   - plugins/tne/config/claude-settings-defaults.json lists env and settings defaults.
##   - plugins/tne/scripts/cai-settings-ensure.py merges them into ~/.claude/settings.json
##     at every SessionStart. It sets only keys that are absent, so your values win.
##   - The plugin also ships its skills, hooks, MCP servers and statusline.
## This script also adds the marketplaces, installs general plugins, removes superseded MCPs
## and installs the tne plugin, so the chain ends in the plugin.
## Claude Code only, without this script: run `claude`, then
##   /plugin marketplace add tne-ai/tne-plugins   and   /plugin install tne@tne-ai-tne-plugins
## and restart.
## compass.sh is the model-backend launcher and runs only when WS_DIR is set.
## Claude Code GitHub Actions: INSTALL_CLAUDE_ACTIONS=no (default) disables the claude*.yml
## workflows on GitHub; =yes enables them and syncs the OAuth token. Dry run unless
## CLAUDE_ACTIONS_DRY_RUN=no.
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"

CIVITAI_CLI_CONFIG_DIR="${CIVITAI_CLI_CONFIG_DIR:-"$HOME/.config/civit-cli-manager"}"
COMFYUI_USER_DIR="${COMFYUI_USER_DIR:-"$HOME/ComfyUI"}"
EXTRAS="${EXTRAS:-false}"
FORCE="${FORCE:-false}"
# Claude Code GitHub Actions (claude*.yml workflows). Off by default: when "no" the
# workflows are disabled on GitHub (files stay in git, r-cai-fleet145). "yes" enables them,
# runs `claude setup-token` and syncs CLAUDE_CODE_OAUTH_TOKEN (r-cto-dev184-oauth-not-payg).
# CLAUDE_ACTIONS_DRY_RUN=yes (default) only lists; set "no" to apply.
INSTALL_CLAUDE_ACTIONS="${INSTALL_CLAUDE_ACTIONS:-no}"
CLAUDE_ACTIONS_DRY_RUN="${CLAUDE_ACTIONS_DRY_RUN:-yes}"
CLAUDE_ACTIONS_ROOT="${CLAUDE_ACTIONS_ROOT:-${WS_DIR:-$HOME/ws}/git/src}"

# AI observability stack settings
PROVIDERS="${PROVIDERS:-claude,codex,gemini,kimi,qwen,glm}"
MLFLOW_PORT="${MLFLOW_PORT:-5001}"
LITELLM_PORT="${LITELLM_PORT:-4000}"
GEMINI_SUB="${GEMINI_SUB:-false}"
TNE_REPO="${TNE_REPO:-${WS_DIR:-$HOME/ws}/git/src/sys/tne-plugins}"

# Supply-chain cooldowns (r-ciso94-supply-chain-cooldown).
# 7-day default; cooldowns.sh from tne-ai/tne-tap (r-ciso95-third-party-tool-tap).
TNE_COOLDOWN_DAYS="${TNE_COOLDOWN_DAYS:-7}"
TNE_COOLDOWN_PMS="${TNE_COOLDOWN_PMS:-pip uv poetry npm pnpm yarn bun deno cargo bundler}"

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
				environment:
				           INSTALL_CLAUDE_ACTIONS=no|yes  disable (default) or enable+token the claude*.yml workflows
				           CLAUDE_ACTIONS_DRY_RUN=yes|no  yes (default) only lists what would change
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

# ── Step 0: 1Password CLI (required before secrets can be loaded) ────────────
# Guard: skip if `op` is already in PATH — install-1password.sh is idempotent.
if ! command -v op &>/dev/null; then
	log_verbose "op not found — installing 1Password CLI"
	"$SCRIPT_DIR/install-1password.sh" ${FLAGS:+"$FLAGS"}
else
	log_verbose "op already in PATH — skipping install-1password.sh"
fi

# ── Step 0b: mise (tool version manager, required before tool-versions activate)
if ! command -v mise &>/dev/null; then
	log_verbose "mise not found — installing"
	"$SCRIPT_DIR/install-mise.sh" ${FLAGS:+"$FLAGS"}
else
	log_verbose "mise already in PATH — skipping install-mise.sh"
fi

# Spotlight/AVG are NOT disabled here: that breaks Cmd+Space. compass.sh does it
# at start (and restores on --stop).

# https://lobehub.com/blog/5-ollama-web-ui-recommendation

PACKAGE+=(
	# huggingface-cli # hf.co download files use huggingface_hub instead
	# aider                   # https://openalternative.co/alternatives/cursor
	# charmbracelet/tap/crush # They tried to hijack opencode, do not use
	antigravity        # XKCD #353 - fly with brew install antigravity
	auto-claude        # autonomous multi-session AI coding GUI
	claude             # Anthropic's Claude AI desktop app
	claude-code        # Claude Code CLI — terminal-based AI coding assistant
	claude-code-router # ccr — model routing proxy (DEPRECATED, binary only; providers live in llm-cli.yaml)
	# claude-code-templates   # redundant with plugin marketplace and superpowers plugin
	# claude-squad            # DEPRECATED 2026-10-19 (r-cai-fleet145-disable-dont-delete)
	jq                                        # JSON tool used by this script's MCP merge step
	lua-language-server                       # lua-lsp plugin: LSP server for Lua
	cliproxyapi                               # CLIProxyAPI — bridges codex/gemini CLI as OpenAI endpoint (:8080)
	codex                                     # openai cli tool
	raine/claude-code-proxy/claude-code-proxy # bridges kimi Coding Plan as Anthropic endpoint (:3457)
	# comfyui                 # ComfyUI - local audio/video
	# cursor                  # pair programming using VScode, takes over the $(code)
	ffmpeg        # needed by open-webui and whisper
	google-gemini # Desktop app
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
	gam                   # Google Workspace Admin CLI — domain aliases, user/group management (brew install gam)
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
	syft      # SBOM generator (Anchore) — Software Bill of Materials in SPDX/CycloneDX for cto22 brownfield SBOM scan
	trivy     # Vulnerability scanner (Aqua) — CVE/secrets/misconfig scan for cto24 brownfield security posture
	# Moved from pipx PYTHON_PACKAGE — brew owns anything with a formula and no
	# pipx-inject plugin model (r-cto-dev104 Law VII).
	huggingface-cli # hf.co model/dataset downloads
	mlx             # Apple-silicon-optimized ML runtime
	mlx-lm          # mlx_lm.server to serve mlx models
	dotnet-sdk@8    # .NET 8 SDK — build/test C# projects (e.g. BondRV library)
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
		playwright                  # browser automation (web; built-in video recording for demos)
		postgresql@17               # LiteLLM spend logs + budget guardrails
		redis                       # LiteLLM response cache (TTL 3600s)
		tne-ai/tne-tap/temporal-dev # Renamed from `temporal` to avoid homebrew-core shadow (r-cto-ops92 Pattern A; tap PR #19)
		bun                         # Bun JS runtime — required by claude-mem plugin hook dispatcher (bun-runner.js)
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

	MAS+=(
		6738511300 # Microsoft Copilot
	)

	mas_install "${MAS[@]}" || log_warning "mas (App Store) install failed — run manually or sign in to App Store first"

	PYTHON_PACKAGE+=(
		pyright # pyright-lsp plugin: LSP server for Python
		# open-webui  ## deprecating use of open-webui/ollama, use lm-studio instead
		# civitai-models-manager # download image generation models use comfy instead
		"crawl4ai[all]" # crwl https://example.com --deep-crawl bfs --max-pages 10
		# huggingface_hub, mlx, mlx_lm — moved to the brew PACKAGE array below
		# (huggingface-cli, mlx, mlx-lm). r-cto-dev104 Law VII: brew owns anything
		# with a formula; these have no pipx-inject plugin model, so no reason to
		# keep them on pipx (shadow risk under mise).
		kimi-cli # Moonshot AI Kimi Code CLI agent (command: kimi)
		# litellm[proxy] — installed via brew (tne-ai/tne-tap) in install-litellm.sh.
		# r-cto-dev104 Law VII: brew owns anything with a formula; a pipx litellm on
		# a newer Python shadowed the brew install and broke the proxy. Not pipx.
		"routellm[serve]" # RouteLLM: learned router (query difficulty → model selection)
		# mlflow — installed via brew (tne-ai/tne-tap) in install-mlflow.sh (Law VII).
		mcpo                # openAPI/swagger interface to mcp servers using claude-desktop.json
		"mcp[cli]"          # cli for mcp for managing claude-desktop.json (no brew formula — pipx)
		open-interpreter    # let's LLMs run code locally
		"docling-serve[ui]" # docling
		kaggle              # download kaggle data make sure
		# temporalio: in engine/pyproject.toml, installed via uv sync (not pipx)
	)

	# cooldowns: 7-day supply-chain defense per r-ciso94-supply-chain-cooldown.
	# Script is idempotent (clean_previous + append).
	# Configure all PMs that are installed; skip the rest silently.
	if ! brew list cooldowns &>/dev/null 2>&1; then
		brew trust tne-ai/tne-tap 2>/dev/null || true
		brew install tne-ai/tne-tap/cooldowns 2>/dev/null || log_warning "cooldowns install failed — supply-chain cooldown not configured"
	fi
	if command -v cooldowns.sh >/dev/null 2>&1; then
		for _pm in $TNE_COOLDOWN_PMS; do
			if command -v "$_pm" >/dev/null 2>&1; then
				cooldowns.sh set "$_pm" "${TNE_COOLDOWN_DAYS}d" 2>/dev/null || log_warning "cooldowns set $_pm failed"
			fi
		done
	fi

	PYTHON_PACKAGE+=(

	)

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
		# @musistudio/claude-code-router   # use brew claude-code-router instead
		typescript                 # TypeScript compiler (peer dep for typescript-lsp)
		typescript-language-server # typescript-lsp plugin: LSP server for TS/JS
		ccusage                    # AI CLI token usage parser — Claude Code + Codex log aggregator
		"@nut-tree/nut-js"         # cross-platform desktop automation CLI (macOS/Linux/Windows)
		pptxgenjs                  # Claude Code pptx skill uses this to generate PowerPoint decks
		mulmocast                  # graphAI based multimedia presentation, podcast and video tool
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

# litellm + mlflow are brew-installed (tne-ai/tne-tap) by install-litellm.sh /
# install-mlflow.sh. The tap litellm formula installs mlflow + prisma INTO its
# own venv, so litellm's success_callback: mlflow and the prisma spend-tracking
# DB work with no pipx inject. r-cto-dev104 Law VII.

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
	log_verbose "yml: crwl https://example.com -C crawler.yml -f filter_bm25.yml"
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

for _shell_rc in "$(config_profile_interactive_bash)" "$(config_profile_interactive_zsh)"; do
	if ! config_mark "$_shell_rc"; then
		config_add "$_shell_rc" <<-EOF
			if command -v open-webui > /dev/null; then open-webui --install-completion >/dev/null; fi
		EOF
	fi
done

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

		              [[ -v AWS_ACCESS_KEY_ID ]] || export AWS_ACCESS_KEY_ID="op://$OP_VAULT_DEVOPS/AWS Access Key/access key id"
		              # for open-webui and comfyui integration and tne ui
		              [[ -v COMFYUI_BASE_URL ]] || COMFYUI_BASE_URL="https://localhost:8188"
		              [[ -v GOOGLE_DRIVE_API_KEY ]] || export "GOOGLE_DRIVE_API_KEY"="op://$OP_VAULT_DEVOPS/Google Drive and Picker API Key Dev/api key"
		              [[ -v GOOGLE_DRIVE_CLIENT_ID ]] || export "GOOGLE_DRIVE_CLIENT_ID"="op://$OP_VAULT_DEVOPS/Google OAuth Client ID Dev/client id"
		              # For tne.ai orion
		              [[ -v VITE_AWS_KEY ]] || export VITE_AWS_KEY="$AWS_ACCESS_KEY_ID"
		              [[ -v VITE_AWS_SECRET ]] || export VITE_AWS_SECRET="$AWS_SECRET_ACCESS_KEY"
		              [[ -v VITE_OPEN_API_KEY ]] || export VITE_OPEN_API_KEY="$OPENAI_API_KEY"
		              [[ -v VITE_ENDPOINT ]] || export VITE_ENDPOINT="https://wahook.dev.tne.ai"
		              [[ -v WEBUI_SECRET_KEY ]] || export WEBUI_SECRET_KEY="op://$OP_VAULT_DEVOPS/Open WebUI Secret Key Dev/secret key"
		              [[ -v MODEL_API_KEY ]] || export MODEL_API_KEY="op://$OP_VAULT_DEVOPS/Open WebUI API Key Dev/api key"
		              [[ -v JUPYTERLAB_TOKEN ]] || export JUPYTERLAB_TOKEN="op://$OP_VAULT_DEVOPS/JupyterLab Local Token Dev/token"
		              # for ./src/app
		              [[ -v VITE_DB_HOST ]] || export VITE_DB_HOST="op://$OP_VAULT_DEVOPS/Supabase App-Whiskey/VITE_DB_HOST"
		              [[ -v VITE_DB_NAME ]] || export VITE_DB_NAME="op://$OP_VAULT_DEVOPS/Supabase App-Whiskey/VITE_DB_NAME"
		              [[ -v VITE_DB_USER ]] || export VITE_DB_USER="op://$OP_VAULT_DEVOPS/Supabase App-Whiskey/VITE_DB_USER"
		              [[ -v VITE_DB_PASSWORD ]] || export VITE_DB_PASSWORD="op://$OP_VAULT_DEVOPS/Supabase App-Whiskey/password"
		              [[ -v VITE_DB_PORT ]] || export VITE_DB_PORT="op://$OP_VAULT_DEVOPS/Supabase App-Whiskey/VITE_DB_PORT"
		              [[ -v VITE_DB_SSL ]] || export VITE_DB_SSL="op://$OP_VAULT_DEVOPS/Supabase App-Whiskey/VITE_DB_SSL"
		              [[ -v VITE_PORT ]] || export VITE_PORT="6573"
		              [[ -v MODEL_API_URL ]] || export MODEL_API_URL="http://localhost:8081/api/chat/completions"
		              # open code
		              [[ -v LOCAL_ENDPOINT ]] || export LOCAL_ENDPOINT="http://localhost:11434"
		              # for mulmo;cast
		              [[ -v DEFAULT_OPENAI_IMAGE_MODEL ]] || export DEFAULT_OPENAI_IMAGE_MODEL="gpt-image-1"
		              [[ -v GOOGLE_PROJECT_ID ]] || export GOOGLE_PROJECT_ID="op://$OP_VAULT_DEVOPS/Google Project ID Dev/project id"

		          EOF
		# MLflow: HTTP when server is running, SQLite fallback (same DB) when not
		if nc -z localhost 5001 2>/dev/null; then
		    [[ -v MLFLOW_TRACKING_URI ]] || export MLFLOW_TRACKING_URI="http://localhost:5001"
		else
		    [[ -v MLFLOW_TRACKING_URI ]] || export MLFLOW_TRACKING_URI="sqlite:///${WS_DIR:-\$HOME/ws}/db/mlflow.db"
		fi
	ENVRC
fi

if ! config_mark "$WS_DIR/git/src/.envrc" "#" "" "tne-plugin-ood-session-token"; then
	config_add "$WS_DIR/git/src/.envrc" <<-'ENVRC'
		# TNE plugin required env vars
		[[ -v OOD_REQUIRE_SESSION_TOKEN ]] || export OOD_REQUIRE_SESSION_TOKEN=true
	ENVRC
fi

if ! config_mark "$WS_DIR/git/src/.envrc" "#" "" "tne-engine-backend"; then
	config_add "$WS_DIR/git/src/.envrc" <<-'ENVRC'
		# TNE engine backend: tne-engine=always Temporal; auto=step-count heuristic.
		# Force tne-engine so p-* skills route through Temporal when worker is running.
		[[ -v TNE_ENGINE ]] || export TNE_ENGINE=tne-engine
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

# ── AI stack services (install order: dependencies first) ────────────────────
log_verbose "AI service installs — postgres/redis/mlflow before litellm (Temporal is tne-plugins' concern)"
"$SCRIPT_DIR/install-postgres.sh" ${FLAGS:+"$FLAGS"}
"$SCRIPT_DIR/install-redis.sh" ${FLAGS:+"$FLAGS"}
"$SCRIPT_DIR/install-mlflow.sh" ${FLAGS:+"$FLAGS"}

log_verbose "LiteLLM config + Prisma + LaunchAgent moved to install-litellm.sh"
# shellcheck disable=SC1091
"$SCRIPT_DIR/install-litellm.sh" ${FLAGS:+"$FLAGS"}

# ── svc-graph: build Node/TypeScript graph service from sys submodule ────────
# svc-graph lives at sys/svc-graph; start-ai.sh launches it on port 8002.
# This step ensures the submodule is checked out and dist/ is built so
# start-ai.sh can find it on first run without manual npm steps.
install_svc_graph() {
	local _sys_dir="${WS_DIR:-$HOME/ws}/git/src/sys"
	local _svc_dir="$_sys_dir/svc-graph"

	# Init submodule if directory is empty (no package.json yet)
	if [[ ! -f "$_svc_dir/package.json" ]]; then
		log_verbose "svc-graph submodule not initialized — running git submodule update --init"
		git -C "$_sys_dir" submodule update --init svc-graph 2>/dev/null ||
			{
				log_warning "svc-graph submodule init failed — skipping build"
				return 0
			}
	fi

	command -v npm >/dev/null 2>&1 ||
		{
			log_warning "npm not found — skipping svc-graph build"
			return 0
		}

	# Install deps if node_modules absent
	if [[ ! -d "$_svc_dir/node_modules" ]]; then
		log_verbose "svc-graph: running npm install"
		npm --prefix "$_svc_dir" install 2>/dev/null ||
			{
				log_warning "svc-graph npm install failed — skipping build"
				return 0
			}
		# Approve install scripts for @ladybugdb/core (LadybugDB native bindings)
		npm --prefix "$_svc_dir" approve-scripts @ladybugdb/core 2>/dev/null || true
	fi

	# Build TypeScript → dist/ if not already built
	if [[ ! -d "$_svc_dir/dist" ]]; then
		log_verbose "svc-graph: running npm run build"
		npm --prefix "$_svc_dir" run build 2>/dev/null ||
			log_warning "svc-graph build failed — start-ai.sh will build on first launch"
	else
		log_verbose "svc-graph dist/ already built — skipping"
	fi
}
install_svc_graph

# ── LM Studio API token (Private vault — per-user generated credential) ──────
# LM Studio's localhost server accepts any API key when auth is disabled (default).
# We generate a stable UUID and store it in 1Password so start-litellm.sh can
# validate it is set without hard-coding a value in source control.
log_verbose "Provisioning LM Studio API token in 1Password Private vault"
if op item get "LM Studio API Token Dev" --vault Private --fields label="api token" >/dev/null 2>&1; then
	log_verbose "LM Studio API token already exists in Private vault — skipping"
else
	_LM_TOKEN="lms-$(uuidgen | tr '[:upper:]' '[:lower:]')"
	op item create \
		--category "API Credential" \
		--title "LM Studio API Token Dev" \
		--vault Private \
		"api token[password]=${_LM_TOKEN}"
	unset _LM_TOKEN
	log_verbose "LM Studio API token created in Private vault"
fi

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
)
for config in "${MCP_LOCATIONS[@]}"; do
	$FORCE && rm -f "$config"
	if ! config_mark "$config" "{ _comment: " "},"; then
		config_add "$config" <<-EOF
			    $MCP_SERVERS
		EOF
	fi
done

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

# Model sync: resolve latest cloud provider model names + sync local (LM
# Studio/llama-server) models into litellm config, downloading local model
# weights as part of install (see sync-model.sh -n to skip downloads).
"$SCRIPT_DIR/sync-model.sh" ${FLAGS:+"$FLAGS"}

# Ollama local models (pull/rm based on available RAM) — needs ollama running
# "$SCRIPT_DIR/install-ollama-models.sh" ${FLAGS:+"$FLAGS"}

# log_verbose "install comfyUI and models"
# "$BIN_DIR/install-comfyui.sh"

# macOS process limits for Claude Code (ulimit is per-process, so set it in each rc file)
if in_os mac; then
	for _shell in zsh bash; do
		_rc="$(config_profile_nonexportable_$_shell)"
		if ! config_mark "$_rc" "# " "" "Claude Code ulimit"; then
			config_add "$_rc" <<-'EOF'
				# raise process soft limit to hard limit for Claude Code and dev tools
				ulimit -u "$(ulimit -Hu)" 2>/dev/null
			EOF
		fi
	done
	unset _shell _rc
fi

# gws needs two manual auth steps (gcloud + browser); warn if not yet done
if command -v gws &>/dev/null; then
	_gws_status=$(gws auth status 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('auth_method','none'))" 2>/dev/null || echo "none")
	if [[ "$_gws_status" == "none" ]]; then
		log_warning "gws is not authenticated. Run: gws auth setup --login, then gws auth login --services gmail,drive,calendar"
	fi
	unset _gws_status
fi

# Claude Code plugins, marketplaces, MCP servers and settings are NOT installed here.
# The tne plugin does that itself (see "How Claude Code is set up" at the top).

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
	if ! codex login status 2>&1 | grep "Logged in" >/dev/null; then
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

log_verbose "verify Claude Max login (user runs: claude /login)"
# ANTHROPIC_API_KEY vs ANTHROPIC_MAX is managed by install-1password.sh OP_API_DISABLE map.

log_verbose "install OpenClaw bridge with Claude Code"
"$BIN_DIR/install-openclaw.sh"

# log_verbose "install Jupyter so open-webui can run code there (deprecated 2026-06-16)"
# "$BIN_DIR/install-jupyter.sh"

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

# ── uv TCC grants (macOS privacy — re-run after every brew upgrade uv) ────────
# TCC entries are keyed by the exact versioned Cellar path. brew upgrade uv
# creates a new path with zero grants, causing "uv would like to access data
# from other apps" prompts at login from LaunchAgents (tne-engine, litellm, mlflow).
# uv-tcc-grant.sh upserts all needed services for the current real path.
# A WatchPath launchd agent re-runs this automatically after each upgrade.
log_verbose "Granting macOS TCC permissions for uv (suppresses login prompts)"
bash "$SCRIPT_DIR/uv-tcc-grant.sh" || log_warning "uv-tcc-grant: failed (grant Terminal Full Disk Access in System Settings → Privacy & Security)"

# Install a WatchPath launchd agent so TCC grants re-apply after every brew upgrade uv.
# The agent watches /opt/homebrew/Cellar/uv — any new version dir triggers the grant.
_UV_PLIST="$HOME/Library/LaunchAgents/ai.tne.uv-tcc-grant.plist"
if [[ ! -f "$_UV_PLIST" ]]; then
	log_verbose "Installing launchd WatchPath agent for uv TCC auto-regrant"
	cat >"$_UV_PLIST" <<-PLIST
		<?xml version="1.0" encoding="UTF-8"?>
		<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
		<plist version="1.0">
		<dict>
		  <key>Label</key>          <string>ai.tne.uv-tcc-grant</string>
		  <key>ProgramArguments</key>
		  <array>
		    <string>/bin/bash</string>
		    <string>${SCRIPT_DIR}/uv-tcc-grant.sh</string>
		  </array>
		  <key>WatchPaths</key>
		  <array>
		    <string>/opt/homebrew/Cellar/uv</string>
		  </array>
		  <key>StandardOutPath</key>  <string>${HOME}/Library/Logs/uv-tcc-grant.log</string>
		  <key>StandardErrorPath</key><string>${HOME}/Library/Logs/uv-tcc-grant.log</string>
		  <key>RunAtLoad</key>        <false/>
		</dict>
		</plist>
	PLIST
	launchctl load "$_UV_PLIST" 2>/dev/null || log_warning "launchctl load uv-tcc-grant failed — reboot may be required"
	log_verbose "uv TCC WatchPath agent installed: $_UV_PLIST"
else
	log_verbose "uv TCC WatchPath agent already installed"
fi

# ── Claude Code: marketplaces, plugins, MCP servers (chains to the tne plugin) ─
# Runs only when the claude CLI is present. Marketplace names follow the reconciler
# convention: anthropics/* -> repo slug; other orgs -> org-repo (tne-ai-tne-plugins).
# The last step installs the tne plugin, which then configures Claude Code itself.
CLAUDE_DIR="${CLAUDE_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"
if command -v claude &>/dev/null; then
	log_verbose "Claude Code: adding plugin marketplaces"
	for entry in \
		"claude-plugins-official=anthropics/claude-plugins-official" \
		"thedotmack=thedotmack/claude-mem" \
		"tne-ai-tne-plugins=tne-ai/tne-plugins"; do
		mp_name="${entry%%=*}"
		mp_source="${entry#*=}"
		if [[ -d "$CLAUDE_DIR/plugins/marketplaces/$mp_name" ]]; then
			log_verbose "marketplace $mp_name already added"
		else
			claude plugin marketplace add "$mp_source" || log_warning "marketplace $mp_name failed to add"
		fi
	done

	log_verbose "Claude Code: installing general plugins"
	for plugin in \
		clangd-lsp@claude-plugins-official gopls-lsp@claude-plugins-official \
		lua-lsp@claude-plugins-official pyright-lsp@claude-plugins-official \
		rust-analyzer-lsp@claude-plugins-official typescript-lsp@claude-plugins-official \
		claude-mem@thedotmack; do
		claude plugin install "$plugin" 2>/dev/null || log_verbose "plugin $plugin may already be installed"
	done
	for plugin in \
		claude-code-setup@claude-plugins-official claude-md-management@claude-plugins-official \
		code-simplifier@claude-plugins-official commit-commands@claude-plugins-official \
		hookify@claude-plugins-official figma@claude-plugins-official \
		playwright@claude-plugins-official; do
		if claude plugin list 2>/dev/null | grep "$plugin" >/dev/null; then
			claude plugin disable "$plugin" 2>/dev/null || true
		fi
	done

	log_verbose "Claude Code: removing MCPs that native tools supersede"
	remove_mcp() {
		if CLAUDECODE='' claude mcp list 2>/dev/null | grep "^$1:" >/dev/null; then
			CLAUDECODE='' claude mcp remove "$1" 2>/dev/null || log_warning "Failed to remove MCP $1"
		fi
	}
	for mcp in tavily brave-search exa serpapi fetch web-scraper filesystem desktop-commander sequential-thinking; do
		remove_mcp "$mcp"
	done
	command -v gh &>/dev/null && for mcp in github greptile; do remove_mcp "$mcp"; done
	command -v git &>/dev/null && for mcp in git git-mcp; do remove_mcp "$mcp"; done

	log_verbose "Claude Code: installing the tne plugin (it configures Claude Code from here)"
	# MCP registration (http and stdio servers)
	add_mcp_http() {
		local name="$1" url="$2"
		if CLAUDECODE='' claude mcp list 2>/dev/null | grep "^${name}:" >/dev/null; then
			log_verbose "MCP $name already registered; skipping"
		elif CLAUDECODE='' claude mcp add --transport http --scope user "$name" "$url" 2>/dev/null; then
			log_verbose "MCP $name registered (url=$url)"
		else
			log_warning "Failed to register MCP $name; run: claude mcp add --transport http $name $url"
		fi
	}
	add_mcp_stdio() {
		local name="$1"
		shift
		if CLAUDECODE='' claude mcp list 2>/dev/null | grep "^${name}:" >/dev/null; then
			log_verbose "MCP $name already registered; skipping"
		elif CLAUDECODE='' claude mcp add --scope user "$name" -- "$@" 2>/dev/null; then
			log_verbose "MCP $name registered (cmd=$*)"
		else
			log_warning "Failed to register MCP $name; run: claude mcp add $name -- $*"
		fi
	}
	add_mcp_stdio playwright npx @playwright/mcp@latest
	# Auto-register http MCP servers declared in installed plugin.json files.
	if command -v jq &>/dev/null; then
		while IFS= read -r plugin_json; do
			while IFS=$'\t' read -r mcp_name transport url; do
				[[ -z "$mcp_name" || -z "$url" ]] && continue
				[[ "$transport" == "http" ]] && add_mcp_http "$mcp_name" "$url"
			done < <(jq -r '.mcpServers // {} | to_entries[] | [.key, (.value.transport // "http"), (.value.url // "")] | @tsv' "$plugin_json" 2>/dev/null)
		done < <(find "$CLAUDE_DIR/plugins/cache" -name plugin.json -not -path "*/.git/*" 2>/dev/null)
	fi

	claude plugin install tne@tne-ai-tne-plugins 2>/dev/null || log_verbose "tne plugin may already be installed"
else
	log_verbose "claude CLI not found; skipping marketplace and plugin installs"
fi

# ── Claude Code GitHub Actions: enable or disable ─────────────────────────────
# Repo list comes from .github/workflows/claude*.yml under CLAUDE_ACTIONS_ROOT, deduped by
# remote (worktrees skipped). Idempotent: enable/disable on an already-set workflow is a no-op.
claude_actions_apply() {
	local mode="$1" dir remote repo wf seen=" "
	command -v gh >/dev/null 2>&1 || {
		log_warning "gh not installed; skipping Claude Actions $mode"
		return 0
	}
	while IFS= read -r f; do
		dir="${f%/.github/workflows/*}"
		remote="$(git -C "$dir" remote get-url origin 2>/dev/null || true)"
		[[ -n "$remote" ]] || continue
		repo="$(sed -E 's#^(git@github.com:|https://github.com/)##; s#\.git$##' <<<"$remote")"
		wf="$(basename "$f")"
		[[ "$seen" == *" $repo/$wf "* ]] && continue
		seen+="$repo/$wf "
		if [[ "$CLAUDE_ACTIONS_DRY_RUN" == "yes" ]]; then
			echo "would $mode: $repo $wf"
		else
			gh workflow "$mode" "$wf" --repo "$repo" || log_warning "gh workflow $mode $wf failed for $repo (needs admin)"
		fi
	done < <(find "$CLAUDE_ACTIONS_ROOT" -path '*/.worktree' -prune -o -path '*/node_modules' -prune -o -path '*/.github/workflows/claude*.yml' -print 2>/dev/null | grep -v -- '-wt-' | sort)
}

if [[ "$INSTALL_CLAUDE_ACTIONS" == "yes" ]]; then
	# Step 4: OAuth token for the Actions workflows (interactive only).
	if [[ -t 0 ]]; then
		claude setup-token
	else
		log_warning "non-interactive: skipping claude setup-token; run it manually"
	fi
	# Step 4b: sync the secret. Needs CLAUDE_CODE_OAUTH_TOKEN in the environment.
	if [[ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" && "$CLAUDE_ACTIONS_DRY_RUN" != "yes" ]]; then
		gh secret set CLAUDE_CODE_OAUTH_TOKEN --body "$CLAUDE_CODE_OAUTH_TOKEN"
	else
		log_warning "CLAUDE_CODE_OAUTH_TOKEN secret not synced (token unset or dry run)"
	fi
	claude_actions_apply enable
else
	claude_actions_apply disable
fi

# ── Done ──────────────────────────────────────────────────────────────────────
cat <<-'EOF'

	✅ TNE AI stack installed.

	Next steps:
	1. Run once per machine (requires Touch ID):
	     bin/install-ai-data.sh   # git-crypt init for ~/ws/data encrypted dirs

	2. Open Claude Code in this repo and run:
	     /tne:p-cai5-install-process

	   This installs the Claude binaries, wires memory, and configures LiteLLM/MLflow.
	   Plugins and settings come from the tne plugin: run claude, add tne-ai/tne-plugins,
	   install tne, restart.

EOF
