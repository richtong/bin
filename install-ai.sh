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

source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh

if in_os mac; then
	log_verbose "Increase macOS process limits for Claude Code and development tools"
	log_verbose "kern.maxproc is already at macOS compiled-in ceiling (~4000-5000)"
	log_verbose "ulimit -u soft limit (default ~2666) is the actual bottleneck"
	# raise soft limit to hard limit in .profile/.zprofile (login shell, no sudo needed)
	if ! config_mark "$(config_profile)"; then
		config_add "$(config_profile)" <<-'EOF'
			# raise process soft limit to hard limit for Claude Code and dev tools
			ulimit -u "$(ulimit -Hu)" 2>/dev/null
		EOF
	fi
fi

# https://lobehub.com/blog/5-ollama-web-ui-recommendation

PACKAGE+=(
	# huggingface-cli # hf.co download files use huggingface_hub instead
	# aider                   # https://openalternative.co/alternatives/cursor
	# charmbracelet/tap/crush # They tried to hijack opencode, do not use
	claude             # Anthropic's Claude AI assistant
	claude-code        # claude coder
	claude-code-router # claude coder used with GLM 4.6
	codex              # openai cli tool
	# comfyui                 # ComfyUI - local audio/video
	# cursor                  # pair programming using VScode, takes over the $(code)
	ffmpeg     # needed by open-webui and whisper
	gemini-cli # gemini coder
	llama.cpp  # underlying server to ollama
	# llm                     # Simon Willison llm system
	loom                  # screen and demo recording
	ollama                # ollama replacing with llama.cpp or mlx
	microsoft-edge        # browser has ai features in it
	google-chrome         # has google ai features in it
	mostlygeek/llama-swap # dynamic swap llama.cpp
	opencode              # opencode not to be confused with charm
	# raycast                 # spotlight super charged -- free till Aug 2026
	# tabbyml/tabby/tabby     # tabby serve --device metal --model StarCoder-1B
	# pearai                  # powered by Roo Code auto routing by Y-Cominator
	# tika                    # Apache tika content extractor command line
	# void                    # ai coder
	# warp                    # ai-based shell
	yt-dlp # Youtube Subtitles downloader
	# zed                     # yet another ai editor

)

LLM_PLUGIN+=(
	llm-gguf
	llm-mlx
	llm-mlc
	llm-mistral
	llm-gemini
	llm-anthropic
	llm-perplexity
	llm-grok
	llm-openrouter
	# llm-cohere  # does not install on Mac
	llm-together
	llm-deepseek
	llm-lambda-labs
	# llm-tools-quickjs  # does not install on Mac
	llm-tools-exa
	# llm-tools-rag  # does not install on mac
	llm-video-frames
	llm-fragments-github
	llm-hacker-news
	llm-python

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

log_verbose llm plugins
llm install "${LLM_PLUGIN[@]}"

code_install "${VSCODE[@]}"

echo "util_os=$(util_os)"

log_verbose "To install perplexity comet, you must login and manually download"

if in_os mac; then
	log_verbose "Mac installs"

	PACKAGE+=(
		# openclaw     # moved to install-openclaw.sh
		# openclaw-cli # moved to install-openclaw.sh
		qwen-code    #  claude with qwen backend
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
		"litellm[proxy]"       # litellm enables cost and routing
		mcpo                   # openAPI/swagger interface to mcp servers using claude-desktop.json
		"mcp[cli]"             # cli for mcp for managing claude-desktop.json (not for roo code)
		mlx                    # Apple silicon optimized LMM
		mlx_lm                 # mlx_lm.server to serve mlx
		open-interpreter       # let's LLMs run code locally
		"docling-serve[ui]"    # docling
		kaggle                 # download kaggle data make sure

	)

	NODE_PACKAGE+=(
		@receptron/graphai_cli # graphAI command line interpreter
		# @anthropic-ai/claude-code        # command line ai -- use brew instead
		@musistudio/claude-code-router   # users ~/.claude-code-router/config.json
		@dashscope-js/claude-code-config # https://qwenlm.github.io/blog/qwen3-coder/
		playwright                       # browser automation
		mulmocast                        # graphAI based multimedia presentation, podcast and video tool
		@google/gemini-cli               # adding the gemini-cli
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

for package in "${UVX_PACKAGE[@]+"${UVX_PACKAGE[@]}"}"; do
	uv tool install "$package"
done

if command -v amplifier >/dev/null; then
	log_verbose "Install amplifer"
	amplifier provider use anthropic --model claude-opus-4-5
fi

for package in "${NODE_PACKAGE[@]+"${NODE_PACKAGE[@]}"}"; do
	log_verbose "npm_install $package"
	npm_install -g "$package"
done

log_verbose " claude-code-router does not reinstall"
if ! command -v ccr >/dev/null; then
	brew install claude-code-router
fi

# No longer required I think
# "open-interpreter[local]"
# "open-interpreter[os]"

declare -A PYTHON_PACKAGE_FLAG+=(
	# ["open-webui"]="-p 3.12" # include the required python version
)

for package in "${PYTHON_PACKAGE[@]+"${PYTHON_PACKAGE[@]}"}"; do
	log_verbose "pipx_install ${PYTHON_PACKAGE_FLAG[$package]:-} $package"
	# shellcheck disable=SC2086
	pipx_install ${PYTHON_PACKAGE_FLAG[$package]:-} "$package"
done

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
		    [[ -e /Applications/Warp.app ]] && [[ "$-" == *i* ]] && printf 'P$f{"hook": "SourcedRcFileForWarp", "value": { "shell": "zsh", "uname": "Darwin" }}'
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
	ENVRC
fi

log_verbose "OpenClaw setup moved to install-openclaw.sh"
log_verbose " run claude setup-token and copy the OAUTH token and paste in next"
claude setup-token
# openclaw onboard moved to install-openclaw.sh

log_verbose "Install Claude code router config assume environment is set with API Keys"
log_verbose "Install the dashscope transformer"
ccr-dashscope

mkdir -p "$HOME/.claude-code-router"
# https://www.reddit.com/r/LocalLLaMA/comments/1lbd2jy/what_llm_is_everyone_using_in_june_2025/
# https://github.com/Kilo-Org/kilocode/issues/2490#issuecomment-3333675899
# ccr accepts JSONC (JSON with // comments) so use "//" as config_mark prefix
$FORCE && rm -f "$HOME/.claude-code-router/config.json"
if ! config_mark "$HOME/.claude-code-router/config.json" "//"; then
	log_verbose "We blow away the dashscope config but it does the transformer installation"
	config_add "$HOME/.claude-code-router/config.json" <<-"EOF"

		{
		  "LOG": true,
		  "transformers": [
		    {
		      "path": "$HOME/.claude-code-router/plugins/dashscope-transformer.js",
		      "options": {
		        "enable_thinking": false,
		        "stream": true
		      }
		    }
		  ],
		  "Providers": [
		    {
		      "name": "z.ai",
		      "api_base_url": "https://api.z.ai/api/anthropic/v1/messages",
		      "api_key": "$Z_AI_API_KEY",
		      "models": ["glm-5", "glm-4.7", "glm-4.7-flash"],
		      "transformer": {
		        "use": ["Anthropic"]
		      }
		    },
		    {
		      "name": "dashscope",
		      "api_base_url": "https://dashscope-intl.aliyuncs.com/compatible-mode/v1/chat/completions",
		      "api_key": "$DASHSCOPE_API_KEY",
		      "models": ["qwen3-coder-plus", "qwen3-coder-flash"],
		      "transformer": {
		        "use": ["dashscope"]
		      }
		    },
		    {
		      "name": "openrouter",
		      "api_base_url": "https://openrouter.ai/api/v1/chat/completions",
		      "api_key": "$OPENROUTER_API_KEY",
		      "models": [
		        "qwen/qwen3-coder-next",
		        "moonshotai/kimi-k2.5",
		        "deepseek/deepseek-v3.2",
		        "qwen/qwen3-coder-next:free",
		        "deepseek/deepseek-v3.2:free"
		      ],
		      "transformer": {
		        "use": ["openrouter"]
		      }
		    },
		    {
		      "name": "deepseek",
		      "api_base_url": "https://api.deepseek.com/chat/completions",
		      "api_key": "$DEEPSEEK_API_KEY",
		      "models": ["deepseek-chat", "deepseek-reasoner"],
		      "transformer": {
		        "use": ["deepseek"],
		        "deepseek-chat": {
		          "use": ["tooluse"]
		        }
		      }
		    },
		    {
		      "name": "ollama",
		      "api_base_url": "http://localhost:11434/v1/chat/completions",
		      "api_key": "ollama",
		      "models": [
		        "devstral",
		        "qwen3-coder-next",
		        "glm4.7",
		        "cogito:32b"
		      ]
		    },
		    {
		      "name": "gemini",
		      "api_base_url": "https://generativelanguage.googleapis.com/v1beta/models/",
		      "api_key": "$GEMINI_API_KEY",
		      "models": ["gemini-3-flash-preview", "gemini-3-pro-preview"],
		      "transformer": {
		        "use": ["gemini"]
		      }
		    }
		  ],
		  "Router": {
		    "default": "z.ai,glm-5",
		    "background": "z.ai,glm-4.7-flash",
		    "think": "z.ai,glm-5",
		    "longContext": "z.ai,glm-5",
		    "longContextThreshold": 262000,
		    "webSearch": "z.ai,glm-5",
		    "image": "gemini,gemini-3-pro-preview"
		  }
		}

	EOF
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
		            "mulmocast-vision": {
		                  "command": "npx",
		                  "args" : [
		                    "mulmocast-vision"
		                  ],
		                  "transport": {
		                    "stdio": true
		                  },
		                  "env": {
		                  "OPENAI_API_KEY": "$(op item get "OpenAI API Key Dev" --fields "api key" --vault "DevOps" --reveal)",
		                  "REPLICATE_API_TOKEN": "$(op item get "Replicate API Token Dev" --fields "api token" --vault "DevOps" --reveal)",
		                  "ANTHROPIC_API_KEY": "$(op item get "Anthropic API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
		                      }
		                },
		        "mulmocast-mcp": {
		              "command": "npx",
		                  "args": [
		                    "mulmoscript-mcp"
		                  ],
		                  "transport": {
		                    "stdio": true
		                  },
		                  "env": {
		                  "OPENAI_API_KEY": "$(op item get "OpenAI API Key Dev" --fields "api key" --vault "DevOps" --reveal)",
		                  "REPLICATE_API_TOKEN": "$(op item get "Replicate API Token Dev" --fields "api token" --vault "DevOps" --reveal)",
		                  "ANTHROPIC_API_KEY": "$(op item get "Anthropic API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
		                      }
		                    },
		        "tne-ci": {
		                  "command": "npx",
		                      "args": [
		                        "tne-ci-mcp@latest"
		                      ],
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
		      "disabled": false,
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
		      "disabled": false,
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
		      "disabled": false,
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
		      "disabled": false,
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

		        "github": {
		          "command": "/opt/homebrew/bin/github-mcp-server",
		          "args": [
		            "stdio"
		          ],
		          "env": {
		            "GITHUB_PERSONAL_ACCESS_TOKEN": "$(op item get "GitHub Personal Access Token Dev" --fields "token" --vault "DevOps" --reveal)"
		          },
		          "alwaysAllow": [
		            "get_file_contents",
		            "search_code",
		            "get_me",
		            "list_notifications"
		          ]
		        },
		            "exa" : {
		              "command": "npx",
		              "args": [
		                "-y",
		                "exa-mcp-server",
		                "tools=get_code_context_exa,web_search_exa,company_research,crawling,linkedin_search,deep_researcher_start,deep_researcher_check"
		              ],
		              "env": {
		                  "EXA_API_KEY": "$(op item get "Exa API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
		              }

		            },
		        "tavily": {
		          "command": "npx",
		          "args": [
		            "-y",
		            "tavily-mcp@0.2.3"
		          ],
		          "env": {
		            "TAVILY_API_KEY": "$(op item get "Tavily API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
		          },
		          "alwaysAllow": [
		            "tavily-search"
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
		              "disabled": false,
		              "alwaysAllow": [
		                "resolve-library-id",
		                "get-library-docs"
		              ]
		            },
		              "sequentialthinking": {
		                "command": "npx",
		                "args": [
		                  "-y",
		                  "@modelcontextprotocol/server-sequential-thinking"
		                ],
		                "disabled": false,
		                "alwaysAllow": [
		                  "sequentialthinking"
		                ]
		              },

		        "google-maps": {
		          "command": "npx",
		          "args": [
		            "-y",
		            "@modelcontextprotocol/server-google-maps"
		          ],
		          "env": {
		            "GOOGLE_MAPS_API_KEY": "$(op item get "Google Maps API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
		          },
		          "alwaysAllow": [
		                  "maps_reverse_geocode",
		                  "maps_geocode",
		                  "maps_search_places",
		                  "maps_place_details",
		                  "maps_distance_matrix",
		                  "maps_elevation",
		                  "maps_directions"
		                ]
		              },
		            "comfy-ui-mcp-server": {
		              "command": "uvx",
		              "args": [
		                "comfy-ui-mcp-server"
		              ]
		                  },
		                "fal-flux-kontext-max": {
		                  "command": "npx",
		                  "args": [
		                    "-y",
		                    "https://github.com/PierrunoYT/fal-flux-kontext-max-mcp-server.git"
		                  ],
		                  "env": {
		                    "FAL_KEY": "$(op item get 'FAL Key Dev' --fields 'api key' --vault 'DevOps' --reveal)"
		                  }
		                    },
		                  "playwright": {
		                        "command": "npx",
		                        "args": [
		                          "@playwright/mcp@latest"
		                        ]
		                    },
		                      "skyvern": {
		                          "env": {
		                            "SKYVERN_BASE_URL": "https://api.skyvern.com",
		                            "SKYVERN_API_KEY_ENV": "\${env:SKYVERN_API_KEY}",
		                            "SKYVERN_API_KEY": "$(op item get 'Skyvern API Key Dev' --fields 'api key' --vault 'DevOps' --reveal)"
		                              },
		                          "command": "PATH_TO_PYTHON",
		                          "args": [
		                            "-m",
		                            "skyvern",
		                            "run",
		                            "mcp"
		                          ]
		                        },

		                        "youtube": {
		                            "command": "npx",
		                            "args": [
		                              "-y",
		                              "@anaisbetts/mcp-installer",
		                              "@anaisbetts/mcp-youtube"
		                            ],
		                            "alwaysAllow": [
		                              "install_repo_mcp_server",
		                              "install_local_mcp_server"
		                            ]
		                      },
		 "zai-mcp-server": {
		      "type": "stdio",
		      "command": "npx",
		      "args": [
		        "-y",
		        "@z_ai/mcp-server"
		      ],
		      "env": {
		        "Z_AI_API_KEY": "$(op item get 'Z.ai API Key Dev' --fields 'api key' --vault 'DevOps' --reveal)",
		        "Z_AI_MODE": "ZAI"
		      }
		    },
		    "web-search-prime": {
		      "type": "http",
		      "url": "https://api.z.ai/api/mcp/web_search_prime/mcp",
		      "headers": {
		        "Authorization": "Bearer $(op item get 'Z.ai API Key Dev' --fields 'api key' --vault 'DevOps' --reveal)"
		      }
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
	# Claude Code MCP servers
	"$HOME/.claude.json"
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

# https://github.com/opencode-ai/opencode
# https://github.com/charmbracelet/crush do not use
$FORCE && rm -f "$HOME/.config/crush/crush.json"
if ! config_mark "$HOME/.config/crush/crush.json"; then
	config_add "$HOME/.config/crush/crush.json" <<-EOF
		      {
		            "\$schema": "https://charm.land/crush.json",
		          "lsp": {
		            "go": {
		              "disabled": false,
		              "command": "gopls"
		            },
		            "typescript": {
		              "disabled": false,
		              "command": "typescript-language-server",
		              "args": ["--stdio"]
		            }
		          },
		        $MCP_SERVERS
		      }

	EOF
fi

# https://github.com/sst/opencode
# The TUI version of Claude Code
$FORCE && rm -f "$HOME/.config/opencode/opencode.jsonc"
if ! config_mark "$HOME/.config/opencode/opencode.jsonc"; then
	config_add "$HOME/.config/opencode/opencode.jsonc" <<-EOF
		  {
		    "\$schema": "https://opencode.ai/config.json",
		    "agent": {
		      "build": {
		        "mode": "primary",
		        "model": "anthropic/claude-sonnet-4.5",
		        "description": "Full development work using Claude Sonnet 4.5"
		      },
		      "plan": {
		        "mode": "primary",
		        "model": "anthropic/claude-opus-4.5",
		        "description": "Planning and analysis using Claude Opus 4.5"
		      }
		    },
		    $MCP_SERVERS
		  }

	EOF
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
