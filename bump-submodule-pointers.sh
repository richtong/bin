#!/usr/bin/env bash
## bump-submodule-pointers.sh -- move drifted submodule pointers to each submodule's origin default branch
##
## usage: bump-submodule-pointers.sh [-h] [-y] [-C repo]
##   -h  print this help
##   -y  apply: push a bump branch and open one PR per repo that changed
##       (default is a DRY RUN that only reports drift)
##   -C  umbrella repo to operate on (default: current directory)
##
## Walks submodules depth first (leaf, then parent, then umbrella), fetches each
## submodule's origin default branch, and compares it with the pointer recorded
## by its parent. A change deep in the chain also bumps every parent above it.
## Prints the per-submodule commit log it would bump.
##
## Apply mode never touches the main checkout. The umbrella commit is made in a
## temporary worktree off origin/main; nested repos get a commit built with git
## plumbing, pushed to a bump branch. It opens PRs and NEVER merges: merge goes
## through cto-dev11-merge-pr.sh. Nested-repo PRs must merge before the umbrella PR.
## Idempotent: the branch name derives from the target commits, so a re-run
## for the same drift finds the pushed branch and stops.
##
## Note (r-cto-dev174): git-submodule.sh pull works on checkouts, not on a
## detached worktree off main, so this script fetches directly instead.
set -ueo pipefail

# shellcheck disable=SC2034
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

APPLY=false
REPO="."

usage() {
	sed -n 's/^## \{0,1\}//p' "${BASH_SOURCE[0]}" | sed -n '1,/^$/p;/^usage/,/^$/p' | head -30
}

while getopts "hyC:" opt; do
	case "$opt" in
	h)
		usage
		exit 0
		;;
	y) APPLY=true ;;
	C) REPO="$OPTARG" ;;
	*)
		usage >&2
		exit 2
		;;
	esac
done

REPORT=/dev/null
say() {
	printf '%s\n' "$*" | tee -a "$REPORT" >&2
}
die() {
	printf 'error: %s\n' "$*" >&2
	exit 1
}

R="$(git -C "$REPO" rev-parse --show-toplevel 2>/dev/null)" || die "not a git repository: $REPO"

TMP="$(mktemp -d)"
WT=""
BRANCH=""
cleanup() {
	if [[ -n "$WT" && -d "$WT" ]]; then
		git -C "$R" worktree remove --force "$WT" >/dev/null 2>&1 || true
	fi
	if [[ -n "$BRANCH" ]]; then
		git -C "$R" branch -D "$BRANCH" >/dev/null 2>&1 || true
	fi
	rm -rf "$TMP"
}
trap cleanup EXIT

MODE=plan
TOP_FILE="$TMP/top"
PLAN_FILE="$TMP/plan"

# origin default branch ref for a checkout, e.g. origin/main
default_ref() {
	local r b
	if r="$(git -C "$1" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null)"; then
		echo "$r"
		return 0
	fi
	for b in main master; do
		if git -C "$1" rev-parse --verify -q "origin/$b" >/dev/null; then
			echo "origin/$b"
			return 0
		fi
	done
	return 1
}

# submodule paths recorded at commit $2 of checkout $1
sub_paths() {
	{ git -C "$1" config --blob "$2:.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}'; } || true
}

# resolve DIR LABEL BASE_COMMIT: print the commit this repo should be pointed at.
# Logs go to stderr. Top level (empty LABEL) writes "path sha" lines to TOP_FILE.
resolve() {
	local dir="$1" label="$2" base="$3"
	local changes="" paths c cdir rec ref ctgt cfinal clabel n
	paths="$(sub_paths "$dir" "$base")"
	for c in $paths; do
		cdir="$dir/$c"
		if [[ ! -e "$cdir/.git" ]]; then
			say "warn: $c is not initialised in $dir, skipping"
			continue
		fi
		rec="$(git -C "$dir" rev-parse "$base:$c")" || continue
		git -C "$cdir" fetch -q origin || {
			say "warn: fetch failed in $cdir, skipping"
			continue
		}
		ref="$(default_ref "$cdir")" || {
			say "warn: no default branch in $cdir, skipping"
			continue
		}
		ctgt="$(git -C "$cdir" rev-parse "$ref")"
		clabel="${label:+$label/}$c"
		cfinal="$(resolve "$cdir" "$clabel" "$ctgt")"
		[[ "$cfinal" != "$rec" ]] || continue
		if [[ "$ctgt" != "$rec" ]]; then
			n="$(git -C "$cdir" rev-list --count "$rec..$ctgt")"
			say "${c##*/} ($clabel) ${rec:0:8}..${ctgt:0:8} ($n commits)"
			say "$(git -C "$cdir" log --format='    %h %s' "$rec..$ctgt")"
			echo "$clabel $ctgt" >>"$PLAN_FILE"
		else
			say "${c##*/} ($clabel) ${rec:0:8} (carries nested pointer bumps only)"
		fi
		changes+="$c $cfinal"$'\n'
	done

	if [[ -z "$changes" ]]; then
		echo "$base"
		return 0
	fi
	if [[ -z "$label" ]]; then
		printf '%s' "$changes" >"$TOP_FILE"
		echo "$base"
		return 0
	fi
	if [[ "$MODE" == plan ]]; then
		echo "pending:$label"
		return 0
	fi

	# apply: build a commit on top of $base with plumbing, push a bump branch
	local idx="$TMP/idx-${label//\//_}" tree new msg p s dref dbase
	rm -f "$idx"
	msg="chore(deps): bump submodule pointers in $label"$'\n'
	GIT_INDEX_FILE="$idx" git -C "$dir" read-tree "$base"
	while read -r p s; do
		[[ -n "$p" ]] || continue
		GIT_INDEX_FILE="$idx" git -C "$dir" update-index --add --cacheinfo "160000,$s,$p"
		msg+=$'\n'"- $p -> ${s:0:8}"
	done <<<"$changes"
	tree="$(GIT_INDEX_FILE="$idx" git -C "$dir" write-tree)"
	new="$(git -C "$dir" commit-tree "$tree" -p "$base" -m "$msg")"
	git -C "$dir" push -q origin "$new:refs/heads/$BRANCH"
	dref="$(default_ref "$dir")"
	dbase="${dref#origin/}"
	url="$(cd "$dir" && gh pr create --base "$dbase" --head "$BRANCH" \
		--title "chore(deps): bump submodule pointers in $label" \
		--body "Bumps nested submodule pointers in $label. Merge this before the umbrella PR that points at it.")"
	say "PR ($label): $url"
	echo "$new"
}

git -C "$R" fetch -q origin || die "fetch failed in $R"
BASE_REF="$(default_ref "$R")" || die "no origin default branch in $R"
BASE_BRANCH="${BASE_REF#origin/}"
BASE_COMMIT="$(git -C "$R" rev-parse "$BASE_REF")"

REPORT="$TMP/report"
: >"$REPORT"
: >"$PLAN_FILE"
: >"$TOP_FILE"
$APPLY || say "DRY RUN: nothing is written; re-run with -y to apply"
resolve "$R" "" "$BASE_COMMIT" >/dev/null

if [[ ! -s "$TOP_FILE" ]]; then
	say "no drift: every submodule pointer matches its origin default branch"
	exit 0
fi

if ! $APPLY; then
	say "drift found; this was a DRY RUN (use -y to push a branch and open the PR)"
	exit 0
fi

FP="$(sort "$PLAN_FILE" | git hash-object --stdin)"
BRANCH="chore/bump-submodule-pointers-${FP:0:8}"
if git -C "$R" ls-remote --exit-code --heads origin "$BRANCH" >/dev/null 2>&1; then
	say "already pushed: $BRANCH exists on origin; nothing to do"
	BRANCH=""
	exit 0
fi

# second pass: build nested commits, then the umbrella commit in a worktree
cp "$REPORT" "$TMP/report.plan"
REPORT=/dev/null
MODE=apply
: >"$TOP_FILE"
resolve "$R" "" "$BASE_COMMIT" >/dev/null

WT="$TMP/wt"
git -C "$R" worktree add -q -b "$BRANCH" "$WT" "$BASE_COMMIT"
body="Bumps submodule pointers to each submodule's origin default branch."$'\n\n'"$(cat "$TMP/report.plan")"
msg="chore(deps): bump submodule pointers"$'\n\n'"$(cat "$TMP/report.plan")"
while read -r p s; do
	[[ -n "$p" ]] || continue
	git -C "$WT" update-index --add --cacheinfo "160000,$s,$p"
done <"$TOP_FILE"
git -C "$WT" commit -q -m "$msg"
git -C "$WT" push -q origin "HEAD:refs/heads/$BRANCH"
url="$(cd "$R" && gh pr create --base "$BASE_BRANCH" --head "$BRANCH" \
	--title "chore(deps): bump submodule pointers" --body "$body")"
say "PR: $url"
