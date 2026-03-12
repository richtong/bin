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
COMMIT_DIRTY="${COMMIT_DIRTY:-true}"
COMMIT_MSG="${COMMIT_MSG:-"chore: auto-commit submodule changes"}"
DRY_RUN="${DRY_RUN:-""}"
DRY_RUN_ARG="${DRY_RUN_ARG:-""}"
DRY_RUN_FLAG="${DRY_RUN_FLAG:-false}"
export FLAGS="${FLAGS:-""}"
while getopts "hdvfnau:w:l:m:g:r:p:M:" opt; do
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
			           -a auto-commit dirty submodules before pushing, including untracked files (default: $COMMIT_DIRTY)
			           -M commit message for dirty submodules (default: $COMMIT_MSG)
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
	a)
		# -a (auto-commit): before pushing, commit any dirty submodules.
		# "Dirty" means the submodule has staged or unstaged changes that
		# haven't been committed yet — like papers on your desk that
		# haven't been filed.  Without -a those uncommitted changes block
		# `git submodule update --init --recursive` (Step 2) and the push.
		# With -a the script walks the tree bottom-up, commits every dirty
		# submodule, then proceeds with the normal push workflow.
		COMMIT_DIRTY=true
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
	M)
		COMMIT_MSG="$OPTARG"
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
	FORCE="-f"
fi

# =========================================================
# rebase_and_push: shared rebase chain for one repo.
# Must be called from inside the repo directory.
# Accepts optional -w flag (passed to util_git_cmd) for
# warn-on-failure instead of exit-on-failure.
#
# usage: rebase_and_push [-w] origin_remote upstream_remote force \
#            [origin_default] [upstream_default]
# =========================================================
rebase_and_push() {
	local warn_flag=""
	if [[ "${1:-}" == "-w" ]]; then
		warn_flag="-w"
		shift
	fi
	local origin_remote="$1"
	local upstream_remote="$2"
	local force="$3"
	local origin_default="${4:-}"
	local upstream_default="${5:-}"
	local name dev_branch has_upstream

	name="$(basename "$PWD")"

	# Autodetect origin default branch if not overridden
	if [[ -z "$origin_default" ]]; then
		origin_default=$(git_default_branch "$origin_remote")
	fi

	# Check for upstream remote and autodetect its default branch
	has_upstream=false
	if git remote | grep -q "^${upstream_remote}$"; then
		has_upstream=true
		if [[ -z "$upstream_default" ]]; then
			upstream_default=$(git_default_branch "$upstream_remote")
		fi
	fi

	# Handle detached HEAD: switch to default branch
	dev_branch=$(git branch --show-current)
	if [[ -z "$dev_branch" ]]; then
		echo "$name: detached HEAD, switching to $origin_default"
		git switch "$origin_default"
		dev_branch="$origin_default"
	fi

	log_verbose "repo=$name branch=$dev_branch default=$origin_default"

	# Build command array — variables expanded now, single-quoted for eval safety
	local cmds=(
		"git fetch --all -p"
		"git pull --rebase"
		"git push"
		"git switch '$origin_default'"
		"git pull --rebase"
	)

	if $has_upstream && [[ -n "$upstream_default" ]]; then
		cmds+=("git rebase '$upstream_remote/$upstream_default'")
	fi

	cmds+=(
		"git push $force"
		"git switch '$dev_branch'"
		"git rebase '$origin_default'"
		"git push $force"
		"git push '$origin_remote' '$dev_branch:$origin_default'"
	)

	if $has_upstream && [[ -n "$upstream_default" ]]; then
		cmds+=("git push '$upstream_remote' '$dev_branch:$upstream_default'")
	fi

	# shellcheck disable=SC2086
	util_git_cmd $warn_flag $DRY_RUN_ARG "${cmds[@]}"
}

# =========================================================
# add_all_safe: a safer version of `git add -A`.
#
# Why not just `git add -A`?
# `git add -A` stages *everything* — including orphan gitlinks
# (mode 160000 index entries for submodules that were removed
# from .gitmodules but whose commit-pointer was re-staged by
# accident).  Those sneak back in and re-introduce the NOMAPPING
# problem that doctor.sh just cleaned up.
#
# What this does instead:
#   Phase 1 — `git add -A`: stage all real changes (modified
#              files, new files, deletions).
#   Phase 2 — scan the staged index for any 160000 entries
#              whose path is NOT listed in .gitmodules, and
#              immediately un-stage them with
#              `git update-index --force-remove`.
#
# Think of it as: stage everything, then throw back the fish
# that aren't supposed to be in the net.
#
# Must be called from inside the repo directory.
# =========================================================
add_all_safe() {
	# Phase 1: stage everything — tracked changes, new files, deletions
	# shellcheck disable=SC2086
	$DRY_RUN git add -A
	# Phase 2: remove any orphan gitlinks that were re-staged
	local gitlink_path declared
	while IFS= read -r gitlink_path; do
		[[ -z "$gitlink_path" ]] && continue
		declared=false
		if [[ -f .gitmodules ]] &&
			git config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null |
			awk '{print $2}' | grep -qx "$gitlink_path"; then
			declared=true
		fi
		if ! $declared; then
			log_verbose "add_all_safe: removing orphan gitlink: $gitlink_path"
			# shellcheck disable=SC2086
			$DRY_RUN git update-index --force-remove "$gitlink_path" 2>/dev/null || true
		fi
	done < <(git ls-files --stage 2>/dev/null | grep '^160000 ' | cut -f2)
}

# =========================================================
# auto_commit_depth_first: commit dirty submodules bottom-up.
#
# WHY BOTTOM-UP?
# Imagine a three-level tree: src → sys → troopship.
# If troopship has uncommitted changes, we must commit troopship
# FIRST.  That commit produces a new SHA.  Then sys must record
# that new SHA (its gitlink points at troopship's HEAD).  So sys
# must be committed SECOND.  Finally src records sys's new SHA.
# Committing top-down would leave parent repos pointing at stale
# SHAs from before the children were committed.
#
# WHY NON-RECURSIVE foreach AT EACH LEVEL?
# `git submodule foreach --recursive` aborts the whole walk if
# any one submodule is broken.  By calling non-recursive foreach
# at each level and recursing manually, a broken submodule only
# skips *itself* — siblings and parents still get committed.
#
# WHAT "DIRTY" MEANS:
# `git status --porcelain` is non-empty — i.e. anything staged,
# modified, or untracked.  (Staged-only changes like our `git rm`
# removals also count as dirty and will be committed here.)
#
# usage: auto_commit_depth_first <dir> [depth]
# =========================================================
auto_commit_depth_first() {
	local dir="$1"
	local depth="${2:-0}"
	local indent=""
	for ((i = 0; i < depth; i++)); do indent+="  "; done

	# First, recurse into children (depth-first: leaves before parents).
	# Non-recursive foreach at each level skips broken .gitmodules entries
	# gracefully — only that child is skipped, not the whole tree.
	while IFS= read -r child_path; do
		[[ -z "$child_path" ]] && continue
		auto_commit_depth_first "$child_path" $((depth + 1))
	done < <(cd "$dir" && git submodule foreach --quiet 'pwd' 2>/dev/null)

	# Now handle this directory (children are already committed)
	if ! pushd "$dir" >/dev/null 2>&1; then
		log_verbose "${indent}warning: cannot enter $dir, skipping"
		return
	fi
	local name
	name="$(basename "$dir")"

	# Detached HEAD guard: switch to default branch so commits land
	# on a real branch and can be pushed later.
	local current_branch
	current_branch=$(git branch --show-current)
	if [[ -z "$current_branch" ]]; then
		local def_branch
		def_branch=$(git_default_branch "$ORIGIN_REMOTE")
		log_verbose "${indent}$name: detached HEAD, switching to $def_branch"
		# shellcheck disable=SC2086
		$DRY_RUN git switch "$def_branch" || {
			log_verbose "${indent}warning: $name cannot switch to $def_branch, skipping"
			popd >/dev/null || true
			return
		}
	fi

	# Commit if working tree is dirty (modified, staged, or untracked)
	if [[ -n "$(git status --porcelain 2>/dev/null)" ]]; then
		echo "${indent}auto-commit: $name (dirty, depth=$depth)"
		add_all_safe
		# shellcheck disable=SC2086
		$DRY_RUN git commit -m "$COMMIT_MSG" -m "Auto-committed by git-submodule-sync.sh" ||
			log_verbose "${indent}warning: $name commit failed"
		((dirty_count++)) || true
	fi
	popd >/dev/null || true
}

# =========================================================
# recommit_refs_depth_first: fix stale submodule SHAs after push.
#
# THE PROBLEM IT SOLVES:
# Step 3 pushes every submodule using `git submodule foreach
# --recursive`, which visits repos top-down (parent before child).
# When a child is rebased and pushed, its HEAD SHA changes.
# But its parent repo was already visited — it still has the OLD
# SHA recorded for that child.  The parent is now stale.
#
# This is like updating page 10 of a book but forgetting to
# update the table of contents entry that points to page 10.
#
# THE FIX:
# After Step 3, do another bottom-up pass.  For each level,
# check whether any submodule's recorded SHA differs from the
# current SHA on disk (`git diff -- <sm>`).  If so, stage just
# the submodule entry (`git add <sm>`) and commit + push a
# "chore: update submodule references" commit.
#
# Only submodule entries are staged here — NOT regular files.
# This avoids accidentally committing unrelated work-in-progress
# when -a was not passed.
#
# usage: recommit_refs_depth_first <dir> [depth]
# =========================================================
recommit_refs_depth_first() {
	local dir="$1"
	local depth="${2:-0}"
	local indent=""
	for ((i = 0; i < depth; i++)); do indent+="  "; done

	# Recurse into children first (depth-first: leaves before parents)
	while IFS= read -r child_path; do
		[[ -z "$child_path" ]] && continue
		recommit_refs_depth_first "$child_path" $((depth + 1))
	done < <(cd "$dir" && git submodule foreach --quiet 'pwd' 2>/dev/null)

	# Now handle this directory (children are already re-committed)
	if ! pushd "$dir" >/dev/null 2>&1; then
		log_verbose "${indent}warning: cannot enter $dir, skipping"
		return
	fi
	local name
	name="$(basename "$dir")"

	# Stage only submodule entries whose refs changed — NOT regular
	# tracked files. This preserves uncommitted work when -a is not set.
	local sm_refs_changed=false
	local sm
	# shellcheck disable=SC2016
	while IFS= read -r sm; do
		[[ -z "$sm" ]] && continue
		if ! git diff --quiet -- "$sm" 2>/dev/null; then
			sm_refs_changed=true
			# shellcheck disable=SC2086
			$DRY_RUN git add "$sm"
		fi
	done < <(git submodule foreach --quiet 'echo "$sm_path"' 2>/dev/null)

	if $sm_refs_changed; then
		echo "${indent}re-commit refs: $name (depth=$depth)"
		# shellcheck disable=SC2086
		$DRY_RUN git commit -m "chore: update submodule references" -m "Updated submodule SHA references after rebase and push." ||
			log_verbose "${indent}warning: $name ref commit failed"
		# shellcheck disable=SC2086
		push_or_warn "$name" $FORCE
		((recommit_count++)) || true
	fi
	popd >/dev/null || true
}

git_validate_repo_path "$DEST_REPO_PATH"

log_verbose "upstream remote=$UPSTREAM_REMOTE"
log_verbose "origin remote=$ORIGIN_REMOTE"

# =========================================================
# push_or_warn: push to remote, handling read-only/archived
# repos with a clear warning instead of a generic failure.
#
# usage: push_or_warn <repo_name> [push_args...]
# =========================================================
push_or_warn() {
	local repo_name="$1"
	shift
	if [[ -n "$DRY_RUN" ]]; then
		$DRY_RUN git push "$@"
		return 0
	fi
	local push_output
	# shellcheck disable=SC2086
	if push_output=$(git push "$@" 2>&1); then
		[[ -n "$push_output" ]] && echo "$push_output"
		return 0
	fi
	if echo "$push_output" | grep -qiE "archived|read.only|deny.*push|403|protected branch"; then
		log_warning "$repo_name: read-only or archived repo, skipping push"
	else
		log_verbose "warning: $repo_name push failed: $push_output"
	fi
	return 0 # always continue
}

# =========================================================
# Step 0: Auto-fix submodule problems (NOMAPPING, NOURL,
# STALE, DETACHED) via detect-and-fix before proceeding.
# detect-and-fix only fixes — it does not commit or push.
# The fixes are committed by our workflow below.
# =========================================================
detect_fix_script="$SCRIPT_DIR/git-submodule-doctor.sh"
if [[ -x "$detect_fix_script" ]]; then
	log_verbose "step 0: auto-fix submodule problems via doctor"
	# shellcheck disable=SC2086
	"$detect_fix_script" $DRY_RUN_ARG -l "$ORIGIN_REMOTE" -p "$DEST_REPO_PATH" || {
		log_verbose "warning: doctor reported unfixed problems (continuing anyway)"
	}
else
	log_verbose "warning: $detect_fix_script not found, skipping auto-fix"
fi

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

		# Auto-commit dirty working tree if -a flag is set
		if $COMMIT_DIRTY; then
			if [[ -n "$(git status --porcelain 2>/dev/null)" ]]; then
				echo "auto-commit: $repo (dirty)"
				add_all_safe
				$DRY_RUN git commit -m "$COMMIT_MSG" -m "Auto-committed by git-submodule-sync.sh" || log_verbose "warning: $repo commit failed"
			fi
		fi

		rebase_and_push "$ORIGIN_REMOTE" "$UPSTREAM_REMOTE" "$FORCE" \
			"$ORIGIN_DEFAULT" "$UPSTREAM_DEFAULT"

		if ! popd >/dev/null; then
			log_error 3 "could not popd"
		fi
	done
else
	# =========================================================
	# RECURSIVE MODE: delegates to other scripts, then pushes.
	# 0.5 auto-commit   → commit dirty submodules BEFORE update
	# 1.  track.sh     → configure .gitmodules tracking
	# 2.  pull.sh -R   → init + sync + switch default + pull --rebase
	# 3.  foreach       → upstream rebase + push (unique to sync)
	# 3.5 re-commit refs → bottom-up ref propagation after push
	# =========================================================
	log_verbose "recursive mode: all submodules"

	# Step 0.5: Auto-commit dirty submodules BEFORE update (if -a flag).
	# Must run before Steps 1-2 because git submodule update --init
	# --recursive refuses to checkout over uncommitted changes, causing
	# fatal errors for every dirty submodule.
	# Depth-first: recurses into nested submodules and commits from
	# leaves upward, so parent submodules see new commits from children
	# when they run add_all_safe. Uses non-recursive foreach at each
	# level to skip broken .gitmodules entries gracefully.
	if $COMMIT_DIRTY; then
		log_verbose "step 0.5: auto-committing dirty submodules (depth-first, before update)"
		dirty_count=0
		while IFS= read -r submod_path; do
			[[ -z "$submod_path" ]] && continue
			auto_commit_depth_first "$submod_path" 1
		done < <(git submodule foreach --quiet 'pwd' 2>/dev/null)
		echo "--- auto-committed $dirty_count dirty submodule(s) ---"
	else
		log_verbose "skipping dirty submodule commit (pass -a to enable)"
	fi

	# Step 1: Set default branch tracking via the dedicated script.
	log_verbose "step 1: set default branch tracking for submodules"
	# shellcheck disable=SC2086
	"$SCRIPT_DIR/git-submodule-track.sh" $DRY_RUN_ARG -l "$ORIGIN_REMOTE" -p "$DEST_REPO_PATH" ||
		log_verbose "warning: track script had failures"

	# Step 2: Init, sync, switch to default, and pull via update script.
	# The -R flag uses --rebase instead of --ff-only so local commits
	# are replayed on top of remote changes (needed before pushing).
	log_verbose "step 2: update submodules (init + switch + pull --rebase)"
	# shellcheck disable=SC2086
	"$SCRIPT_DIR/git-submodule-pull.sh" -R $DRY_RUN_ARG -l "$ORIGIN_REMOTE" -p "$DEST_REPO_PATH" ||
		log_verbose "warning: pull script had failures"

	# Step 3: Upstream rebase + push for each submodule.
	# After update.sh, submodules should be on default branch with latest pulled.
	# If update.sh failed partway (e.g., broken nested submodule), some may still
	# be in detached HEAD — handle that here before pushing.
	log_verbose "step 3: upstream rebase and push for each submodule"
	while IFS= read -r submod_path; do
		if ! pushd "$submod_path" >/dev/null; then
			log_verbose "warning: cannot enter $submod_path, skipping"
			continue
		fi
		local_name="$(basename "$submod_path")"
		origin_default=$(git_default_branch "$ORIGIN_REMOTE")

		# Guard: if still in detached HEAD, switch to default first
		current_branch=$(git branch --show-current)
		if [[ -z "$current_branch" ]]; then
			log_verbose "$local_name: detached HEAD, switching to $origin_default"
			$DRY_RUN git switch "$origin_default" || {
				log_verbose "warning: $local_name cannot switch to $origin_default, skipping"
				popd >/dev/null || true
				continue
			}
		fi

		# Upstream rebase if upstream remote exists
		if git remote | grep -q "^${UPSTREAM_REMOTE}$"; then
			upstream_default=$(git_default_branch "$UPSTREAM_REMOTE")
			log_verbose "$local_name: rebasing onto $UPSTREAM_REMOTE/$upstream_default"
			$DRY_RUN git rebase "$UPSTREAM_REMOTE/$upstream_default" ||
				log_verbose "warning: $local_name upstream rebase failed"
			# shellcheck disable=SC2086
			push_or_warn "$local_name" "$UPSTREAM_REMOTE" "$origin_default:$upstream_default" $FORCE
		fi

		# Push to origin
		log_verbose "$local_name: pushing to $ORIGIN_REMOTE"
		# shellcheck disable=SC2086
		push_or_warn "$local_name" $FORCE

		popd >/dev/null || true
	done < <(git submodule foreach --recursive --quiet 'pwd' 2>/dev/null)

	# Step 3.5: Re-commit submodule ref changes caused by Step 3.
	# Step 3 iterates top-down (git submodule foreach --recursive order),
	# so rebasing a child changes its SHA AFTER its parent was already
	# processed. This bottom-up pass captures those stale refs at every
	# level — not just the top-level parent.
	log_verbose "step 3.5: re-commit stale submodule refs (bottom-up)"
	recommit_count=0
	while IFS= read -r submod_path; do
		[[ -z "$submod_path" ]] && continue
		recommit_refs_depth_first "$submod_path" 1
	done < <(git submodule foreach --quiet 'pwd' 2>/dev/null)
	if ((recommit_count > 0)); then
		echo "--- re-committed refs in $recommit_count submodule(s) ---"
	fi
fi

# Commit and push updated submodule references in parent repo.
# The parent repo may itself be a submodule (e.g., app is a submodule of src),
# so it could be in detached HEAD from a prior `git submodule update`.
log_verbose "checking for submodule reference changes in parent..."
parent_branch=$(git branch --show-current)
if [[ -z "$parent_branch" ]]; then
	parent_default=$(git_default_branch "$ORIGIN_REMOTE")
	log_verbose "parent repo in detached HEAD, switching to $parent_default"
	$DRY_RUN git switch "$parent_default" || log_warning "cannot switch parent to $parent_default"
fi

# Commit changes in parent repo: submodule reference updates, and optionally
# any dirty files in the parent working tree (if -a flag).
if $COMMIT_DIRTY && [[ -n "$(git status --porcelain 2>/dev/null)" ]]; then
	log_verbose "auto-committing all changes in parent repo (dirty + submodule refs)"
	add_all_safe
	$DRY_RUN git commit -m "$COMMIT_MSG" -m "Auto-committed by git-submodule-sync.sh" || log_verbose "warning: parent commit failed"
elif [[ -n "$(git status --porcelain 2>/dev/null)" ]]; then
	log_verbose "committing updated submodule references and untracked files"
	add_all_safe
	$DRY_RUN git commit -m "chore: update submodule references" -m "Updated submodule SHA references after rebase and push." ||
		log_verbose "warning: parent ref commit failed"
else
	log_verbose "no changes to commit"
fi

# Always pull and push the parent repo so any committed changes
# (from this run or previous runs) reach the remote.
$DRY_RUN git pull --rebase || true
# shellcheck disable=SC2086
push_or_warn "$(basename "$PWD")" $FORCE

popd >/dev/null || true
