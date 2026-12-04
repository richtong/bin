#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Remove git LFS from a repo, with a choice of how.
## Git LFS is no longer used in TNE repos; this retires the pointers and rules.
##
##   inspect    list the LFS rules and files, change nothing
##   no-rewrite materialize real files, drop the filter=lfs rules, renormalize.
##              History keeps the old pointers; nothing is force-pushed.
##   rewrite    git lfs migrate export: rewrites ALL history so LFS blobs become
##              plain blobs. Every clone must re-clone and the branch must be
##              force-pushed. Needs the typed confirmation and a backup bundle.
##
## Default is a dry run. Nothing changes without -y (no-rewrite) or the typed
## confirmation (rewrite).
##
##@author Rich Tong
##@returns 0 on success
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
APPLY="${APPLY:-false}"
MODE="${MODE:-}"
REPO="${REPO:-.}"

OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvym:C:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Remove git LFS from a repo
			    usage: $SCRIPTNAME [ flags ]
			    flags: -h help
			           -d $($DEBUGGING && echo "no ")debugging
			           -v $($VERBOSE && echo "not ")verbose
			           -y apply the change (default: dry run, show commands only)
			           -m inspect | no-rewrite | rewrite (default: ask)
			           -C repo path (default: current directory)
			    rewrite also requires typing the repo name; it rewrites history.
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
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	y) APPLY=true ;;
	m) MODE="$OPTARG" ;;
	C) REPO="$OPTARG" ;;
	*) echo "no flag -$opt" >&2 && exit 1 ;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

die() {
	echo "$SCRIPTNAME: $*" >&2
	exit 1
}
# run, or only print when this is a dry run
run() {
	if $APPLY; then
		echo "+ $*"
		"$@"
	else
		echo "DRY RUN: $*"
	fi
}

git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not a git repo: $REPO"
cd "$(git -C "$REPO" rev-parse --show-toplevel)"
NAME="$(basename "$PWD")"
command -v git-lfs >/dev/null 2>&1 || die "git-lfs is needed to read the pointers (brew install git-lfs)"

# patterns come from the rules that still carry filter=lfs
PATTERNS=()
if [[ -r .gitattributes ]]; then
	while IFS= read -r pattern; do
		PATTERNS+=("$pattern")
	done < <(awk '/filter=lfs/ {print $1}' .gitattributes)
fi
LFS_FILES="$(git lfs ls-files --name-only 2>/dev/null || true)"
COUNT=0
[[ -z $LFS_FILES ]] || COUNT="$(printf '%s\n' "$LFS_FILES" | wc -l | tr -d ' ')"

echo "repo: $NAME  rules: ${#PATTERNS[@]}  lfs files in HEAD: $COUNT"
if ((${#PATTERNS[@]} == 0 && COUNT == 0)); then
	echo "nothing to remove: no filter=lfs rules and no LFS files"
	exit 0
fi

if [[ -z $MODE ]]; then
	cat <<-EOF
		Choose how to remove LFS from $NAME:
		  1) inspect     list rules and files only
		  2) no-rewrite  real files in a new commit, history keeps pointers (safe)
		  3) rewrite     rewrite ALL history, then force-push (destructive)
	EOF
	read -r -p "choice [1-3]: " choice
	case "$choice" in
	1) MODE=inspect ;;
	2) MODE=no-rewrite ;;
	3) MODE=rewrite ;;
	*) die "no choice made" ;;
	esac
fi

case "$MODE" in
inspect)
	printf 'rules:\n'
	printf '  %s\n' "${PATTERNS[@]}"
	printf 'files:\n'
	git lfs ls-files --size
	;;
no-rewrite)
	$APPLY || echo "dry run: pass -y to apply"
	[[ -z "$(git status --porcelain)" ]] || die "working tree is dirty; commit or stash first"
	run git lfs fetch --all
	run git lfs checkout
	run git lfs uninstall --local
	for pattern in "${PATTERNS[@]}"; do
		run git lfs untrack "$pattern"
	done
	run git add --renormalize .
	echo "next: review 'git diff --cached --stat', commit on a branch and open a PR"
	;;
rewrite)
	((${#PATTERNS[@]} > 0)) || die "no filter=lfs rules to migrate"
	[[ -z "$(git status --porcelain)" ]] || die "working tree is dirty; commit or stash first"
	INCLUDE="$(
		IFS=,
		echo "${PATTERNS[*]}"
	)"
	BUNDLE="${TMPDIR:-/tmp}/${NAME}-pre-lfs-migrate-$(date +%Y%m%d%H%M%S).bundle"
	cat <<-EOF
		This REWRITES every commit that touches: $INCLUDE
		All branches get new SHAs. Every clone and open PR must be redone, and the
		branches need a force-push. Backup bundle first: $BUNDLE
	EOF
	if $APPLY; then
		read -r -p "type the repo name ($NAME) to rewrite history, or Ctrl-C: " typed
		[[ $typed == "$NAME" ]] || die "confirmation did not match; nothing changed"
	else
		echo "DRY RUN only. To run: $SCRIPTNAME -m rewrite -y  (asks you to type $NAME first)"
	fi
	run git bundle create "$BUNDLE" --all
	run git lfs migrate export --everything --include="$INCLUDE"
	echo "next: git push --force-with-lease on a branch, never on main without the owners' go-ahead"
	;;
*) die "unknown mode: $MODE (inspect | no-rewrite | rewrite)" ;;
esac
