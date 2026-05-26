#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## install 1Password
## @author Rich Tong
## @returns 0 on success
#
# https://news.ycombinator.com/item?id=9091691 for linux gui
# https://news.ycombinator.com/item?id=8441388 for cli
# https://www.npmjs.com/package/onepass-cli for npm package
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

# do not use OP_ as this is reserved for 1Password CLI
OP_API_INIT="${OP_API_INIT:-false}"
# if Private you do not need to set
# the default is a tne.ai account do not change OP_ACCOUNT which is the general default
# but you should copy the keys into your private repo
# OP_API_ACCOUNT="${OP_API_ACCOUNT:-63OLTT7NNJDFLOMAMAIDXWXYQM}"
OP_API_VAULT_DEFAULT="${OP_API_VAULT_DEFAULT:-DevOps}"
OP_API_KEY_DEFAULT="${OP_API_KEY_DEFAULT:-"api key"}"
# OP_API_VAULT="${OP_API_VAULT:-Private}"
VERSION="${VERSION:-8}"
DIRENV_PROFILE="${ENV_PROFILE:-true}"
DIRENV_PATH="${DIRENV_PATH:-$HOME/ws/git/src.envrc}"
SANDBOX="${SANDBOX:-false}"
# only install in the GITHUB repo
SHELL_PROFILE="${SHELL_PROFILE:-false}"
SSH_CONFIG="${SSH_CONFIG:-"$HOME/.ssh/config"}"
SSH_SIGNING_KEY="${SSH_SIGNING_KEY:-false}"

USE_OP_INJECT="${USE_OP_INJECT:-true}" # op read is slower

OPTIND=1
export FLAGS="${FLAGS:-""}"

while getopts "hdvfr:e:oc:nsk:x" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs 1Password
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -f $($FORCE && echo "do not ")force install even is 1Password exists
				   -n $($DIRENV_PROFILE && echo "no ")install variables in direnv (slow but secure)
				   -e install into .envrc for direnv if DIRENV is set (default: $DIRENV_PATH)
				   -s $($SHELL_PROFILE && echo "no ")install variables in shell (recommended)

				   -r 1Password version number (default: $VERSION)

				   -c 1Password default vault ($OP_API_VAULT_DEFAULT)
				   -k 1Passsword default key ($OP_API_KEY_DEFAULT)
				   -o $($OP_API_INIT && echo "No ")init for 1Password op plugins
				   -x $($USE_OP_INJECT && echo "no ")use op inject


			For plugins, you should set y our 1Password to use special names
			so that op plugin init can find them and tag them as 1Password Shell Plugins
			And it needs to have the right URL as well. Defaults to your private repo.

			If you do  not get the field names quite right, the CLI will let you search your
			vault and then will rename the field for you.

			AWS:
			plugins [aws, cdk]
			field: [access key id, secret access key]
			url: aws.com
			DigitalOcean:
				plugin: Doctl:
				field: token
				url: digitalocean.com
			GitHub:
				plugin: Gh
				field: token
				url: https://github.com/settings/tokens
			HuggingFace
				plugin: huggingface-cli
				field: user access token
				url: https://huggingface.co/settings/tokens
			Localstack
				plugin: localstack
				field: api key
			OpenAI:
				plugin: [openai]
				field: api key

			To move to different user accounts look into your account names which
			you should set with domain hames to be convenient:
				op signin --account [tongfamily.com | tne.ai]

			To see different vaults you need to signin, you cannot see allvaults
			at once.

			Environment variables https://developer.1password.com/docs/cli/secret-references/
			op://<vault>/<item>[/<section]<field>?attribute=<attributed value>

			item: If the name is not unique, then you will get in op read the GUIDs
			vault: op list vault

			op signin --account tongfamily.com
			op run - looks for op:// in environment or file with --env-file= and populates for subshell
			op read - read specific secrets in scripts
			op plugin - to talk with third party CLIs
			op inject - the fastest option, compresses individual reads into a single thing

			Usage:

			cat "TOKEN=op://<vault>/Login Token/token" > .env
			op signin --account tongfamily.com
			op run --env-file=.env ./test_server.py

			To use with plugins, if you load the plugin then it will automatically send the crendentials over

			To use with direnv or scripts:

			1. First create a Unique name in your vault like $(OpenAI API Key) this must be unique
			2. In .envrc if you are using direnv call op
			export OPENAI_KEY="$(op item get 'OpenAI API Key' --field 'api key' --reveal)"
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
	o)
		OP_API_INIT="$($OP_API_INIT && echo false || echo true)"
		export OP_API_INIT
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	r)
		VERSION="$OPTARG"
		;;
	e)
		DIRENV_PATH="$OPTARG"
		;;
	c)
		OP_API_VAULT_DEFAULT="$OPTARG"
		;;
	k)
		OP_API_KEY_DEFAULT="$OPTARG"
		;;
	n)
		DIRENV_PROFILE="$($DIRENV_PROFILE && echo false || echo true)"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

# just source if we are running in a mountable drive
if [[ $SCRIPT_DIR =~ /Volumes ]]; then
	# shellcheck disable=SC1091
	source lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh
else
	source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh lib-config.sh
fi

if in_os linux && linux_version ubuntu; then

	if $SANDBOX; then
		log_verbose "Install Linux graphical 1Password without cli or ssh-agent"
		flatpak_install 1password
		log_verbose "Also install the browser extensions manually"
	else
		if [[ ! -e /usr/share/keyrings/1password-archive-keyring.gpg ]]; then
			curl -sS https://downloads.1password.com/linux/keys/1password.asc | sudo gpg --dearmor --output /usr/share/keyrings/1password-archive-keyring.gpg
		fi
		if ! grep -q "1passw0rd-archive-keyring" /etc/apt/sources.list.d/1password.list; then
			echo 'deb [arch=amd64 signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] https://downloads.1password.com/linux/debian/amd64 stable main' | sudo tee /etc/apt/sources.list.d/1password.list
		fi
		if [[ ! -e /etc/debsig/policies/AC2D62742012EA22/1password.pol ]]; then
			sudo mkdir -p /etc/debsig/policies/AC2D62742012EA22/
			curl -sS https://downloads.1password.com/linux/debian/debsig/1password.pol | sudo tee /etc/debsig/policies/AC2D62742012EA22/1password.pol
		fi
		if [[ ! -e /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg ]]; then
			sudo mkdir -p /usr/share/debsig/keyrings/AC2D62742012EA22
			curl -sS https://downloads.1password.com/linux/keys/1password.asc | sudo gpg --dearmor --output /usr/share/debsig/keyrings/AC2D62742012EA22/debsig.gpg
		fi
		sudo apt update && sudo apt install 1password
	fi

elif in_os mac; then

	# if ! $FORCE && [[ -n $(find /Applications -maxdepth 1 -name "1Password*" -print -quit) ]]; then
	# 	log_verbose "1Password for Mac already installed"
	# 	exit
	# fi

	log_verbose using brew to install on Mac 1Password and the CLI
	if ! package_install 1password; then
		log_verbose "brew install failed trying to download the package"
		# download_url_open "https://d13itkw33a7sus.cloudfront.net/dist/1P/mac4/1Password-6.0.2.zip"
		# more general location
		# usage: download_url url [dest_file [dest_dir [md5 [sha256]]]]
		# Have to increment the OPM number as versions increase
		log_verbose "installed 1Password Version $VERSION"
		download_url_open "https://app-updates.agilebits.com/download/OPM$VERSION" "1Password.pkg"
	fi
	log_verbose "Install 1password for safari"
	mas_install 1569813296

fi

PACKAGE+=(
	1password-cli
)

log_verbose "Install ${PACKAGE[*]}"
package_install "${PACKAGE[@]}"

log_verbose "Enable command line integrations to store credentials in 1Password"
# https://developer.1password.com/docs/cli/get-started/#step-2-turn-on-the-1password-desktop-app-integration
log_warning "In 1Password App go to Settings > Developers"
log_warning "And enable Use the SSH Agents, Integrate with 1Password CLI"
log_warning "and Check for devleoper credentials on disk"
log_warning "Enable Settings > Browser > Get 1Password for your Browser"
if in_os mac; then
	open -a "1Password.app"
fi

# https://developer.1password.com/docs/cli/shell-plugins/github/
# -brew - only need brew if you are hitting the github api rate limit when
# searching brew
# cdk - aws cloud development kit
# doctl - DigitalOcean CLI
# localstack - aws local development has a low cost cloud
# oaieval - OpenAI not needed and will cause duplicated .envrc
# oaievalset - OpenAI
log_warning "aws anc cdk should not use access key's, instead, use aws sso login"
PLUGIN+=(
	# aws
	# cdk
	doctl
	gh
	huggingface-cli
	localstack
	openai
	oaieval
	oaievalset
)

# 1Password API keys, tokens without secrets but which should go into DIRENV
ENTRY+=(
	openrouter
	replicate
	groq
	anthropic
)

# the list of 1Password names for each of these API keys
# need quotes for huggingface-cli because shfmt will
# do not use github_token, use gh auth login
# do not use AWS_SECRET_ACCESS_KEY, use AWS_SECRET_ACCESS_KEY use aws ssologin
declare -A OP_API_ITEM+=(

	# LiteLLM master key — doubles as ANTHROPIC_API_KEY when routing via LiteLLM proxy.
	# Claude Code sends ANTHROPIC_API_KEY as Bearer to ANTHROPIC_BASE_URL (localhost:4000).
	# LiteLLM validates it against master_key, then strips it and forwards with OAuth.
	# ANTHROPIC_API_KEY_REAL stashes the direct Anthropic key for bypass use.
	# ANTHROPIC_API_KEY is NOT loaded directly — gated by ANTHROPIC_MAX; see OP_API_DISABLE.
	[ANTHROPIC_API_KEY_REAL]="Anthropic API Key Dev"
	[AWS_ACCESS_KEY_ID]="AWS Access Key"
	[AWS_SECRET_ACCESS_KEY]="AWS Access Key"
	[BRAVE_SEARCH_API_KEY]="Brave Search API Key Dev"
	[BROWSERBASE_API_KEY]="Browser Base API Key Dev"
	[BROWSERBASE_PROJECT_ID]="Browser Base API Key Dev"
	[BROWSERLESS_API_TOKEN]="Browserless API Key Dev"
	[CEREBRAS_API_KEY]="Cerebras API Key Dev"
	[COMFYUI_API_KEY]="ComfyUI API Key Dev"
	[DASHSCOPE_API_KEY]="Alibaba Dashscope API Key Dev"
	[DEEPSEEK_API_KEY]="deepseek API Key Dev"
	[DISCORD_BOT_TOKEN]="Discord Bot Token Dev"
	[ELEVENLABS_API_KEY]="ElevenLabs API Key Dev"
	[EXA_API_KEY]="Exa API Key Dev"
	[FAL_KEY]="FAL API Key Dev"
	[FIRECRAWL_API_KEY]="firecrawl API Key Dev"
	# [GEMINI_API_KEY]="Google Gemini API Key Dev" # Disabled: use `gemini auth login` OAuth instead — API key overrides OAuth
	[GITHUB_TOKEN_CLASSIC]="GitHub Personal Access Token Classic"
	[GOOGLE_MAPS_API_KEY]="Google Maps API Key Dev"
	[GROQ_API_KEY]="Groq API Key Dev"
	[HF_TOKEN]="Hugging Face API Token Dev"
	[KAGI_API_KEY]="kagi API Key Dev"
	[LAMINI_API_TOKEN]="LAMINI API Token Dev"
	[LITELLM_MASTER_KEY]="LiteLLM Auth Token Dev"
	[MCPO_API_KEY]="MCPO Server API Key Local"
	[MEM0_API_KEY]="Mem0 API Key Dev"
	[MINIMAX_API_KEY]="Minimax API Key Dev"
	[MISTRAL_API_KEY]="Mistral API Key Dev"
	# [MOONSHOT_API_KEY]="Moonshot API Key Dev"  # Disabled: PAYG — use claude-code-proxy for Kimi Coding Plan
	# [OPENAI_API_KEY]="OpenAI API Key Dev" # Disabled: use `codex login` ChatGPT OAuth instead — Codex plan includes Codex access
	[OPENCODE_API_KEY]="OpenCode API Key Dev"
	[OPENROUTER_API_KEY]="OpenRouter API Key Dev"
	[PERPLEXITY_API_KEY]="Perplexity API Key Dev"
	[PEXELS_API_KEY]="Pexels API Key Dev"
	[QDRANT_API_KEY]="Qdrant API Key Dev"
	[REPLICATE_API_KEY]="Replicate API Token Dev"
	[SAMBANOVA_API_KEY]="Sambanova API Token Dev"
	[SERPAPI_API_KEY]="SerpApi API Key Dev"
	[SKILL_SIGNER_KEY_ID]="GPG Skill Signer"
	[SLASHGPT_ENV_WEBPILOT_UID]="Webpilot UID Dev"
	[STEPFUN_API_KEY]="StepFun API Key Dev"
	[SUPERMEMORY_CC_API_KEY]="Supermemory API Key Dev"
	[SUPERSET_SECRET_KEY]="Apache Superset Secret Dev"
	[TAVILY_API_KEY]="Taviliy API Key Dev"
	[TELEGRAM_BOT_TOKEN]="Telegram Bot Token Dev"
	[TINFOIL_API_KEY]="Tinfoil API Key Dev"
	[UNBOUND_API_KEY]="Unbound API Key Dev"
	[WEBUI_API_KEY]="Open WebUI API Key Dev"
	[WEBUI_SECRET_KEY]="Open WebUI Secret Key Dev"
	[Z_AI_API_KEY]="Z.ai API Key Dev"
	# Apple codesigning — required for electron-builder DMG packaging (yarn build:mwl).
	# Create item "Apple Developer Codesigning Dev" in DevOps vault with fields:
	#   apple id            → Apple ID email (from "Apple" item: appleId field)
	#   app specific password → generate at appleid.apple.com > Sign-In & Security > App-Specific Passwords
	#   team id             → Developer Team ID (OU field of cert subject, or developer.apple.com/account)
	#   certificate p12 base64 → base64-encoded PKCS#12 export of Developer ID Application cert
	#   certificate password → password chosen when exporting the p12
	# To populate: op item create --category login --title "Apple Developer Codesigning Dev" \
	#   --vault DevOps "apple id[text]=$(op item get Apple --fields appleId)" \
	#   "app specific password[concealed]=<from appleid.apple.com>" \
	#   "team id[text]=<TEAM_ID>" \
	#   "certificate p12 base64[concealed]=<base64 /path/to/cert.p12>" \
	#   "certificate password[concealed]=<p12 export password>"
	[APPLE_ID]="Apple Developer Codesigning Dev"
	[APPLE_APP_SPECIFIC_PASSWORD]="Apple Developer Codesigning Dev"
	[APPLE_TEAM_ID]="Apple Developer Codesigning Dev"
	[CSC_LINK]="Apple Developer Codesigning Dev"
	[CSC_KEY_PASSWORD]="Apple Developer Codesigning Dev"
	# [CIVITAI_TOKEN]="Civitai API Key Dev"
	# [DIGITALOCEAN_ACCESS_TOKEN]="DigitalOcean Personal Access Token"
	# [GITHUB_TOKEN]="GitHub Personal Access Token" # do not use, overrides gh auth login
	# [GOOGLE_AI_API_KEY]="Google Gemini API Key Dev" # used by zed
	# [LOCALSTACK_API_KEY]="LocalStack API Key"

)

# A subscription check where you should not use the key but the subscription.
# When the matching env var is set, the key is NOT loaded from 1Password.
# - ANTHROPIC_MAX=true     → Claude Max plan (claude /login) covers Claude Code
# - GEMINI_OAUTH=true      → Gemini OAuth (gemini auth login) covers Gemini CLI
# - CODEX_CHATGPT=true     → ChatGPT OAuth (codex login) covers Codex CLI
# These OAuth logins are preferred because API keys OVERRIDE OAuth credentials in
# the respective CLIs, causing calls to bill against API quotas instead of plans.
# WARNING: Never add ANTHROPIC_API_KEY or ANTHROPIC_API_KEY_REAL (or any variant) here
# without the ANTHROPIC_MAX disable guard. Setting ANY Anthropic API key in the environment
# while on Claude Max plan causes: (1) Claude Code to switch from OAuth → API key billing
# (PAYG charges instead of Max plan), (2) child processes (claude-mem bun worker, LiteLLM)
# to inherit the key and trigger 1Password prompts when resolving op:// references.
declare -A OP_API_DISABLE+=(
	[ANTHROPIC_API_KEY]="ANTHROPIC_MAX"
	[ANTHROPIC_API_KEY_REAL]="ANTHROPIC_MAX"
	[GEMINI_API_KEY]="GEMINI_OAUTH"
	[GOOGLE_API_KEY]="GEMINI_OAUTH"
	[OPENAI_API_KEY]="CODEX_CHATGPT"
)

# the field where the token lives in the item
# add spaces around the "-"
# aws does not quite work because it needs two keys
# but normally we do not use this and use sso and
# apply special fixup later to add the ID
# note that Local stack is moving to auth tokens
# so auth token should be changed to when the plugin changes in 1password
declare -A OP_API_FIELD+=(

	[ANTHROPIC_API_KEY]="api key"
	[ANTHROPIC_API_KEY_REAL]="api key"
	[AWS_ACCESS_KEY_ID]="access key id"
	[AWS_SECRET_ACCESS_KEY]="secret access key"
	[BRAVE_SEARCH_API_KEY]="api key"
	[BROWSERBASE_API_KEY]="api key"
	[BROWSERBASE_PROJECT_ID]="project id"
	[BROWSERLESS_API_TOKEN]="api key" # yes this is correct — mulmocast names it token not key
	[CEREBRAS_API_KEY]="api key"
	[COMFYUI_API_KEY]="api key"
	[DASHSCOPE_API_KEY]="api key"
	[DEEPSEEK_API_KEY]="api key"
	[DISCORD_BOT_TOKEN]="api token"
	[ELEVENLABS_API_KEY]="api key"
	[EXA_API_KEY]="api key"
	[FAL_KEY]="api key"
	[FIRECRAWL_API_KEY]="api key"
	[GEMINI_API_KEY]="api key"
	[GITHUB_TOKEN_CLASSIC]="token" # must be named 'token' for op plugin gh compatibility
	[GOOGLE_MAPS_API_KEY]="api key"
	[GROQ_API_KEY]="api key"
	[HF_TOKEN]="user access token"
	[KAGI_API_KEY]="api key"
	[LAMINI_API_TOKEN]="api token"
	[LITELLM_MASTER_KEY]="auth token"
	[MCPO_API_KEY]="api key"
	[MEM0_API_KEY]="api key"
	[MINIMAX_API_KEY]="MiniMax API Key Dev"
	[MISTRAL_API_KEY]="api key"
	# [MOONSHOT_API_KEY]="api key"  # Disabled: PAYG — use claude-code-proxy for Kimi Coding Plan
	[OPENAI_API_KEY]="api key"
	[OPENCODE_API_KEY]="api key"
	[OPENROUTER_API_KEY]="key"
	[PERPLEXITY_API_KEY]="api key"
	[PEXELS_API_KEY]="api key"
	[QDRANT_API_KEY]="api key"
	[REPLICATE_API_KEY]="api token"
	[SAMBANOVA_API_KEY]="api token"
	[SERPAPI_API_KEY]="api key"
	[SKILL_SIGNER_KEY_ID]="Key Id"
	[SLASHGPT_ENV_WEBPILOT_UID]=key
	[STEPFUN_API_KEY]="interface key"
	[SUPERMEMORY_CC_API_KEY]="api key"
	[SUPERSET_SECRET_KEY]="api key"
	[TAVILY_API_KEY]="api key"
	[TELEGRAM_BOT_TOKEN]="api token"
	[TINFOIL_API_KEY]="api key"
	[UNBOUND_API_KEY]="api key"
	[WEBUI_API_KEY]="api key"
	[WEBUI_SECRET_KEY]="secret key"
	[Z_AI_API_KEY]="api key"
	[APPLE_ID]="apple id"
	[APPLE_APP_SPECIFIC_PASSWORD]="app specific password"
	[APPLE_TEAM_ID]="team id"
	[CSC_LINK]="certificate p12 base64"
	[CSC_KEY_PASSWORD]="certificate password"

	[default]="api key"
	# [CIVITAI_TOKEN]="api key"
	# [DIGITALOCEAN_ACCESS_TOKEN]=token
	# [GITHUB_TOKEN]=token
	# [LOCALSTACK_API_KEY]="api key"

)
# Which vault, the shared ones are in DevOps, personal in Private
# Only exceptations are needed here if it is not in $OP_API_VAULT_DEFAULT
# turn off github token as it confuses gh

declare -A OP_API_VAULT=(

	[ANTHROPIC_API_KEY]="DevOps"
	[ANTHROPIC_API_KEY_REAL]="DevOps"
	[AWS_ACCESS_KEY_ID]="DevOps"
	[AWS_SECRET_ACCESS_KEY]="DevOps"
	[BRAVE_SEARCH_API_KEY]="DevOps"
	[BROWSERBASE_API_KEY]="DevOps"
	[BROWSERBASE_PROJECT_ID]="DevOps"
	[BROWSERLESS_API_TOKEN]="DevOps"
	[CEREBRAS_API_KEY]="DevOps"
	[COMFYUI_API_KEY]="DevOps"
	[DASHSCOPE_API_KEY]="DevOps"
	[DEEPSEEK_API_KEY]="DevOps"
	[DISCORD_BOT_TOKEN]="Private"
	[ELEVENLABS_API_KEY]="DevOps"
	[FAL_KEY]="DevOps"
	[FIRECRAWL_API_KEY]="DevOps"
	[GEMINI_API_KEY]="DevOps"
	[GITHUB_TOKEN_CLASSIC]="Private"
	[GOOGLE_API_KEY]="DevOps"
	[GOOGLE_MAPS_API_KEY]="DevOps"
	[GROQ_API_KEY]="DevOps"
	[HF_TOKEN]="DevOps"
	[KAGI_API_KEY]="DevOps"
	[LAMINI_API_TOKEN]="DevOps"
	[LITELLM_MASTER_KEY]="DevOps"
	[MCPO_API_KEY]="DevOps"
	[MEM0_API_KEY]="DevOps"
	[MINIMAX_API_KEY]="DevOps"
	[MISTRAL_API_KEY]="DevOps"
	# [MOONSHOT_API_KEY]="DevOps"  # Disabled: PAYG — use claude-code-proxy for Kimi Coding Plan
	[OPENAI_API_KEY]="DevOps"
	[OPENCODE_API_KEY]="DevOps"
	[OPENROUTER_API_KEY]="DevOps"
	[PERPLEXITY_API_KEY]="DevOps"
	[PEXELS_API_KEY]="DevOps"
	[QDRANT_API_KEY]="DevOps"
	[REPLICATE_API_KEY]="DevOps"
	[SAMBANOVA_API_KEY]="DevOps"
	[SERPAPI_API_KEY]="DevOps"
	[APPLE_ID]="DevOps"
	[APPLE_APP_SPECIFIC_PASSWORD]="DevOps"
	[APPLE_TEAM_ID]="DevOps"
	[CSC_LINK]="DevOps"
	[CSC_KEY_PASSWORD]="DevOps"
	[SKILL_SIGNER_KEY_ID]="DevOps"
	[SLASHGPT_ENV_WEBPILOT_UID]="DevOps"
	[STEPFUN_API_KEY]="DevOps"
	[SUPERMEMORY_CC_API_KEY]="DevOps"
	[SUPERSET_SECRET_KEY]="DevOps"
	[TAVILY_API_KEY]="DevOps"
	[TELEGRAM_BOT_TOKEN]="Private"
	[TINFOIL_API_KEY]="DevOps"
	[UNBOUND_API_KEY]="DevOps"
	[WEBUI_API_KEY]="DevOps"
	[WEBUI_SECRET_KEY]="DevOps"
	[Z_AI_API_KEY]="DevOps"

	[default]="DevOps"
	# [CIVITAI_TOKEN]="Civitai API Key Dev"
	# [DIGITALOCEAN_ACCESS_TOKEN]="Private"
	# [GITHUB_TOKEN]="DevOps"
	# [LOCALSTACK_API_KEY]="Private"🤽‍♂️

)

declare -A OP_API_KEY_EQUIVALENT+=(
	[ZHIPU_API_KEY]=Z_AI_API_KEY
	[GOOGLE_AI_API_KEY]=GEMINI_API_KEY
	# ANTHROPIC_API_KEY is NOT set here — make ai-run sets it equal to LITELLM_MASTER_KEY
	# so Claude Code passes LiteLLM's auth gate. Setting it in the shell profile would
	# override the make target and confuse Claude Code when LiteLLM is not running.

)

log_verbose "OP_API_FIELD:${OP_API_FIELD[*]}"
log_verbose "OP_API_FIELD[AN]:${OP_API_FIELD[ANTHROPIC_API_KEY]}"
# this creates a ./.op directory in the CWD so make sure we are at HOME

WORKING_DIR="$PWD"
PUSHED=false
if $FORCE || $OP_API_INIT; then
	if ! pushd "$HOME" >/dev/null; then
		log_warning "Could not go to HOME $HOME will create .op in $CWD"
		PUSHED=true
	fi
	for PLUG in "${PLUGIN[@]}"; do
		log_verbose "Installing $PLUG"
		op plugin init "$PLUG"
	done
fi

if $PUSHED && ! popd >/dev/null; then
	log_warning "Could not return to execution directory $WORKING_DIR"
fi

# signin is now sticky by default and my.1password.com has multiple
# accounts and no way to pick so disable this
# log_verbose "Installing auto login"
# for PROFILE in "" "$(config_profile_zsh)"; do
# 	if ! config_mark "$PROFILE"; then
# 		config_add "$PROFILE" <<-EOF
# 			# shellcheck disable=SC2086
# 			if command -v op >/dev/null && [ -n "${OP_SESSION+n}" ]; then
# 			eval "$(op signin)"; fi
# 	EOF
# 	fi
# done

# usage: 1password_export [profile file]
1password_export() {
	local profile_file="${1:-$config_profile}"
	log_verbose "1password export to file $profile_file"
	log_verbose "indices: ${!OP_API_ITEM[*]}"
	log_verbose "values: ${OP_API_ITEM[*]}"

	log_verbose "Plan/OAuth flags: do not load API keys if the matching plan login is active"
	config_add "$profile_file" <<-EOF
		# note that you need cat <<'EOF' because in a $() the EOF is captured by the
		# subshell
		echo "if any 1Password errors then no secrets are injected so make sure keys are correct"
		eval "\$(cat <<'EOF' | op inject
		# Plan/OAuth flags — set to true when using the subscription login rather than an API key.
		# When set, install-1password.sh skips loading the corresponding API key from 1Password,
		# and the respective CLI uses its stored OAuth credentials instead.
		export ANTHROPIC_MAX=true     # claude /login — Claude Max plan covers Claude Code
		export GEMINI_OAUTH=true      # gemini auth login — Google account / Gemini plan
		export CODEX_CHATGPT=true     # codex login — ChatGPT plan covers Codex CLI
		if ! command -v claude >/dev/null || ! $ANTHROPIC_MAX; then
			# [[ -v ANTHROPIC_API_KEY ]] || export "ANTHROPIC_API_KEY"="$(op item get "Anthropic API Key Dev" --fields "api key" --vault "DevOps" --reveal)"
			[[ -v ANTHROPIC_API_KEY ]] || export ANTHROPIC_API_KEY="op://<vault>/Anthropic API Key Dev/api key"
		fi
	EOF

	for op_api_index in "${!OP_API_ITEM[@]}"; do
		log_verbose "index $op_api_index"
		log_verbose "item ${OP_API_ITEM[$op_api_index]}"
		log_verbose "field ${OP_API_FIELD[$op_api_index]}"
		# https://stackoverflow.com/questions/3601515/how-to-check-if-a-variable-is-set-in-bash
		# do not overwrite if a key already exists
		# we are using bash syntax here since you can't put interactive stuff in
		# .profile
		# if you are going to use a shared vault then add this
		#			--account "$OP_API_ACCOUNT"
		disable_env="${OP_API_DISABLE[$op_api_index]:-}"
		if [[ -n $disable_env ]]; then
			config_add <<-EOF
				if [[ -v $disable_env ]]; then
			EOF
		fi

		# need this warning since not all items are in DevOps
		if [[ ${OP_API_VAULT[$op_api_index]} == "Private" ]]; then
			log_verbose "Private vault keys ${OP_API_ITEM[$op_api_index]} must be present"
		fi

		config_add "$profile_file" <<-EOF
			# use op inject as it is faster and new
			# [[ -v $op_api_index ]] || \\
				# export "$op_api_index"="\$(op item get "${OP_API_ITEM[$op_api_index]}" \\
					# --fields "${OP_API_FIELD[$op_api_index]:-$OP_API_KEY_DEFAULT}" --vault "${OP_API_VAULT[$op_api_index]:-$OPI_API_VAULT_DEFAULT}" \\
					# --reveal)"
			[[ -v $op_api_index ]] || \\
				export "$op_api_index=op://${OP_API_VAULT[$op_api_index]:-$OPI_API_VAULT_DEFAULT}/${OP_API_ITEM[$op_api_index]:-$OP_API_KEY_DEFAULT}/${OP_API_FIELD[$op_api_index]:-"api key"}"

		EOF
		if [[ -n $disable_env ]]; then
			config_add "$profile_file" <<-EOF
				fi
			EOF
		fi
	done

	config_add "$profile_file" <<-INSERTEOF
		EOF
		)"
	INSERTEOF

	log_verbose "Adding key equivalents"
	for op_api_index in "${!OP_API_KEY_EQUIVALENT[@]}"; do
		config_add "$profile_file" <<-EOF
			$op_api_index="\"\$${OP_API_KEY_EQUIVALENT[$op_api_index]}\""
		EOF
	done

}

if $DIRENV_PROFILE; then
	log_verbose "Install these in the universal export for the user"
	log_verbose "Installing in direnv is slow"
	touch "$DIRENV_PATH"
	if ! config_mark "$DIRENV_PATH"; then
		1password_export "$DIRENV_PATH"
	fi
fi

# shell too for each)
# since the 1password op needs user input we cannot put in the .profile
log_verbose "Add bash and zsh completions"
if ! config_mark "$(config_profile_nonexportable)"; then
	config_add "$(config_profile_nonexportable)" <<-EOF
		# shellcheck disable=SC1090
		source <(op completion bash)
		if [[ -e \$HOME/.config/op/plugins.sh ]]; then . "\$HOME/.config/op/plugins.sh"; fi
	EOF
	if $SHELL_PROFILE; then
		config_add "$(config_profile_nonexportable)" <<-EOF
			# only run in a true interactive shell — bun and Claude Code hook subprocesses
			# spawn via \$SHELL -lc (login but not interactive), so [[ -o interactive ]] is
			# false for them. [[ -t 1 ]] was insufficient: some non-interactive login shells
			# have a tty. Also guard with _TNE_SECRETS_LOADED to prevent re-injection.
			if [[ -o interactive ]] && [[ -z "\${_TNE_SECRETS_LOADED:-}" ]]; then
			export _TNE_SECRETS_LOADED=1
		EOF
		log_verbose "adding 1password_export"
		1password_export "$(config_profile_nonexportable)"
		config_add "$(config_profile_nonexportable)" <<-EOF
			fi
		EOF
	fi

fi

# assuming oh-my-zsh is installed
if ! config_mark "$(config_profile_nonexportable_zsh)"; then
	config_add "$(config_profile_nonexportable_zsh)" <<-EOF
		if [[ -e \$HOME/.config/op/plugins.sh ]]; then . "\$HOME/.config/op/plugins.sh"; fi
	EOF
	config_add "$(config_profile_nonexportable_zsh)" <<-EOF
		plugins+=(1password)
	EOF

	if $SHELL_PROFILE; then
		config_add "$(config_profile_nonexportable_zsh)" <<-EOF
			# only run in a true interactive shell — bun and Claude Code hook subprocesses
			# spawn via \$SHELL -lc (login but not interactive), so [[ -o interactive ]] is
			# false for them. [[ -t 1 ]] was insufficient: some non-interactive login shells
			# have a tty. Also guard with _TNE_SECRETS_LOADED to prevent re-injection.
			if [[ -o interactive ]] && [[ -z "\${_TNE_SECRETS_LOADED:-}" ]]; then
			export _TNE_SECRETS_LOADED=1
		EOF
		log_verbose "adding 1password_export"
		1password_export "$(config_profile_nonexportable_zsh)"
		config_add "$(config_profile_nonexportable_zsh)" <<-EOF
			fi
		EOF
	fi

fi

# https://developer.1password.com/docs/cli/get-started/#step-2-turn-on-the-1password-desktop-app-integration
log_verbose "login to 1Password"
if ! op signin 2>/dev/null; then
	log_warning "op signin failed (may need interactive 1Password approval)"
	log_warning "  Run manually: op signin"
fi

log_verbose "Add .ssh/config settings for 1Password"
# need the forward agent so the 1Password goes there
if ! config_mark "$SSH_CONFIG"; then
	config_add "$SSH_CONFIG" <<-EOF
		Host *
			IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
			XAuthLocation /opt/X11/bin/xauth
			ForwardX11Timeout 596h
			# https://docs.github.com/en/authentication/connecting-to-github-with-ssh/using-ssh-agent-forwarding
			ForwardAgent Yes
	EOF
fi

if $SSH_SIGNING_KEY; then
	# This signing not working for ubuntu
	# https://docs.github.com/en/authentication/managing-commit-signature-verification/telling-git-about-your-signing-key
	log_verbose "use ssh key for signing commits"
	git config --global gpg.format ssh
	# disable because op returns a double quoted string
	# shellcheck disable=SC2046
	log_verbose "add signing key"
	# FIX this only adds the first id_ed25519
	git config --global user.signingkey "$(op item get "GitHub SSH Key" --fields "public key" --reveal)"
	if in_os mac; then
		# log_verbose "add 1password as app"
		# git config --global 'gpg "ssh".program' "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
		git config --global gpg.ssh.program "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
	fi
	# a bug so do not enable
	log_verbose "enable signing"
	git config --global commit.gpgsign true
fi
