#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Create a GitHub repo with the tne-ai defaults, or apply them to one that
## already exists (idempotent, so it doubles as a one-off fixer).
##
## `gh repo create` leaves "Automatically delete head branches" off, so every
## squash-merged PR strands its branch (tne-ai/bin had 37 merged leftovers).
## Set delete_branch_on_merge right after creating so new repos start clean.
## git-submodule-doctor.sh heals existing submodule repos the same way.
##
##@author Rich Tong
##@returns 0 on success; 1 on bad usage or a failed create; 3 if the repo exists
##         (created or already there) but delete_branch_on_merge could not be set
#
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
OPTIND=1
DRY_RUN_FLAG="${DRY_RUN_FLAG:-false}"
# Script-specific names, set unconditionally: SOURCE_DIR and REMOTE are already
# set by the environment and include.sh (to the ws/git tree), and inheriting them
# would push the wrong directory as the new repo.
REPO_VISIBILITY="--private"
REPO_SOURCE=""
REPO_REMOTE="origin"
while getopts "hdvnus:r:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Create a GitHub repo (private by default) and turn on delete_branch_on_merge.
			If the repo already exists, only apply the settings.
			    usage: $SCRIPTNAME [ flags ] owner/name
			    flags: -h help
			           -d debug $($DEBUGGING && echo "off" || echo "on")
			           -v verbose $($VERBOSE && echo "off" || echo "on")
			           -n dry run (default: $DRY_RUN_FLAG)
			           -u public repo (default: private)
			           -s DIR create from this local repo and push it (default: create empty)
			           -r remote name used with -s (default: $REPO_REMOTE)
		EOF
		exit 0
		;;
	d)
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		;;
	n)
		DRY_RUN_FLAG=true
		;;
	u)
		REPO_VISIBILITY="--public"
		;;
	s)
		REPO_SOURCE="$OPTARG"
		;;
	r)
		REPO_REMOTE="$OPTARG"
		;;
	*)
		echo "not flag -$opt" >&2
		exit 1
		;;
	esac
done
shift $((OPTIND - 1))
# DRY_RUN_FLAG may come from the environment and is run as a command below
[[ "$DRY_RUN_FLAG" == "true" ]] || DRY_RUN_FLAG=false
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

REPO="${1:-}"
if [[ -z "$REPO" || "$REPO" != */* ]]; then
	echo "$SCRIPTNAME: need a repo as owner/name (got '${REPO:-nothing}'); try -h" >&2
	exit 1
fi
if ! command -v gh >/dev/null 2>&1; then
	echo "$SCRIPTNAME: gh CLI not found; install it first (brew install gh)" >&2
	exit 1
fi

# run CMD...: execute it, or just print it under -n
run() {
	if $DRY_RUN_FLAG; then
		echo "would run: $*"
	else
		"$@"
	fi
}

if gh repo view "$REPO" >/dev/null 2>&1; then
	log_verbose "$REPO already exists; applying settings only"
else
	create_flags=("$REPO_VISIBILITY")
	[[ -n "$REPO_SOURCE" ]] && create_flags+=("--source=$REPO_SOURCE" "--remote=$REPO_REMOTE" "--push")
	log_verbose "creating $REPO (${REPO_VISIBILITY#--})"
	if ! run gh repo create "$REPO" "${create_flags[@]}"; then
		echo "$SCRIPTNAME: gh repo create $REPO failed" >&2
		exit 1
	fi
fi

# the point of this script: do not leave the setting off
log_verbose "turning on delete_branch_on_merge for $REPO"
if ! run gh repo edit "$REPO" --delete-branch-on-merge; then
	echo "$SCRIPTNAME: could not set delete_branch_on_merge on $REPO (needs repo admin)." >&2
	echo "  as an admin run: gh repo edit $REPO --delete-branch-on-merge" >&2
	exit 3
fi
