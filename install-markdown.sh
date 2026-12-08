#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Markdown utilities
## https://github.com/thlorenz/doctoc
## There are two markdownlinters mdl is ruby and markdown-cli is from node
##
##@author Rich Tong
##@returns 0 on success
#
# To enable compatibility with bashdb instead of set -e
# https://marketplace.visualstudio.com/items?itemName=rogalmic.bash-debug
# use the trap on ERR
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"

PIPX_PYTHON="${PIPX_PYTHON:-3.12}"

OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvp:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Markdown utilities
			    usage: $SCRIPTNAME [ flags ]
			                flags:
				   -h help
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
				   -p Python version for pipx (default: $PIPX_PYTHON)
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
	p)
		PIPX_PYTHON="$OPTARG"
		;;
	*)
		echo "not flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-util.sh

# doctoc replaced by markdown-toc which hides the toc unless needed
# doctoc - https://github.com/thlorenz/doctoc summarize all markdown files and
# creates a table of contents which is useful for standalone README.md
# but use mkdocs for bigger README is recommended
# markdownlint-cli2 now has brew package so use that
# log_verbose "installing doctoc"
# doctoc
# NPM+=(
# )
# We want to allow splitting by white space for packages
#shellcheck disable=SC2086
# npm_install -g "${NPM[@]}"

log_verbose "Note: install-lint.sh installed mdformat-ruff and can use as mdformat"

# https://github.com/igorshubovych/markdownlint-cli
log_verbose "Installing markdownlint-cli the nodejs version as markdownlint"
log_verbose "Use with repo: pointed to https://github.com/igorshubovych/markdownlint-cli"
log_verbose "Install markdown which is basic markdown processor"
# https://github.com/DavidAnson/markdownlint-cli2/issues/6
# cli2 is supposed to be faster used by nvim
# markdown-toc generates a toc like doctotoc for lazyvim
# injects the toc at the comment
# <!-- toc -->
# Will replace the toc if it sees <!-- tocstop -->
PACKAGE+=(
	duti
	markdown
	markdownlint-cli
	markdownlint-cli2
	markdown-toc
	pango
)

package_install "${PACKAGE[@]}"

# ── MarkText + Zettlr install ────────────────────────────────────────────────
# MarkText: preferred markdown editor. https://github.com/marktext/marktext
# Zettlr:   secondary editor — hot-link clicking, Zettelkasten workflows.
#            https://www.zettlr.com
# Both are unsigned on macOS Tahoe 26 — quarantine cleared after install.
MARKTEXT_APP="/Applications/MarkText.app"
ZETTLR_APP="/Applications/Zettlr.app"

# mark-text is now deprecated
if [[ $OSTYPE =~ darwin ]]; then
	# if [[ -d "$MARKTEXT_APP" ]]; then
	# 	log_verbose "MarkText already installed"
	# else
	# 	brew install --cask mark-text || log_warning "MarkText: brew cask install failed — install manually from https://github.com/marktext/marktext/releases"
	# fi
	if [[ -d "$ZETTLR_APP" ]]; then
		log_verbose "Zettlr already installed"
	else
		brew install --cask zettlr || log_warning "Zettlr: brew cask install failed — install manually from https://www.zettlr.com/download"
	fi

	# macOS Tahoe 26: right-click → Open bypass removed. Clear quarantine
	# idempotently on every run — xattr -dr is a no-op if already absent.
	for _app in "$MARKTEXT_APP" "$ZETTLR_APP"; do
		if [[ -d "$_app" ]]; then
			sudo xattr -dr com.apple.quarantine "$_app" 2>/dev/null || true
		fi
	done
fi

# Install global markdownlint config to $HOME if not already present
# This provides sane defaults (no line-length on tables/headings/code,
# disable bare-URL and table-column-style checks that conflict with prettier)
MARKDOWNLINT_CONFIG="$HOME/.markdownlint.yaml"
MARKDOWNLINT_BASE="$SCRIPT_DIR/../lib/markdownlint.base.yaml"
if [[ -f "$MARKDOWNLINT_BASE" ]]; then
	if [[ ! -f "$MARKDOWNLINT_CONFIG" ]] || ! diff -q "$MARKDOWNLINT_BASE" "$MARKDOWNLINT_CONFIG" >/dev/null 2>&1; then
		log_verbose "Installing global markdownlint config to $MARKDOWNLINT_CONFIG"
		cp "$MARKDOWNLINT_BASE" "$MARKDOWNLINT_CONFIG"
	else
		log_verbose "Global markdownlint config already up to date"
	fi
fi

# Install global markdownlint-cli2 config to $HOME
# markdownlint-cli2 (used by pre-commit hooks) looks for .markdownlint-cli2.yaml
# which is a DIFFERENT file from .markdownlint.yaml
MARKDOWNLINT_CLI2_CONFIG="$HOME/.markdownlint-cli2.yaml"
MARKDOWNLINT_CLI2_BASE="$SCRIPT_DIR/../lib/markdownlint-cli2.base.yaml"
if [[ -f "$MARKDOWNLINT_CLI2_BASE" ]]; then
	if [[ ! -f "$MARKDOWNLINT_CLI2_CONFIG" ]] || ! diff -q "$MARKDOWNLINT_CLI2_BASE" "$MARKDOWNLINT_CLI2_CONFIG" >/dev/null 2>&1; then
		log_verbose "Installing global markdownlint-cli2 config to $MARKDOWNLINT_CLI2_CONFIG"
		cp "$MARKDOWNLINT_CLI2_BASE" "$MARKDOWNLINT_CLI2_CONFIG"
	else
		log_verbose "Global markdownlint-cli2 config already up to date"
	fi
fi

# Set MarkText as the default editor for all markdown file types
# MarkText (com.github.marktext.marktext) is the preferred markdown editor.
# Falls back to Zettlr (com.zettlr.app) if MarkText is not installed.
# duti uses UTI (Uniform Type Identifier) and file extensions.
# https://github.com/moretension/duti
if command -v duti >/dev/null 2>&1; then
	# Prefer MarkText; fall back to Zettlr
	if open -Ra "MarkText" 2>/dev/null; then
		MARKDOWN_BUNDLE_ID="com.github.marktext.marktext"
		log_verbose "Setting MarkText as default editor for markdown files"
	else
		MARKDOWN_BUNDLE_ID="com.zettlr.app"
		log_verbose "MarkText not found — setting Zettlr as default editor for markdown files"
	fi
	# markdown + structured text extensions handled by MarkText
	MARKTEXT_EXTENSIONS=(
		# markdown
		.md
		.markdown
		.mdown
		.mkdn
		.mkd
		.mdwn
		.mdtxt
		.mdtext
		.rmd
		# structured data — MarkText opens these as plain text with syntax awareness
		.yaml
		.yml
		.json
		.toml
	)
	for ext in "${MARKTEXT_EXTENSIONS[@]}"; do
		log_verbose "Setting $MARKDOWN_BUNDLE_ID as default for $ext"
		duti -s "$MARKDOWN_BUNDLE_ID" "$ext" all 2>/dev/null || true
	done
	# Also set for the net.daringfireball.markdown UTI if available
	duti -s "$MARKDOWN_BUNDLE_ID" net.daringfireball.markdown all 2>/dev/null || true
	# public.yaml-source, public.json UTIs
	duti -s "$MARKDOWN_BUNDLE_ID" public.yaml-source all 2>/dev/null || true
	duti -s "$MARKDOWN_BUNDLE_ID" public.json all 2>/dev/null || true
	# Note: not setting public.plain-text as that would override the default for .txt files
fi

PYTHON_PACKAGE+=(
	marker-pdf # pdf to markdown https://github.com/VikParuchuri/marker
)

log_verbose "pipx install ${PYTHON_PACKAGE[*]} with $PIPX_PYTHON"
pipx_install -p "$PIPX_PYTHON" "${PYTHON_PACKAGE[@]}"

# only using markdownlint-cli2 now
# https://dev.to/jonasbn/blog-post-markdownlint-24ig
# log_verbose "Installing markdownlint the ruby version as mdl for compatibility"
# https://github.com/markdownlint/markdownlint/blob/master/.pre-commit-hooks.yaml
# log_verbose "compatible with pre-commit with entrypoint mdl"
# "$SCRIPT_DIR/install-ruby.sh"
# gem_install mdl
