#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Unified script to rebase upstream changes and push to origin/upstream
## for git submodules. Supports two modes:
##
## Recursive mode (default): git submodule foreach --recursive on ALL submodules
## Explicit mode (-r "repo1 repo2"): loop over specific repos with pushd/popd
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
OPTIND=1
GITHUB_URL="${GITHUB_URL:-"git@github.com:"}"
UPSTREAM_REMOTE="${UPSTREAM_REMOTE:-upstream}"
UPSTREAM_DEFAULT="${UPSTREAM_DEFAULT:-main}"
ORIGIN_REMOTE="${ORIGIN_REMOTE:-origin}"
ORIGIN_DEFAULT="${ORIGIN_DEFAULT:-main}"
REPOS="${REPOS:-""}"
DEST_REPO_PATH="${DEST_REPO_PATH:-"$PWD"}"
FORCE_FLAG="${FORCE_FLAG:-false}"
DRY_RUN="${DRY_RUN:-""}"
DRY_RUN_ARG="${DRY_RUN_ARG:-""}"
DRY_RUN_FLAG="${DRY_RUN_FLAG:-false}"
export FLAGS="${FLAGS:-""}"
while getopts "hdvfnu:w:l:m:g:r:p:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Rebase upstream changes and push to origin/upstream for submodules.
			Default: recursive mode on all submodules (branches autodetected).
			With -r: explicit mode on listed repos (uses -w/-m branch defaults).

			    usage: $SCRIPTNAME [ flags ]
			    flags: -h help
			           -d debug $($DEBUGGING && echo "off" || echo "on")
			           -v verbose $($VERBOSE && echo "off" || echo "on")
			           -f force push (default: $FORCE_FLAG)
			           -n dry run (default: $DRY_RUN_FLAG)
			           -u upstream remote name (default: $UPSTREAM_REMOTE)
			           -w upstream default branch (default: $UPSTREAM_DEFAULT) [explicit mode]
			           -l origin remote name (default: $ORIGIN_REMOTE)
			           -m origin default branch (default: $ORIGIN_DEFAULT) [explicit mode]
			           -g git repo URL (default: $GITHUB_URL)
			           -r repos list - triggers explicit mode (default: recursive)
			           -p path to the repo (default: $DEST_REPO_PATH)
			    Note that repo names cannot have white space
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
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	f)
		FORCE_FLAG=true
		;;
	n)
		DRY_RUN_FLAG=true
		DRY_RUN_ARG="-$opt"
		DRY_RUN="echo"
		;;
	u)
		UPSTREAM_REMOTE="$OPTARG"
		;;
	w)
		UPSTREAM_DEFAULT="$OPTARG"
		;;
	l)
		ORIGIN_REMOTE="$OPTARG"
		;;
	m)
		ORIGIN_DEFAULT="$OPTARG"
		;;
	g)
		GITHUB_URL="$OPTARG"
		;;
	r)
		REPOS="$OPTARG"
		;;
	p)
		DEST_REPO_PATH="$OPTARG"
		;;
	*)
		echo "not flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-git.sh lib-util.sh

log_verbose "DRY_RUN is $DRY_RUN"

FORCE=""
if $FORCE_FLAG; then
	# shellcheck disable=SC2034
	# appears unused but is used in eval (explicit mode) and
	# injected via quoting trick (recursive mode)
	FORCE="-f"
fi

if ! pushd "$DEST_REPO_PATH" >/dev/null; then
	log_error 1 "no $DEST_REPO_PATH"
fi
log_verbose "in $PWD"

if ! git_repo; then
	log_error 2 "$DEST_REPO_PATH is not a git repo"
fi

log_verbose "upstream remote=$UPSTREAM_REMOTE"
log_verbose "origin remote=$ORIGIN_REMOTE"

# =========================================================
# Pre-check: scan submodule status and report issues
# Parses git submodule status prefix codes:
#   (space) = clean    - = not initialized
#   +       = out of sync with index    U = merge conflict
# Also captures fatal: messages from broken .gitmodules
# =========================================================
log_verbose "scanning submodule health..."
SUBMODULE_STATUS=$(git submodule status --recursive 2>&1) || true

NOT_INIT=()
OUT_OF_SYNC=()
MERGE_CONFLICT=()
BROKEN=()

while IFS= read -r line; do
	case "$line" in
	fatal:*)
		BROKEN+=("$line")
		;;
	-*)
		path=$(echo "$line" | awk '{print $2}')
		NOT_INIT+=("$path")
		;;
	+*)
		path=$(echo "$line" | awk '{print $2}')
		OUT_OF_SYNC+=("$path")
		;;
	U*)
		path=$(echo "$line" | awk '{print $2}')
		MERGE_CONFLICT+=("$path")
		;;
	esac
done <<<"$SUBMODULE_STATUS"

# Always report broken and merge conflicts (these block work)
if ((${#BROKEN[@]} > 0)); then
	echo "=== BROKEN SUBMODULES (${#BROKEN[@]}) - will be skipped ==="
	for msg in "${BROKEN[@]}"; do
		echo "  $msg"
	done
fi

if ((${#MERGE_CONFLICT[@]} > 0)); then
	echo "=== MERGE CONFLICTS (${#MERGE_CONFLICT[@]}) - resolve before running ==="
	for path in "${MERGE_CONFLICT[@]}"; do
		echo "  $path"
	done
fi

# Report not-initialized (common in large repos with optional submodules)
if ((${#NOT_INIT[@]} > 0)); then
	echo "=== NOT INITIALIZED (${#NOT_INIT[@]} submodules) ==="
	for path in "${NOT_INIT[@]}"; do
		echo "  $path"
	done
fi

# Out of sync is normal during dev — verbose only
if ((${#OUT_OF_SYNC[@]} > 0)); then
	log_verbose "=== OUT OF SYNC (${#OUT_OF_SYNC[@]} submodules) ==="
	for path in "${OUT_OF_SYNC[@]}"; do
		log_verbose "  $path"
	done
fi

echo "--- submodule health: ${#BROKEN[@]} broken, ${#MERGE_CONFLICT[@]} conflicts, ${#NOT_INIT[@]} not-init, ${#OUT_OF_SYNC[@]} out-of-sync ---"

if [[ -n "$REPOS" ]]; then
	# =========================================================
	# EXPLICIT MODE: loop over specific repos listed in -r
	# Uses -w/-m for branch defaults since we can't autodetect
	# per-repo HEAD tracking in this mode.
	# =========================================================
	log_verbose "explicit mode: repos=$REPOS"
	log_verbose "upstream default=$UPSTREAM_DEFAULT origin default=$ORIGIN_DEFAULT"

	for repo in $REPOS; do

		if ! pushd "$repo" >/dev/null; then
			log_error 1 "$repo does not exist"
		fi
		log_verbose "in $PWD"
		if ! git_repo; then
			log_error 2 "$repo is not a git repo"
		fi
		dev_branch="$(git branch --show-current)"
		log_verbose "repo=$repo current_branch=$dev_branch"

		# Each command is a single string passed individually to util_git_cmd
		# to avoid the $* concatenation bug
		# shellcheck disable=SC2016
		cmds=(
			'git fetch --all -p'
			'git pull --rebase'
			'git push'
			'git switch "$ORIGIN_DEFAULT"'
			'git pull --rebase'
		)

		# Only rebase from upstream if the remote exists
		if git remote | grep -q "^${UPSTREAM_REMOTE}$"; then
			# shellcheck disable=SC2016
			cmds+=(
				'git rebase "$UPSTREAM_REMOTE/$UPSTREAM_DEFAULT"'
			)
		fi

		# shellcheck disable=SC2016
		cmds+=(
			'git push $FORCE'
			'git switch "$dev_branch"'
			'git rebase "$ORIGIN_DEFAULT"'
			'git push $FORCE'
			'git push "$ORIGIN_REMOTE" "$dev_branch:$ORIGIN_DEFAULT"'
		)

		# Only push to upstream if the remote exists
		if git remote | grep -q "^${UPSTREAM_REMOTE}$"; then
			# shellcheck disable=SC2016
			cmds+=(
				'git push "$UPSTREAM_REMOTE" "$dev_branch:$UPSTREAM_DEFAULT"'
			)
		fi

		for cmd in "${cmds[@]}"; do
			log_verbose "Running: $cmd"
			# shellcheck disable=SC2086
			util_git_cmd $DRY_RUN_ARG "$cmd"
		done

		if ! popd >/dev/null; then
			log_error 3 "could not popd"
		fi
	done
else
	# =========================================================
	# RECURSIVE MODE: git submodule foreach --recursive
	# Branches are autodetected dynamically inside the foreach
	# subshell. -w/-m flags are ignored in this mode.
	# =========================================================
	log_verbose "recursive mode: all submodules"

	# Step 1: Independent setup commands - each runs as a separate foreach.
	# Call git submodule foreach directly (not via util_git_cmd -s) so that
	# broken submodules (missing .gitmodules URL) don't fatally abort the
	# script — util_git_cmd calls log_error→exit on any failure.
	log_verbose "step 1: fetch and set-branch in each submodule"
	$DRY_RUN git submodule foreach --recursive 'git fetch --all -p' ||
		log_verbose "warning: some submodules failed fetch (broken .gitmodules?)"

	# Auto-detect and set the default branch for each submodule
	# shellcheck disable=SC2086
	$DRY_RUN git submodule foreach --recursive '
		default=$(git remote set-head '"$ORIGIN_REMOTE"' -a 2>/dev/null |
			awk '"'"'{print $NF}'"'"') &&
		echo "set-branch: $name -> $default" &&
		[[ -n "$default" ]] &&
		cd "$toplevel" &&
		git submodule set-branch -b "$default" -- "$sm_path"' ||
		log_verbose "warning: some submodules failed set-branch"

	# Step 2: Rebase chain - must be a single foreach command because
	# commands share state (dev_branch, origin_default variables).
	# Detect branches dynamically inside foreach since we can't pass
	# bash variables into the foreach subshell.
	# Use the single-quote-break-out-double-quote trick for bash variables:
	#   '...foreach code...' "$BASH_VAR" '...more foreach code...'
	log_verbose "step 2: rebase chain in each submodule (bottom-up)"
	# shellcheck disable=SC2086
	$DRY_RUN git submodule foreach --recursive '
		dev_branch=$(git branch --show-current) &&
		origin_default=$(git rev-parse --abbrev-ref '"$ORIGIN_REMOTE"'/HEAD | cut -d/ -f2) &&
		echo "submodule: $name branch: $dev_branch default: $origin_default" &&
		git pull --rebase &&
		git push &&
		git switch "$origin_default" &&
		git pull --rebase &&
		if git remote | grep -q "^'"$UPSTREAM_REMOTE"'$"; then
			upstream_default=$(git rev-parse --abbrev-ref '"$UPSTREAM_REMOTE"'/HEAD | cut -d/ -f2) &&
			git rebase "'"$UPSTREAM_REMOTE"'/$upstream_default"
		; fi &&
		git push '"$FORCE"' &&
		git switch "$dev_branch" &&
		git rebase "$origin_default" &&
		git push '"$FORCE"' &&
		git push "'"$ORIGIN_REMOTE"'" "$dev_branch:$origin_default" &&
		if git remote | grep -q "^'"$UPSTREAM_REMOTE"'$"; then
			upstream_default=$(git rev-parse --abbrev-ref '"$UPSTREAM_REMOTE"'/HEAD | cut -d/ -f2) &&
			git push "'"$UPSTREAM_REMOTE"'" "$dev_branch:$upstream_default"
		; fi' ||
		log_verbose "warning: some submodules failed rebase chain"
fi

popd >/dev/null || true
