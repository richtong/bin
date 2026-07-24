#!/usr/bin/env bash
# vim: sw=4 ts=4 noet:
## Swap the tne-plugins marketplace source between the real main (GitHub) and
## the local dev branch checked out in the tne-plugins repo, then reinstall
## so the plugin cache picks up the switch.
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail

TNE_PLUGINS_DIR="${TNE_PLUGINS_DIR:-$HOME/ws/git/src/sys/tne-plugins}"
TNE_DEV_BRANCH="${TNE_DEV_BRANCH:-dev-${USER:-$(whoami)}}"
TNE_DEV_WORKTREE="$TNE_PLUGINS_DIR/.worktree/$TNE_DEV_BRANCH"

usage() {
	echo "usage: $(basename "$0") main|dev" >&2
	exit 1
}

[[ $# -eq 1 ]] || usage

# `claude plugin marketplace add` merges into the existing entry rather than
# replacing it, so switching source type (github <-> directory) leaves stale
# fields (e.g. a leftover "path") — remove the entry first so each switch
# starts clean.
claude plugin marketplace remove tne-plugins 2>/dev/null || true

TNE_DEV_BRANCH_STATE="$HOME/.config/tne/dev-branch"

case "$1" in
main)
	claude plugin marketplace add tne-ai/tne-plugins --scope user
	rm -f "$TNE_DEV_BRANCH_STATE"
	;;
dev)
	[[ -d "$TNE_DEV_WORKTREE" ]] || {
		echo "no worktree at $TNE_DEV_WORKTREE — run:" >&2
		echo "  git -C $TNE_PLUGINS_DIR worktree add .worktree/$TNE_DEV_BRANCH $TNE_DEV_BRANCH" >&2
		exit 1
	}
	claude plugin marketplace add "$TNE_DEV_WORKTREE" --scope user
	mkdir -p "$(dirname "$TNE_DEV_BRANCH_STATE")"
	echo "$TNE_DEV_BRANCH" >"$TNE_DEV_BRANCH_STATE"
	;;
*)
	usage
	;;
esac

claude plugin install tne@tne-plugins
echo "Switched to $1 — restart Claude Code to load it."
