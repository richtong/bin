#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Run OAuth / login flows for AI provider CLI tools.
##
## Run once per machine or after token expiry.
## NOT called from install-ai.sh — requires an interactive terminal for OAuth.
##
## Providers:
##   claude   — claude /login
##   kimi     — claude-code-proxy kimi auth login
##   gemini   — cliproxyapi -login  (Google OAuth → ~/.cli-proxy-api/)
##   codex    — cliproxyapi -codex-login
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

PROVIDER="${PROVIDER:-all}"

OPTIND=1
while getopts "hdvfp:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Run OAuth / login flows for AI provider CLI tools
			usage: $SCRIPTNAME [ flags ]
			flags:
			       -h help
			       -d $($DEBUGGING && echo "no ")debugging
			       -v $($VERBOSE && echo "not ")verbose
			       -f $($FORCE && echo "do not ")force re-auth even if token appears valid
			       -p PROVIDER  provider to auth (default: all)
			                    one of: claude, kimi, gemini, codex
			NOTE: This script requires an interactive terminal. It is NOT called
			      automatically from install-ai.sh — run it manually once per
			      machine or after token expiry.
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
	p)
		PROVIDER="$OPTARG"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh

# ── Helper: print a prominent step header ────────────────────────────────────
_auth_header() {
	echo ""
	echo "════════════════════════════════════════════════════════════════"
	echo "  $*"
	echo "════════════════════════════════════════════════════════════════"
}

# ── claude /login ─────────────────────────────────────────────────────────────
if [[ "$PROVIDER" == "all" || "$PROVIDER" == "claude" ]]; then
	_auth_header "STEP: claude /login"
	echo "  This opens the Anthropic OAuth page in your browser."
	echo "  Sign in with your Anthropic account to authorise Claude Code."
	echo ""
	if command -v claude >/dev/null 2>&1; then
		claude /login
		log_verbose "claude /login complete"
	else
		log_warning "claude not found — install Claude Code first: https://claude.ai/download"
	fi
fi

# ── claude-code-proxy kimi auth login ────────────────────────────────────────
if [[ "$PROVIDER" == "all" || "$PROVIDER" == "kimi" ]]; then
	_auth_header "STEP: claude-code-proxy kimi auth login"
	echo "  This authenticates the Kimi (Moonshot AI) provider."
	echo "  You may be prompted for an API key or OAuth flow."
	echo ""
	if command -v claude-code-proxy >/dev/null 2>&1; then
		claude-code-proxy kimi auth login
		log_verbose "claude-code-proxy kimi auth login complete"
	else
		log_warning "claude-code-proxy not found — install via: brew install raine/claude-code-proxy/claude-code-proxy"
	fi
fi

# ── cliproxyapi -login (Gemini / Google OAuth) ────────────────────────────────
if [[ "$PROVIDER" == "all" || "$PROVIDER" == "gemini" ]]; then
	_auth_header "STEP: cliproxyapi -login  (Gemini — Google OAuth)"
	echo "  This opens the Google OAuth page in your browser."
	echo "  Sign in with the Google account that has Gemini API access."
	echo "  Auth tokens are stored in ~/.cli-proxy-api/"
	echo "  When prompted to select a provider, choose option 2 (Gemini)."
	echo ""
	if command -v cliproxyapi >/dev/null 2>&1; then
		echo "2" | cliproxyapi -login
		log_verbose "cliproxyapi -login (gemini) complete"
	else
		log_warning "cliproxyapi not found — install via: brew install cliproxyapi"
	fi
fi

# ── cliproxyapi -codex-login (OpenAI Codex) ──────────────────────────────────
if [[ "$PROVIDER" == "all" || "$PROVIDER" == "codex" ]]; then
	_auth_header "STEP: cliproxyapi -codex-login  (OpenAI Codex)"
	echo "  This authenticates the OpenAI Codex provider."
	echo "  You will be prompted to sign in with your OpenAI account."
	echo ""
	if command -v cliproxyapi >/dev/null 2>&1; then
		cliproxyapi -codex-login
		log_verbose "cliproxyapi -codex-login complete"
	else
		log_warning "cliproxyapi not found — install via: brew install cliproxyapi"
	fi
fi

log_verbose "install-ai-auth.sh complete for provider: $PROVIDER"
