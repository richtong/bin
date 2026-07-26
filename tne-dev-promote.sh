#!/usr/bin/env bash
# vim: sw=4 ts=4 noet:
## Explicitly promote the tne-plugins dev branch (e.g. dev-rich) to main.
## This is the ONLY sanctioned path from dev branch -> main: opens (or reuses)
## a PR and squash-merges it, using the same two-account approval fallback
## used elsewhere in this repo. Never run implicitly -- only on explicit
## user command ("promote dev-rich to main").
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail

TNE_PLUGINS_DIR="${TNE_PLUGINS_DIR:-$HOME/ws/git/src/sys/tne-plugins}"
TNE_DEV_BRANCH="${TNE_DEV_BRANCH:-dev-${USER:-$(whoami)}}"
TARGET_BRANCH="${TARGET_BRANCH:-main}"
OPS_USER="${OPS_USER:-tne-ops}"

echo "==> promoting $TNE_DEV_BRANCH -> $TARGET_BRANCH in $TNE_PLUGINS_DIR"

git -C "$TNE_PLUGINS_DIR" fetch origin "$TNE_DEV_BRANCH" "$TARGET_BRANCH"

PR_NUMBER=$(gh pr list --repo tne-ai/tne-plugins \
	--head "$TNE_DEV_BRANCH" --base "$TARGET_BRANCH" \
	--state open --json number --jq '.[0].number' || true)

if [[ -z "$PR_NUMBER" ]]; then
	echo "==> no open PR $TNE_DEV_BRANCH -> $TARGET_BRANCH, creating one"
	PR_URL=$(gh pr create --repo tne-ai/tne-plugins \
		--head "$TNE_DEV_BRANCH" --base "$TARGET_BRANCH" \
		--title "chore(promote): $TNE_DEV_BRANCH -> $TARGET_BRANCH" \
		--body "Explicit promotion of accumulated dev-branch work to $TARGET_BRANCH.")
	PR_NUMBER=$(basename "$PR_URL")
fi

echo "==> merging PR #$PR_NUMBER"

if gh pr merge --repo tne-ai/tne-plugins --squash --delete-branch=false "$PR_NUMBER"; then
	echo "==> merged (standard)"
elif gh pr merge --repo tne-ai/tne-plugins --squash --delete-branch=false --admin "$PR_NUMBER"; then
	echo "==> merged (admin override)"
else
	echo "==> standard/admin merge blocked, trying two-account approval via $OPS_USER"
	gh auth switch --user "$OPS_USER"
	gh pr review --repo tne-ai/tne-plugins --approve "$PR_NUMBER"
	gh auth switch --user "${USER:-$(whoami)}"
	gh pr merge --repo tne-ai/tne-plugins --squash --delete-branch=false "$PR_NUMBER"
fi

echo "==> promotion complete: $TNE_DEV_BRANCH -> $TARGET_BRANCH (PR #$PR_NUMBER)"
