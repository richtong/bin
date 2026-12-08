#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## git-submodule.sh <verb> [flags] -- single entry point for all git submodule workflows
##
## Replaces the former git-submodule-*.sh family (18 files incl. 8 symlink aliases).
##   pull     sync submodules to default-branch latest (-S: switch only)
##   track    set .gitmodules branch to each repo's default
##   push     daily: fix, track, pull --rebase, rebase upstream, push, commit parents
##   fix      detect and repair submodule problems (-i: ignore-list)
##   reset    DESTRUCTIVE: git reset --hard + git clean -xfd, parent and submodules
##   install  install lib Makefile, workflows and pre-commit into each submodule
##   hooks    standardize pre-commit hooks across org-owned submodules
##   add      fork + add shared repos as submodules for a new organization
##   rm       remove a submodule or change its origin
##
##@author Rich Tong
##@returns 0 on success
set -ueo pipefail
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}

# ============ verb: pull (was git-submodule-pull.sh) ============
# INitializes all git submodules to the default branch latest
cmd_pull() {
	local SCRIPTNAME="git-submodule.sh pull"
	DEBUGGING="${DEBUGGING:-false}"
	VERBOSE="${VERBOSE:-false}"
	OPTIND=1
	ORIGIN_REMOTE="${ORIGIN_REMOTE:-origin}"
	DEST_REPO_PATH="${DEST_REPO_PATH:-"$PWD"}"
	DEST_REPO=(bin lib app sys user)
	FORCE_FLAG="${FORCE_FLAG:-false}"
	REBASE_FLAG="${REBASE_FLAG:-false}"
	DRY_RUN="${DRY_RUN:-""}"
	DRY_RUN_ARG="${DRY_RUN_ARG:-""}"
	DRY_RUN_FLAG="${DRY_RUN_FLAG:-false}"
	export FLAGS="${FLAGS:-""}"
	SWITCH_ONLY=false
	while getopts "hdvnRSp:l:f" opt; do
		case "$opt" in
		h)
			cat <<-EOF
				Update submodules to track their default branch and set commit to latest
					    usage: $SCRIPTNAME [ flags ] [ repos... ]
					    flags: -h help"
					-d debug $($DEBUGGING && echo "off" || echo "on")
					-v verbose $($VERBOSE && echo "off" || echo "on")
					-n dry run (default: $DRY_RUN_FLAG)
					-R use git pull --rebase instead of --ff-only (default: $REBASE_FLAG)
					-S switch to default branch only, no fetch or pull
					-l Origin remote name (default: $ORIGIN_REMOTE)
					-p Path to the repo (default: $DEST_REPO_PATH)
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
		f)
			FORCE_FLAG=true
			;;
		R)
			REBASE_FLAG=true
			;;
		S)
			SWITCH_ONLY=true
			;;
		n)
			DRY_RUN_FLAG=true
			DRY_RUN_ARG="-$opt"
			;;
		l)
			ORIGIN_REMOTE="$OPTARG"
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

	if (($# > 1)); then
		log_verbose "set submodules to update"
		# shellcheck disable=SC2034
		DEST_REPO=("$@")
	fi
	DRY_RUN=""
	if $DRY_RUN_FLAG; then
		DRY_RUN="echo"
	fi
	log_verbose "DRY_RUN is $DRY_RUN"

	FORCE=""
	if $FORCE_FLAG; then
		# shellcheck disable=SC2034
		FORCE="-f"
	fi

	PULL_STRATEGY="--ff-only"
	if $REBASE_FLAG; then
		PULL_STRATEGY="--rebase"
	fi

	# https://stackoverflow.com/questions/1979167/git-submodule-update
	# when you run git submodule update it checks out but not in a branch
	# you do not want to work with a detached head
	# Remember the original purpose of a submodule was not to work on it
	# but just to have a specific commit point that is reliable.
	# but most of the time we actually work on it, so then you will have branches
	# and then the second line takes care of it. I do not think you need the
	# --rebase in the first if you do have something already there that was not
	# committed, it takes care of this problem.
	# https://stackoverflow.com/questions/8191299/update-a-submodule-to-the-latest-commit
	#
	# For repos that you are not working on,
	# So what the first line does is fine the latest commit point, regardless of
	# branch on the remote side. If then runs a rebase against whatever commit you
	# are on. Basically, the update is independent of the branch.
	#
	# The second is branch aware, it says get all the branches from all remotes
	# like origin and upstream, then with the current branch, you do a git pull and
	# then a push on the local. We are conservative here and will fail if a
	# straight fast-forward is not enough. And then we push everything up to the
	# default remote usually origin to keep local and remote in sync.
	#
	#  this looks like duplication to me but I do not understand what update is for
	# https://stackoverflow.com/questions/10168449/git-update-submodules-recursively
	# if the submodule was created by with git submodule --set-branch then
	# we can use the --remote to pull from the main branch
	# Note that we are still running in detached mode so need to git switch
	git_validate_repo_path "$DEST_REPO_PATH"

	# Update submodules to latest remote commit.
	# Allow partial failure (e.g., broken nested submodules) so the switch
	# loop below always runs for the submodules that did succeed.
	log_verbose "updating submodules from remote"
	# shellcheck disable=SC2086
	if ! $SWITCH_ONLY; then
		$DRY_RUN git submodule update --init --recursive --remote
	fi ||
		log_warning "some submodules failed to update (continuing with switch loop)"

	# Switch each submodule to its default branch and pull
	log_verbose "switching submodules to default branch and pulling"
	while IFS= read -r submod_path; do
		if ! pushd "$submod_path" >/dev/null; then
			log_verbose "warning: cannot enter $submod_path, skipping"
			continue
		fi
		default=$(git_default_branch "$ORIGIN_REMOTE")
		log_verbose "$(basename "$submod_path"): switch to $default"
		# shellcheck disable=SC2086
		$DRY_RUN git switch "$default" || log_verbose "warning: switch failed"
		# shellcheck disable=SC2086
		if ! $SWITCH_ONLY; then
			$DRY_RUN git pull $PULL_STRATEGY || log_verbose "warning: pull failed"
		fi
		popd >/dev/null || true
	done < <(git submodule foreach --recursive --quiet 'pwd' 2>/dev/null)
}

# ============ verb: track (was git-submodule-track.sh) ============
# For git submodule which do not have a default branch set
cmd_track() {
	local SCRIPTNAME="git-submodule.sh track"
	DEBUGGING="${DEBUGGING:-false}"
	VERBOSE="${VERBOSE:-false}"
	OPTIND=1
	ORIGIN_REMOTE="${ORIGIN_REMOTE:-origin}"
	FORCE_FLAG="${FORCE_FLAG:-false}"
	DRY_RUN_ARG="${DRY_RUN_ARG:-""}"
	DRY_RUN_FLAG="${DRY_RUN_FLAG:-false}"
	DEST_REPO_PATH="${DEST_REPO_PATH:-"$PWD"}"
	export FLAGS="${FLAGS:-""}"
	while getopts "hdvfnl:p:" opt; do
		case "$opt" in
		h)
			cat <<-EOF
				For all modules, set their submodule branch to the repo's default
				branch
				    usage: $SCRIPTNAME [ flags ]
				    flags: -h help"
						-d debug $($DEBUGGING && echo "off" || echo "on")
						-v verbose $($VERBOSE && echo "off" || echo "on")
						   -f force pushs (default: $FORCE_FLAG)
						   -n dry run (default: $DRY_RUN_FLAG)
						   -l Set the default remote (default: $ORIGIN_REMOTE)
				           -p The path to the repo being created (default: $DEST_REPO_PATH)
				    Note that repos cannot have white space in their names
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
		f)
			FORCE_FLAG=true
			;;
		n)
			DRY_RUN_FLAG=true
			DRY_RUN_ARG="-$opt"
			;;
		l)
			ORIGIN_REMOTE="$OPTARG"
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

	DRY_RUN=""
	if $DRY_RUN_FLAG; then
		DRY_RUN="echo"
	fi
	log_verbose "DRY_RUN is $DRY_RUN"

	FORCE=""
	if $FORCE_FLAG; then
		# shellcheck disable=SC2034
		# only appear unused but is used in the eval
		FORCE="-f"
	fi

	git_validate_repo_path "$DEST_REPO_PATH"

	# Set default branch tracking for each submodule using git_default_branch.
	# foreach gives us three values per submodule (tab-separated):
	#   pwd       = absolute path to the submodule (for entering it)
	#   $toplevel = absolute path to the immediate parent superproject
	#   $sm_path  = path relative to $toplevel (needed for set-branch)
	# For nested submodules, $toplevel is the parent submodule, NOT the top-level
	# repo, so set-branch must run from $toplevel with $sm_path as the argument.
	log_verbose "setting default branch tracking for submodules"
	# shellcheck disable=SC2016
	while IFS=$'\t' read -r abs_path toplevel sm_path; do
		if [[ -z "$abs_path" ]]; then continue; fi

		# Detect default branch from inside the submodule
		if ! pushd "$abs_path" >/dev/null 2>&1; then
			log_verbose "warning: cannot enter $abs_path, skipping"
			continue
		fi
		default=$(git_default_branch "$ORIGIN_REMOTE")
		echo "set-branch: $sm_path -> $default"
		popd >/dev/null || true

		# set-branch must run from the immediate parent superproject ($toplevel)
		if [[ -n "$default" ]]; then
			if $DRY_RUN_FLAG; then
				echo "(cd $toplevel && git submodule set-branch -b $default -- $sm_path)"
			else
				(cd "$toplevel" && git submodule set-branch -b "$default" -- "$sm_path") || true
			fi
		fi
	done < <(git submodule foreach --recursive --quiet 'printf "%s\t%s\t%s\n" "$(pwd)" "$toplevel" "$sm_path"' 2>/dev/null)

	# Note: we intentionally do NOT run `git submodule update` here.
	# set-branch only configures .gitmodules tracking entries.
	# The caller (e.g., sync.sh) runs pull.sh separately,
	# which avoids duplicating the expensive --init --recursive --remote
	# call and its fatal errors for inaccessible repos.
	log_verbose "done — .gitmodules updated, caller handles checkout"
}

# ============ verb: push (was git-submodule.sh push) ============
# Unified script to rebase upstream changes and push to origin/upstream
# for git submodules. Supports two modes:
# Recursive mode (default): git submodule foreach --recursive on ALL submodules
# Explicit mode (-r "repo1 repo2"): loop over specific repos with pushd/popd
cmd_push() {
	local SCRIPTNAME="git-submodule.sh push"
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
			$DRY_RUN git commit -m "$COMMIT_MSG" -m "Auto-committed by git-submodule.sh push" ||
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
	detect_fix_script="$SELF"
	if [[ -x "$detect_fix_script" ]]; then
		log_verbose "step 0: auto-fix submodule problems via doctor"
		# shellcheck disable=SC2086
		"$detect_fix_script" fix $DRY_RUN_ARG -l "$ORIGIN_REMOTE" -p "$DEST_REPO_PATH" || {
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
					$DRY_RUN git commit -m "$COMMIT_MSG" -m "Auto-committed by git-submodule.sh push" || log_verbose "warning: $repo commit failed"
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
		"$SELF" track $DRY_RUN_ARG -l "$ORIGIN_REMOTE" -p "$DEST_REPO_PATH" ||
			log_verbose "warning: track script had failures"

		# Step 2: Init, sync, switch to default, and pull via update script.
		# The -R flag uses --rebase instead of --ff-only so local commits
		# are replayed on top of remote changes (needed before pushing).
		log_verbose "step 2: update submodules (init + switch + pull --rebase)"
		# shellcheck disable=SC2086
		"$SELF" pull -R $DRY_RUN_ARG -l "$ORIGIN_REMOTE" -p "$DEST_REPO_PATH" ||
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
		$DRY_RUN git commit -m "$COMMIT_MSG" -m "Auto-committed by git-submodule.sh push" || log_verbose "warning: parent commit failed"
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
}

# ============ verb: fix (was git-submodule.sh fix) ============
# Scan a repo's submodules (recursively) for problems that would break
# other git-submodule-* scripts. Auto-fixes easy problems (stale entries,
# detached HEAD, uninitialized submodules). Reports unfixable issues with
# instructions and exits non-zero if any remain.
# HOW GIT SUBMODULES WORK (the short version)
# --------------------------------------------
# A submodule is a full git repo nested inside another repo. Three things
# must stay in sync for everything to work:
# 1. .gitmodules (the manifest)
# A text file listing every submodule: its nickname, path on disk,
# and the URL to clone it from.  Think of it as a shopping list.
# 2. The git index (gitlinks)
# Inside .git/index git stores a special "gitlink" (mode 160000) for
# each submodule. A gitlink is just a pointer — it records *which
# commit* of the submodule the parent repo is currently pinned to.
# No file content lives here, just a SHA.
# 3. The filesystem
# The actual cloned directory on disk where the submodule lives.
# After `git submodule update --init` this is a real git repo.
# When those three fall out of sync you get the eight problem categories
# this script detects and fixes (see below).
# WHAT THIS SCRIPT DOES
# ---------------------
# 1. Walk up from the current directory to find the root .gitmodules.
# 2. Recursively scan every declared submodule (depth-first).
# 3. For each submodule run eight health checks in order.
# 4. Auto-fix what can be fixed safely (no commit or push here —
# that is left to git-submodule.sh push which calls us as Step 0).
# 5. Report anything that needs a human and exit 1 if problems remain.
cmd_fix() {
	local SCRIPTNAME="git-submodule.sh fix"
	DEBUGGING="${DEBUGGING:-false}"
	VERBOSE="${VERBOSE:-false}"
	OPTIND=1
	ORIGIN_REMOTE="${ORIGIN_REMOTE:-origin}"
	DEST_REPO_PATH="${DEST_REPO_PATH:-"$PWD"}"
	DRY_RUN_FLAG="${DRY_RUN_FLAG:-false}"
	INIT_EMPTY_FLAG="${INIT_EMPTY_FLAG:-false}"
	export FLAGS="${FLAGS:-""}"
	while getopts "hdvnil:p:" opt; do
		case "$opt" in
		h)
			cat <<-EOF
				Scan submodules for problems, auto-fix what we can, then
				sync the fixes via git-submodule.sh push.

				Auto-fixes (applied immediately unless -n):
				  NOMAPPING → gitlink in index with no .gitmodules entry
				  NOURL     → .gitmodules section with no url
				  STALE     → .gitmodules entry with no directory on disk
				  DETACHED  → git switch <default branch>

				Opt-in fixes (require -i flag):
				  EMPTY     → git submodule update --init <path>

				After fixes, the caller is responsible for committing and pushing.
				(git-submodule.sh push calls this as Step 0.)

				Auto-fix (requires gh CLI + admin access):
				  ARCHIVED  → unarchive if fork with live parent
				  AUTODELETE → turn on delete_branch_on_merge (non-fork, admin)

				Reported (manual action needed):
				  ARCHIVED  → non-fork or parent also dead
				  AUTODELETE → no admin rights to turn it on
				  NOREMOTE  → submodule has no configured remotes
				  CONFLICT  → submodule has unmerged files

				    usage: $SCRIPTNAME [ flags ]
				    flags: -h help
				           -d debug $($DEBUGGING && echo "off" || echo "on")
				           -v verbose $($VERBOSE && echo "off" || echo "on")
				           -n dry run — show fixes without applying (default: $DRY_RUN_FLAG)
				           -i initialize empty submodules (clones from remote, default: $INIT_EMPTY_FLAG)
				           -l origin remote name (default: $ORIGIN_REMOTE)
				           -p path to the repo (default: $DEST_REPO_PATH)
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
		n)
			DRY_RUN_FLAG=true
			;;
		i)
			INIT_EMPTY_FLAG=true
			;;
		l)
			ORIGIN_REMOTE="$OPTARG"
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

	# Walk up from the starting directory until we find a .gitmodules file.
	# This means you can run the script from src/bin and it will still find
	# src/.gitmodules — you don't have to cd to the repo root first.
	if [[ ! -f "$DEST_REPO_PATH/.gitmodules" ]]; then
		search_dir="$(cd "$DEST_REPO_PATH" && pwd -P)"
		while [[ "$search_dir" != "/" && ! -f "$search_dir/.gitmodules" ]]; do
			search_dir="$(dirname "$search_dir")"
		done
		if [[ -f "$search_dir/.gitmodules" ]]; then
			DEST_REPO_PATH="$search_dir"
		else
			log_error 1 "no .gitmodules found in $DEST_REPO_PATH or any parent directory"
		fi
	fi

	git_validate_repo_path "$DEST_REPO_PATH"

	# Remove stale *.lock files left by crashed git processes.
	# These block operations like `git switch` with "index.lock: File exists".
	# We only touch locks inside .git/modules/ (submodule metadata) and
	# .git/ itself — never inside working-tree submodule checkouts.
	git_dir=$(git rev-parse --git-dir 2>/dev/null)
	while IFS= read -r lock_file; do
		log_warning "removing stale lock: $lock_file"
		rm -f "$lock_file"
	done < <(find "$git_dir" -name "*.lock" -type f 2>/dev/null)
	unset git_dir

	# =========================================================
	# Problem categories (think of each as a different way the
	# three synced things — .gitmodules, index, filesystem — can
	# get out of whack):
	#
	#   NOMAPPING — The git index has a gitlink (a commit pointer)
	#               for a path, but .gitmodules has no entry for it.
	#               Like having a bookmark to a page that isn't in
	#               the table of contents.  Auto-fix: remove the
	#               dangling gitlink from the index.
	#
	#   NOURL     — .gitmodules has a [submodule "foo"] section
	#               but no url = line.  Git can't clone something
	#               with no address.  Auto-fix: delete the broken
	#               section entirely.
	#
	#   STALE     — .gitmodules lists a path that doesn't exist
	#               on disk.  Like a shopping-list entry for a
	#               store that's been demolished.  Auto-fix: remove
	#               the entry from .gitmodules, the index, and
	#               .git/modules/.
	#
	#   EMPTY     — The directory exists on disk but has no .git
	#               inside — it was never initialized (cloned).
	#               Opt-in fix with -i: runs git submodule update
	#               --init to actually clone it.
	#
	#   NOREMOTE  — The submodule directory has no git remote
	#               configured, so there's nowhere to fetch/push.
	#               Manual fix: add a remote with git remote add.
	#
	#   ARCHIVED  — The GitHub repo the submodule points to has
	#               been archived (read-only).  If it's a fork with
	#               a live parent we can unarchive it via the API;
	#               otherwise it needs human judgement.
	#
	#   AUTODELETE — The GitHub repo does not delete a PR's branch
	#               after merge (delete_branch_on_merge is off), so
	#               every squash-merged PR leaves a stale branch
	#               behind.  Auto-fix: turn the setting on via the
	#               API (non-forks with admin access only).
	#
	#   DETACHED  — The submodule's HEAD is a raw commit SHA
	#               instead of a branch name — like being in a car
	#               with no steering wheel.  Auto-fix: git switch
	#               <default branch>.
	#
	#   CONFLICT  — The submodule has unmerged files (merge gone
	#               wrong).  Must be resolved by a human.
	# =========================================================
	declare -a PROBLEMS=()
	declare -a FIXED=()
	HAS_GH=false
	is_command gh && HAS_GH=true

	# =========================================================
	# make_indent depth → 2-space indent string per level
	# =========================================================
	make_indent() { printf '%*s' $(("${1:-0}" * 2)) ''; }

	# =========================================================
	# try_fix: dry-run or apply a fix; record in FIXED[] or PROBLEMS[].
	# usage: try_fix CATEGORY display indent "description" "shell_cmd" ["failure hint"]
	# =========================================================
	try_fix() {
		local category="$1" display="$2" indent="$3" desc="$4" cmd="$5" hint="${6:-}"
		local label="$category: $display"
		if $DRY_RUN_FLAG; then
			echo "${indent}${label} (would run: ${desc})"
			PROBLEMS+=("$label")
		else
			echo "${indent}${label} → fixing: ${desc}"
			if eval "$cmd"; then
				echo "${indent}  FIXED"
				FIXED+=("$label")
			else
				echo "${indent}  FAILED${hint:+ ($hint)}"
				PROBLEMS+=("$label")
			fi
		fi
	}

	# =========================================================
	# remove_submodule_entry: clean up a submodule from .gitmodules,
	# .git/config, the index, and .git/modules/.
	# usage: remove_submodule_entry <dir> <gitmodules> <sm_section> <sm_path>
	# =========================================================
	# shellcheck disable=SC2329,SC2317
	remove_submodule_entry() {
		local dir="$1" gitmodules="$2" sm_section="$3" sm_path="$4"
		git config -f "$gitmodules" --remove-section "$sm_section" 2>/dev/null || true
		git -C "$dir" config --remove-section "$sm_section" 2>/dev/null || true
		git -C "$dir" rm --cached "$sm_path" 2>/dev/null || true
		local git_dir
		git_dir=$(cd "$dir" && git rev-parse --git-dir 2>/dev/null)
		if [[ -n "$git_dir" && -d "$dir/$git_dir/modules/$sm_path" ]]; then
			rm -rf "$dir/$git_dir/modules/$sm_path"
		fi
	}

	# =========================================================
	# check_orphan_gitlinks: hunt for "orphan gitlinks".
	#
	# A gitlink is the special index entry (mode 160000) git uses
	# to point at a submodule commit.  Think of it as a sticky-
	# note on the parent repo saying "at this path, pin commit
	# abc1234 of that other repo."
	#
	# An *orphan* gitlink is one where the sticky-note exists in
	# the index but the matching [submodule "x"] entry in
	# .gitmodules has been deleted (or was never written).  This
	# confuses git status, git submodule, and CI tools.
	#
	# Detection: list everything in HEAD with mode 160000 using
	#   git ls-tree HEAD
	# then cross-check against paths declared in .gitmodules.
	# Anything in the index but not in the file is orphaned.
	#
	# Fix category: NOMAPPING  (auto-fix via git update-index)
	# usage: check_orphan_gitlinks <dir> [depth]
	# =========================================================
	check_orphan_gitlinks() {
		local dir="$1"
		local indent
		indent="$(make_indent "${2:-0}")"

		local gitmodules="$dir/.gitmodules"

		# Collect declared paths from .gitmodules
		declare -A known_paths=()
		if [[ -f "$gitmodules" ]]; then
			local p
			while IFS= read -r p; do
				[[ -n "$p" ]] && known_paths["$p"]=1
			done < <(git config -f "$gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}')
		fi

		# Scan index for gitlinks (mode 160000 = submodule commit pointer)
		local gitlink_path
		while IFS= read -r gitlink_path; do
			[[ -z "$gitlink_path" ]] && continue
			[[ -n "${known_paths[$gitlink_path]+x}" ]] && continue # declared — skip

			local display_path="$gitlink_path"
			[[ "$dir" != "$DEST_REPO_PATH" ]] && display_path="${dir#"$DEST_REPO_PATH"/}/$gitlink_path"

			# Use update-index (not git rm --cached): git rm refuses when
			# .gitmodules has unstaged changes; safe here since NOMAPPING
			# means there's no .gitmodules entry to clean up.
			try_fix NOMAPPING "$display_path" "$indent" \
				"git update-index --force-remove $gitlink_path" \
				"(cd $(printf '%q' "$dir") && git update-index --force-remove $(printf '%q' "$gitlink_path") 2>/dev/null)"
		done < <(cd "$dir" && git ls-tree HEAD 2>/dev/null | grep '^160000' | cut -f2)
	}

	# =========================================================
	# scan_repo: check .gitmodules in a given directory for problems.
	# Auto-fixes NOMAPPING, NOURL, STALE, and DETACHED in-place.
	# Recurses into healthy children.
	#
	# usage: scan_repo <dir> [depth]
	# =========================================================
	scan_repo() {
		local dir="$1"
		local depth="${2:-0}"
		local indent
		indent="$(make_indent "$depth")"

		# Check for orphan gitlinks before scanning .gitmodules
		# (catches cases like app-blue/web where there's no .gitmodules at all)
		check_orphan_gitlinks "$dir" "$depth"

		local gitmodules="$dir/.gitmodules"
		if [[ ! -f "$gitmodules" ]]; then
			log_verbose "${indent}$(basename "$dir"): no .gitmodules, skipping"
			return
		fi

		log_verbose "${indent}scanning $(basename "$dir") ..."

		local line
		while IFS= read -r line; do
			[[ -z "$line" ]] && continue
			local sm_key sm_path
			sm_key=$(echo "$line" | awk '{print $1}')
			sm_path=$(echo "$line" | awk '{print $2}')
			[[ -z "$sm_path" ]] && continue

			# Derive section name: submodule.foo.path → submodule.foo
			local sm_section="${sm_key%.path}"

			local full_path="$dir/$sm_path"
			local display_path="${full_path#"$DEST_REPO_PATH"/}"

			# ---------------------------------------------------------
			# Check 0 — NOURL: Does this .gitmodules section have a url?
			# Every submodule needs a url so git knows where to clone it
			# from.  A section with no url is useless and will break
			# `git submodule update`.  Safe to delete the whole section.
			# ---------------------------------------------------------
			local sm_url
			sm_url=$(git config -f "$gitmodules" --get "${sm_section}.url" 2>/dev/null || true)
			if [[ -z "$sm_url" ]]; then
				try_fix NOURL "$display_path" "$indent" \
					"remove section with no url from .gitmodules" \
					"remove_submodule_entry \"$dir\" \"$gitmodules\" \"$sm_section\" \"$sm_path\""
				continue
			fi

			# ---------------------------------------------------------
			# Check 1 — STALE: Does the submodule directory actually exist?
			# .gitmodules can list a path that was deleted from disk without
			# being properly deregistered (e.g. someone ran `rm -rf sub/`
			# instead of `git rm sub/`).  Stale entries make git confused
			# and slow.  Safe to remove — we clean .gitmodules, the index,
			# and the cached module metadata in .git/modules/.
			# ---------------------------------------------------------
			if [[ ! -d "$full_path" ]]; then
				try_fix STALE "$display_path" "$indent" \
					"remove stale entry from .gitmodules, index, .git/modules/" \
					"remove_submodule_entry \"$dir\" \"$gitmodules\" \"$sm_section\" \"$sm_path\""
				continue
			fi

			# ---------------------------------------------------------
			# Check 2 — EMPTY: Is the submodule actually cloned?
			# The directory exists but contains no .git file/dir, which
			# means git submodule update --init was never run here.  The
			# folder is an empty placeholder.  We don't auto-clone because
			# it could be large or the remote might not be reachable; the
			# user opts in with -i.  Without initialization we can't recurse
			# into this submodule's own children, so we skip it.
			# ---------------------------------------------------------
			if [[ ! -e "$full_path/.git" ]]; then
				if $INIT_EMPTY_FLAG; then
					try_fix EMPTY "$display_path" "$indent" \
						"git submodule update --init -- $sm_path" \
						"(cd $(printf '%q' "$dir") && git submodule update --init -- $(printf '%q' "$sm_path") 2>&1)" \
						"remote may not exist"
				else
					echo "${indent}EMPTY: $display_path (not initialized — pass -i to clone)"
					PROBLEMS+=("EMPTY: $display_path")
				fi
				# Skip recursion if still not initialized after fix attempt
				[[ ! -e "$full_path/.git" ]] && continue
			fi

			# ---------------------------------------------------------
			# Check 3 — NOREMOTE: Does the submodule know where its remote is?
			# A git repo with no remotes can't fetch, pull, or push.  This
			# usually means the submodule was initialized locally but the
			# remote URL was never recorded (or was removed).  We can't
			# guess the right URL, so this is always a manual fix.
			# ---------------------------------------------------------
			if ! (cd "$full_path" && git remote 2>/dev/null | grep -q .); then
				echo "${indent}NOREMOTE: $display_path (no remotes configured)"
				PROBLEMS+=("NOREMOTE: $display_path")
				continue
			fi

			# ---------------------------------------------------------
			# Check 3b — ARCHIVED: Is the upstream GitHub repo read-only?
			# GitHub lets owners "archive" a repo, which freezes it: no new
			# commits, branches, or PRs.  For a submodule that means you can
			# read it but never update it — a dead end.
			#
			# We only call the GitHub API when the `gh` CLI is available.
			# One API call returns all the info we need: archived, fork,
			# parent name, and whether the parent is also archived.
			#
			# Auto-fix decision tree:
			#   archived=false  → nothing to do
			#   archived=true, fork=true, parent alive → unarchive via API
			#   archived=true, not a fork              → report (manual)
			#   archived=true, fork, parent also dead  → report (manual)
			# ---------------------------------------------------------
			if $HAS_GH; then
				local remote_url
				remote_url=$(git -C "$full_path" remote get-url "$ORIGIN_REMOTE" 2>/dev/null || true)
				# owner/repo from the URL. Take the whole last path segment (repo names can
				# contain dots, e.g. my.app) and strip one trailing .git. gh_repo goes into
				# an API path (and an eval'd PATCH), so reject '.'/'..' and anything outside
				# GitHub's name alphabet.
				local gh_owner="" gh_name=""
				if [[ "$remote_url" =~ github\.com[:/]([^/]+)/([^/]+)/?$ ]]; then
					gh_owner="${BASH_REMATCH[1]}"
					gh_name="${BASH_REMATCH[2]%.git}"
				fi
				if [[ "$gh_owner" =~ ^[A-Za-z0-9_.-]+$ && "$gh_name" =~ ^[A-Za-z0-9_.-]+$ &&
					"$gh_owner" != "." && "$gh_owner" != ".." && "$gh_name" != "." && "$gh_name" != ".." ]]; then
					local gh_repo="$gh_owner/$gh_name"
					# Single API call, '|'-separated:
					#   archived fork auto_delete admin parent_name parent_archived
					# '|' is not IFS whitespace, so an empty parent_name stays an empty field
					# (tab would collapse it and shift every later column). GitHub omits
					# delete_branch_on_merge for callers without push access, so it defaults
					# to "unknown" and is never acted on.
					local gh_info is_archived is_fork auto_delete is_admin parent_name parent_archived
					gh_info=$(gh api "repos/$gh_repo" --jq '[
					.archived,
					.fork,
					(.delete_branch_on_merge // "unknown"),
					(.permissions.admin // false),
					(.parent.full_name // ""),
					(.parent.archived // false)
				] | map(tostring) | join("|")' 2>/dev/null || echo "unknown|false|unknown|false||false")
					IFS='|' read -r is_archived is_fork auto_delete is_admin parent_name parent_archived <<<"$gh_info"
					if [[ "$is_archived" == "true" ]]; then
						if [[ "$is_fork" == "true" && -n "$parent_name" && "$parent_archived" != "true" ]]; then
							# Auto-fix: fork with a live parent → unarchive
							try_fix ARCHIVED "$display_path" "$indent" \
								"unarchiving $gh_repo (fork of $parent_name)" \
								"gh api $(printf '%q' "repos/$gh_repo") -X PATCH -f archived=false --silent 2>/dev/null" \
								"may lack admin permissions"
						else
							# Not a fork or parent is also dead → report only
							local extra=""
							[[ "$is_fork" == "true" && "$parent_archived" == "true" ]] && extra=" (fork of $parent_name, also archived)"
							[[ "$is_fork" == "true" && -z "$parent_name" ]] && extra=" (fork, parent deleted)"
							echo "${indent}ARCHIVED: $display_path ($gh_repo is archived${extra})"
							PROBLEMS+=("ARCHIVED: $display_path")
						fi
					fi

					# ---------------------------------------------------------
					# Check 3c — AUTODELETE: does GitHub delete the PR branch on merge?
					# With delete_branch_on_merge off, every squash-merged PR leaves
					# its head branch behind (tne-ai/bin had 37 merged leftovers).
					# Only act when the value is exactly "false": archived repos are
					# read-only, forks (upstream mirrors) are not ours to configure, and
					# "unknown" means the API call failed or we lack push access (GitHub
					# omits the field), so there is nothing we could change anyway.
					# ---------------------------------------------------------
					if [[ "$auto_delete" == "false" && "$is_archived" != "true" && "$is_fork" != "true" ]]; then
						if [[ "$is_admin" == "true" ]]; then
							try_fix AUTODELETE "$display_path" "$indent" \
								"enabling delete_branch_on_merge on $gh_repo" \
								"gh api $(printf '%q' "repos/$gh_repo") -X PATCH -F delete_branch_on_merge=true --silent 2>/dev/null" \
								"may lack admin permissions"
						else
							echo "${indent}AUTODELETE: $display_path ($gh_repo has delete_branch_on_merge off; no admin rights to enable it)"
							PROBLEMS+=("AUTODELETE: $display_path")
						fi
					fi
				fi
			fi

			# ---------------------------------------------------------
			# Check 4 — DETACHED: Is the submodule on a branch?
			# Git normally tracks work on a named branch (like "main").
			# When you check out a specific commit SHA instead of a branch,
			# you enter "detached HEAD" — like reading page 42 directly
			# without a bookmark.  New commits won't go anywhere useful.
			#
			# git submodule update (without --remote) intentionally puts
			# submodules in detached HEAD because it's pinning an exact
			# commit.  This script fixes that so ongoing development can
			# happen on a real branch.  Auto-fix: switch to the remote's
			# default branch (main/master/etc.).
			# ---------------------------------------------------------
			local branch
			branch=$(cd "$full_path" && git branch --show-current 2>/dev/null)
			if [[ -z "$branch" ]]; then
				local head_sha def_branch
				head_sha=$(git -C "$full_path" rev-parse --short HEAD 2>/dev/null || echo "???")
				def_branch=$(cd "$full_path" && git_default_branch "$ORIGIN_REMOTE")
				try_fix DETACHED "$display_path" "$indent" \
					"git switch $def_branch (currently at $head_sha)" \
					"(cd $(printf '%q' "$full_path") && git switch $(printf '%q' "$def_branch") 2>&1)" \
					"branch $def_branch may not exist locally"
			else
				log_verbose "${indent}  ok: $display_path ($branch)"
			fi

			# ---------------------------------------------------------
			# Check 5 — CONFLICT: Are there unresolved merge conflicts?
			# `git diff --diff-filter=U` lists files in the "Unmerged"
			# state — ones where a merge or rebase stopped partway through
			# because git couldn't automatically reconcile two versions.
			# These MUST be fixed by a human before any further git ops
			# will work.  We report the submodule path and move on.
			# ---------------------------------------------------------
			local conflicts
			conflicts=$(git -C "$full_path" diff --name-only --diff-filter=U 2>/dev/null || true)
			if [[ -n "$conflicts" ]]; then
				echo "${indent}CONFLICT: $display_path (unmerged files)"
				PROBLEMS+=("CONFLICT: $display_path")
			fi

			scan_repo "$full_path" $((depth + 1))

		done < <(git config -f "$gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null)
	}

	echo "=== Scanning submodules for problems ==="
	echo "Repo: $DEST_REPO_PATH"
	$DRY_RUN_FLAG && echo "Mode: DRY RUN (no changes will be made)"
	echo ""

	scan_repo "$DEST_REPO_PATH" 0

	echo ""
	echo "==========================================="

	# Summarize fixed
	fixed_total=${#FIXED[@]}
	if ((fixed_total > 0)); then
		echo "Auto-fixed: $fixed_total"
		printf '  %s\n' "${FIXED[@]}"
		echo ""
	fi

	# Summarize remaining problems by category
	nomapping=0 nourl=0 stale=0 empty=0 noremote=0 archived=0 autodelete=0 detached=0 conflict=0
	for p in "${PROBLEMS[@]+"${PROBLEMS[@]}"}"; do
		case "$p" in
		NOMAPPING:*) ((nomapping++)) || true ;;
		NOURL:*) ((nourl++)) || true ;;
		STALE:*) ((stale++)) || true ;;
		EMPTY:*) ((empty++)) || true ;;
		NOREMOTE:*) ((noremote++)) || true ;;
		ARCHIVED:*) ((archived++)) || true ;;
		AUTODELETE:*) ((autodelete++)) || true ;;
		DETACHED:*) ((detached++)) || true ;;
		CONFLICT:*) ((conflict++)) || true ;;
		esac
	done

	total=${#PROBLEMS[@]}
	# Note: this script only fixes problems — it does NOT commit or push.
	# git-submodule.sh push calls this as Step 0 and handles
	# committing the fixes itself. This avoids circular dependencies.
	log_verbose "doctor does not commit; caller handles commit+push"

	if [[ "$total" -eq 0 ]]; then
		((fixed_total > 0)) && echo "All problems were auto-fixed (not yet committed)." ||
			echo "No problems found. All submodules are healthy."
		popd >/dev/null || true
		exit 0
	fi

	echo "Remaining problems: $total"
	((nomapping > 0)) && echo "  NOMAPPING (orphan gitlink):  $nomapping"
	((nourl > 0)) && echo "  NOURL (no url in section):   $nourl"
	((stale > 0)) && echo "  STALE (missing path):        $stale"
	((empty > 0)) && echo "  EMPTY (not initialized):     $empty"
	((noremote > 0)) && echo "  NOREMOTE (no remotes):       $noremote"
	((archived > 0)) && echo "  ARCHIVED (read-only repo):   $archived"
	((autodelete > 0)) && echo "  AUTODELETE (branches kept):  $autodelete"
	((detached > 0)) && echo "  DETACHED (detached HEAD):    $detached"
	((conflict > 0)) && echo "  CONFLICT (merge conflict):   $conflict"
	echo ""
	echo "Manual fixes needed:"
	((nomapping > 0)) && echo "  NOMAPPING: git update-index --force-remove failed; manually remove the gitlink"
	((nourl > 0)) && echo "  NOURL: Auto-fix failed; manually edit .gitmodules to remove the section"
	((stale > 0)) && {
		echo "  STALE: Auto-fix failed for $stale entries (section not found in .gitmodules)"
		echo "    Manually remove: git rm --cached <path> && edit .gitmodules"
	}
	((empty > 0)) && {
		echo "  EMPTY: Initialize with -i flag, or manually:"
		echo "    $SCRIPTNAME -i -p $DEST_REPO_PATH  # auto-init all empty submodules"
		echo "    git submodule update --init <path>  # init one at a time"
		echo "    # or remove: git rm <path> && edit .gitmodules"
	}
	((noremote > 0)) && {
		echo "  NOREMOTE: Add a remote to the submodule:"
		echo "    cd <path> && git remote add origin <url>"
	}
	((archived > 0)) && {
		echo "  ARCHIVED: These repos are archived on GitHub (not forks, or parent also dead)."
		echo "    Consider removing: git rm <path> && edit .gitmodules"
		echo "    Or unarchive manually: gh api repos/<owner>/<repo> -X PATCH -f archived=false"
	}
	((autodelete > 0)) && {
		echo "  AUTODELETE: delete_branch_on_merge is off and was not enabled (needs repo admin, or the API call failed). As an admin run:"
		echo "    gh api repos/<owner>/<repo> -X PATCH -F delete_branch_on_merge=true"
	}
	((detached > 0)) && {
		echo "  DETACHED: Switch failed. Create the branch or fetch first:"
		echo "    cd <path> && git fetch origin && git switch main"
	}
	((conflict > 0)) && {
		echo "  CONFLICT: Resolve merge conflicts in the submodule:"
		echo "    cd <path> && git mergetool  # or manually resolve and git add"
	}
	echo ""
	echo "Fix these issues, then re-run: $SCRIPTNAME -p $DEST_REPO_PATH"
	popd >/dev/null || true
	exit 1
}

# ============ verb: reset (was git-submodule-reset.sh) ============
# Reset submodules when they break
cmd_reset() {
	local SCRIPTNAME="git-submodule.sh reset"
	OPTIND=1
	DEBUGGING="${DEBUGGING:-false}"
	VERBOSE="${VERBOSE:-false}"
	FORCE="${FORCE:-false}"
	DRY_RUN="${DRY_RUN:-false}"
	DRY_RUN_FLAG="${DRY_RUN_FLAG:-""}"
	export FLAGS="${FLAGS:-""}"
	while getopts "hdvn:" opt; do
		case "$opt" in
		h)
			cat <<-EOF
				DESTRUCTIVE: git reset --hard and git clean -xfd on the parent and every submodule,
				then re-init submodules. Discards all uncommitted work.
				    usage: $SCRIPTNAME [ flags ]
				    flags: -h help
						-d debug $($DEBUGGING && echo "off" || echo "on")
						-v verbose $($VERBOSE && echo "off" || echo "on")
					-n Dry run (default: DRY_RUN)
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
			# add the -v which works for many commands
			export FLAGS+=" -v "
			;;
		n)
			DRY_RUN=true
			DRY_RUN_FLAG="-$opt"
			;;
		*)
			echo "no -$opt" >&2
			;;
		esac
	done
	shift $((OPTIND - 1))
	# shellcheck source=./include.sh
	if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
	source_lib lib-util.sh

	CMDS=(
		"git reset --hard"
		"git clean -xfd"
	)
	PARENT_CMDS=(
		"git submodule update --init --recursive --remote"
	)

	log_verbose "clean the parent repo"

	# shellcheck disable=SC2086
	util_git_cmd $DRY_RUN_FLAG "${CMDS[@]}"
	# shellcheck disable=SC2086
	util_git_cmd $DRY_RUN_FLAG "${PARENT_CMDS[@]}"

	log_verbose "now clean the subdirectories"
	# shellcheck disable=SC2086
	util_git_cmd -s $DRY_RUN_FLAG "${CMDS[@]}"
}

# ============ verb: install (was git-submodule-bootstrap.sh) ============
# Install lib templates into submodule repos
# Uses git submodule foreach to run make install-repo in each submodule
# If no Makefile exists, copies Makefile.base from lib first
cmd_install() {
	local SCRIPTNAME="git-submodule.sh install"
	DEBUGGING="${DEBUGGING:-false}"
	VERBOSE="${VERBOSE:-false}"
	FORCE="${FORCE:-false}"
	DRY_RUN="${DRY_RUN:-false}"

	OPTIND=1
	export FLAGS="${FLAGS:-""}"

	while getopts "hdvnf" opt; do
		case "$opt" in
		h)
			cat <<-EOF
				Runs make install-repo and install-pre-commit via git submodule foreach
				    usage: $SCRIPTNAME [ flags ] [ repo_dirs... ]
				    flags: -h help
				           -d $($DEBUGGING && echo "no ")debugging
				           -v $($VERBOSE && echo "not ")verbose
				           -n $($DRY_RUN && echo "no ")dry run
				           -f $($FORCE && echo "do not ")force overwrite even if target exists
				    positional: repo directories containing submodules
				               (default: \$SOURCE_DIR/{bin,lib,app,demo})

				If a submodule has no Makefile, copies Makefile.base from lib first.
				Then runs make install-repo (copies .gitignore, .pre-commit-config.yaml,
				.github/workflows, etc.) and make install-pre-commit.
				Only copies if the target does not exist. Use -f to force overwrite.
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
		n)
			DRY_RUN="$($DRY_RUN && echo false || echo true)"
			export DRY_RUN
			;;
		f)
			FORCE="$($FORCE && echo false || echo true)"
			export FORCE
			;;
		*)
			echo "no flag -$opt"
			;;
		esac
	done
	shift $((OPTIND - 1))
	# shellcheck disable=SC1091
	if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

	source_lib lib-debug.sh

	LIB_DIR="${LIB_DIR:-"$SOURCE_DIR/lib"}"
	MAKEFILE_BASE="$LIB_DIR/Makefile.base"

	# positional args override default
	if (($# > 0)); then
		DEST_REPO=("$@")
	else
		DEST_REPO=("$SOURCE_DIR/bin" "$SOURCE_DIR/lib" "$SOURCE_DIR/app" "$SOURCE_DIR/demo")
	fi

	log_verbose "DEST_REPO=${DEST_REPO[*]}"
	log_verbose "LIB_DIR=$LIB_DIR"
	log_verbose "FORCE=$FORCE"

	if [[ ! -f $MAKEFILE_BASE ]]; then
		log_error 2 "Makefile.base not found: $MAKEFILE_BASE"
	fi

	for repo_dir in "${DEST_REPO[@]}"; do
		if [[ ! -d $repo_dir ]]; then
			log_warning "directory not found: $repo_dir"
			continue
		fi

		log_message "processing $repo_dir itself and its submodules"

		# export so the subshell in git submodule foreach can see them
		DRY_FLAG=""
		if $DRY_RUN; then DRY_FLAG="-n"; fi
		export FORCE DRY_RUN DRY_FLAG MAKEFILE_BASE WS_DIR

		# First: bootstrap the repo directory itself (not just its submodules)
		if [[ -d "$repo_dir" ]]; then
			log_verbose "bootstrapping repo itself: $repo_dir"
			# shellcheck disable=SC2086
			rsync -vL --chmod=F664 --ignore-existing $DRY_FLAG "$MAKEFILE_BASE" "$repo_dir/Makefile"
			if grep -q include.mk "$repo_dir/Makefile" 2>/dev/null; then
				# shellcheck disable=SC2086
				make -C "$repo_dir" $DRY_FLAG install-repo FORCE="$FORCE" ||
					log_verbose "WARNING: make install-repo failed in $repo_dir"
				# shellcheck disable=SC2086
				make -C "$repo_dir" $DRY_FLAG install-pre-commit FORCE="$FORCE" ||
					log_verbose "WARNING: make install-pre-commit failed in $repo_dir"
			else
				log_verbose "no install-repo target in $repo_dir, skipping"
			fi
		fi

		# Then: bootstrap each submodule inside this repo
		# shellcheck disable=SC2016 # variables expand via export in subshell
		git -C "$repo_dir" submodule foreach \
			'rsync -vL --chmod=F664 --ignore-existing $DRY_FLAG "$MAKEFILE_BASE" Makefile
		if grep -q include.mk Makefile 2>/dev/null; then
			make $DRY_FLAG install-repo FORCE="$FORCE" || echo "WARNING: make install-repo failed in $name"
			make $DRY_FLAG install-pre-commit FORCE="$FORCE" || echo "WARNING: make install-pre-commit failed in $name"
		else
			echo "WARNING: no install-repo target in $name, skipping"
		fi'
	done

	log_message "done"
}

# ============ verb: hooks (was git-submodule-pre-commit.sh) ============
# Standardize pre-commit hooks across all tne-ai owned submodules.
# Discovers submodules from .gitmodules (never a hardcoded list — see
# r-cto-dev98-makefile Law XIV) and, for each one whose remote is under
# the tne-ai GitHub org (extern/* third-party submodules are skipped),
# installs the pre-commit git hook if the submodule has its own
# .pre-commit-config.yaml.
cmd_hooks() {
	local SCRIPTNAME="git-submodule.sh hooks"
	DEBUGGING="${DEBUGGING:-false}"
	VERBOSE="${VERBOSE:-false}"
	OPTIND=1
	ORG_FILTER="${ORG_FILTER:-tne-ai}"
	DEST_REPO_PATH="${DEST_REPO_PATH:-"$PWD"}"
	DRY_RUN_FLAG="${DRY_RUN_FLAG:-false}"
	FORCE_FLAG="${FORCE_FLAG:-false}"
	export FLAGS="${FLAGS:-""}"
	while getopts "hdvnfo:p:" opt; do
		case "$opt" in
		h)
			cat <<-EOF
				Install pre-commit git hooks in every ${ORG_FILTER} submodule that
				has its own .pre-commit-config.yaml. Submodules from other orgs
				(e.g. extern/*) are skipped.

				    usage: $SCRIPTNAME [ flags ]
				    flags: -h help
				           -d debug $($DEBUGGING && echo "off" || echo "on")
				           -v verbose $($VERBOSE && echo "off" || echo "on")
				           -n dry run — report only, install nothing (default: $DRY_RUN_FLAG)
				           -f force reinstall even if hook already present (default: $FORCE_FLAG)
				           -o GitHub org to scope to (default: $ORG_FILTER)
				           -p path to the repo whose .gitmodules to read (default: $DEST_REPO_PATH)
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
		n)
			DRY_RUN_FLAG=true
			;;
		f)
			FORCE_FLAG=true
			;;
		o)
			ORG_FILTER="$OPTARG"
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

	git_validate_repo_path "$DEST_REPO_PATH"

	GITMODULES="$DEST_REPO_PATH/.gitmodules"
	if [[ ! -f "$GITMODULES" ]]; then
		log_error 1 "no .gitmodules found at $DEST_REPO_PATH"
	fi

	if ! is_command pre-commit; then
		log_error 1 "pre-commit is not installed — run: brew install pre-commit (or: make install-deps)"
	fi

	declare -a INSTALLED=()
	declare -a SKIPPED_NO_CONFIG=()
	declare -a SKIPPED_OTHER_ORG=()
	declare -a FAILED=()

	echo "=== Standardizing pre-commit hooks across $ORG_FILTER submodules ==="
	echo "Repo: $DEST_REPO_PATH"
	$DRY_RUN_FLAG && echo "Mode: DRY RUN (no hooks will be installed)"
	echo ""

	while IFS= read -r sm_path; do
		[[ -z "$sm_path" ]] && continue
		sm_key=$(git config -f "$GITMODULES" --get-regexp '^submodule\..*\.path$' |
			awk -v p="$sm_path" '$2 == p {print $1}' | head -1)
		sm_section="${sm_key%.path}"
		sm_url=$(git config -f "$GITMODULES" --get "${sm_section}.url" 2>/dev/null || true)

		full_path="$DEST_REPO_PATH/$sm_path"

		case "$sm_url" in
		*github.com[:/]"$ORG_FILTER"/*) ;;
		*)
			log_verbose "skip $sm_path (not a $ORG_FILTER repo: $sm_url)"
			SKIPPED_OTHER_ORG+=("$sm_path")
			continue
			;;
		esac

		if [[ ! -e "$full_path/.git" ]]; then
			log_verbose "skip $sm_path (not initialized)"
			continue
		fi

		if [[ ! -f "$full_path/.pre-commit-config.yaml" ]]; then
			SKIPPED_NO_CONFIG+=("$sm_path")
			continue
		fi

		already_installed=false
		if [[ -f "$full_path/.git/hooks/pre-commit" ]] && grep -q "pre-commit.com" "$full_path/.git/hooks/pre-commit" 2>/dev/null; then
			already_installed=true
		fi

		if $already_installed && ! $FORCE_FLAG; then
			log_verbose "ok: $sm_path already has pre-commit hook installed"
			INSTALLED+=("$sm_path (already installed)")
			continue
		fi

		if $DRY_RUN_FLAG; then
			echo "would install: $sm_path"
			INSTALLED+=("$sm_path (dry-run)")
			continue
		fi

		if (cd "$full_path" && pre-commit install --hook-type pre-commit --hook-type pre-push >/dev/null 2>&1); then
			echo "installed: $sm_path"
			INSTALLED+=("$sm_path")
		else
			echo "FAILED: $sm_path"
			FAILED+=("$sm_path")
		fi
	done < <(git config -f "$GITMODULES" --get-regexp '^submodule\..*\.path$' | awk '{print $2}')

	echo ""
	echo "==========================================="
	echo "Installed/OK: ${#INSTALLED[@]}"
	((${#INSTALLED[@]} > 0)) && printf '  %s\n' "${INSTALLED[@]}"
	echo "Skipped (no .pre-commit-config.yaml): ${#SKIPPED_NO_CONFIG[@]}"
	((${#SKIPPED_NO_CONFIG[@]} > 0)) && printf '  %s\n' "${SKIPPED_NO_CONFIG[@]}"
	echo "Skipped (not $ORG_FILTER org): ${#SKIPPED_OTHER_ORG[@]}"

	if ((${#FAILED[@]} > 0)); then
		echo "Failed: ${#FAILED[@]}"
		printf '  %s\n' "${FAILED[@]}"
		exit 1
	fi

	exit 0
}

# ============ verb: add (was git-submodule-fork-init.sh) ============
# Creates a new organization with specific
# helper repos for things like shared bin, lib directories
cmd_add() {
	local SCRIPTNAME="git-submodule.sh add"
	DEBUGGING="${DEBUGGING:-false}"
	VERBOSE="${VERBOSE:-false}"
	OPTIND=1
	GITHUB_URL="${GITHUB_URL:-"git@github.com:"}"
	UPSTREAM_ORG="${UPSTREAM_ORG:-richtong}"
	REPOS="${REPOS:-"bin lib docker user/rich"}"
	DEST_REPO_PATH="${DEST_REPO_PATH:-"$PWD"}"
	DRY_RUN_FLAG="${DRY_RUN_FLAG:-false}"
	DRY_RUN_ARG="${DRY_RUN_ARG:-""}"
	export FLAGS="${FLAGS:-""}"
	while getopts "hdvug:u:r:p:n" opt; do
		case "$opt" in
		h)
			cat <<-EOF
				Creates a new organization while adding submodules to shared repos
				    usage: $SCRIPTNAME [ flags ]
				    flags: -h help"
						-d debug $($DEBUGGING && echo "off" || echo "on")
						-v verbose $($VERBOSE && echo "off" || echo "on")
						   -n dry ruN of commands (default: $DRY_RUN_FLAG)
				           -u Upstream Org to clone from (default: $UPSTREAM_ORG)
				           -g Git repo Url (default: $GITHUB_URL)
				           -r list of repos to use (default:$REPOS)
				           -p The path to the repo being created (default: $DEST_REPO_PATH)
				    Note that repos cannot have white space in their names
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
		n)
			DRY_RUN_FLAG=true
			DRY_RUN_ARG="-$opt"
			;;
		u)
			UPSTREAM_ORG="$OPTARG"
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

	log_verbose "Got to the "
	git_validate_repo_path "$DEST_REPO_PATH"

	COMMANDS=(
		"gh fork \"$GITHUB_URL:$UPSTREAM_ORG/$repo\" --clone=false"
		"git submodule add \"$GITHUB_URL:$(git_organization)/$repo\" \"$repo\""
		"push \"$repo\" >/dev/null"
		"git remote add upstream \"$GITHUB_URL:$UPSTREAM_ORG/$repo\""
		"git fetch upstream"
	)

	for repo in $REPOS; do
		# shellcheck disable=SC2086
		util_git_cmd $DRY_RUN_ARG "${COMMANDS[@]}"
	done

	log_verbose "add remote default"
	"$SELF" track
	log_verbose "switch to remote default branches"
	"$SELF" pull -S
	log_verbose "get latest from default branches"
	"$SELF" pull
}

# ============ verb: rm (was git-submodule-rm.sh) ============
# Change the origin of a cloned submodule
# This is actually much hard than it looks there do not seem to
# https://gist.github.com/myusuf3/7f645819ded92bda6677
cmd_rm() {
	local SCRIPTNAME="git-submodule.sh rm"
	DEBUGGING="${DEBUGGING:-false}"
	VERBOSE="${VERBOSE:-false}"
	OPTIND=1
	ROOT="${ROOT:-""}"
	MAIN="${MAIN:-""}"
	REPOS="${REPOS:-""}"
	FORCE="${FORCE:-false}"
	export FLAGS="${FLAGS:-""}"
	while getopts "hdvm:fr:" opt; do
		case "$opt" in
		h)
			cat <<-EOF
				    Delete git submodule
				    usage: $SCRIPTNAME [ flags ] [ submodule_within_main_repo_full_relative_to_main ]
				    flags: -h help
						-d debug $($DEBUGGING && echo "off" || echo "on")
						-v verbose $($VERBOSE && echo "off" || echo "on")
				           -m location of the submodules the default is SOURCEDIR/extern
				           -f the default is dry run this is so destructive force to do the work
				           -r root of the repo the default is SOURCE_DIR note if
							  you are using a different source then set like ~/wsn/git/src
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
		m)
			MAIN="$OPTARG"
			;;
		f)
			FORCE=true
			;;
		r)
			ROOT="$OPTARG"
			;;
		*)
			echo "no -$opt" >&2
			;;
		esac
	done
	shift $((OPTIND - 1))
	# shellcheck source=./include.sh
	if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
	source_lib lib-util.sh

	if ! in_os mac; then
		log_warning only tested on the Mac
	fi

	if [[ -z $ROOT ]]; then
		ROOT="$SOURCE_DIR"
	fi
	log_verbose "root of repo where .git lives is ROOT=$ROOT"

	if [[ -z $MAIN ]]; then
		MAIN="$ROOT/extern"
	fi

	log_verbose "parent of external submodules is MAIN=$MAIN"

	ROOT_GIT="$ROOT/.git"
	if [[ -f "$ROOT/.git" ]]; then
		log_verbose "$ROOT/.git" is a file redirecting to true cache of modules
		ROOT_GIT="$(realpath "$ROOT/$(awk '{print $2}' <"$ROOT/.git")")"
	fi
	log_verbose "ROOT_GIT=$ROOT_GIT"

	if [[ ! -e $ROOT_GIT ]]; then
		log_error 2 "Could not find root of git module cache at $ROOT_GIT"
	fi

	log_verbose arguments left are $#
	if (($# > 0)); then
		log_verbose "found arguments taking set REPOS to  $*"
		REPOS="$*"
	fi
	log_verbose "moving to $MAIN"
	if ! pushd "$MAIN" >/dev/null; then
		log_error 2 "no $MAIN"
	fi
	if ! $FORCE; then
		log_warning dryrun: "Will remove repos at $MAIN"
	fi
	log_verbose "looking for $REPOS"

	# In the modules, git uses path relative to root
	module_path="$(realpath --relative-to="$ROOT" "$MAIN")"
	log_verbose ".git modules relative path is module_path=$module_path"

	for repo_path in $REPOS; do
		log_verbose "git rm $repo_path"
		if $FORCE && git rm "$repo_path"; then
			log_verbose "git rm $repo_path succeeded"
			continue
		fi
		log_warning "git rm $repo_path failed using manual"

		log_verbose "In directory $PWD"
		repo="$(realpath --relative-to="$MAIN" "$repo_path")"
		log_verbose cleaning "$repo relative to $MAIN"
		log_warning "about to run git submodule deinit -f $repo"
		if $FORCE; then
			if ! git submodule deinit -f "$repo"; then
				log_error 1 "could not git submodule deinit -f $repo"
			fi
		fi

		if [[ ! -e $repo ]]; then
			log_warning "$MAIN/$repo does not exist so skip trying to remove it"
		elif ! $FORCE; then
			log_warning dryrun: git rm -rf "$repo" and rm-rf "$repo" if that fails
		elif [[ -e $repo ]] && ! git rm -rf "$repo"; then
			log_warning "try to git rm main repo at $repo"
			if ! rm -rf "$repo"; then
				log_warning rm -rf "$repo" also failed
			fi
		fi
		repo_in_git="$ROOT_GIT/modules/$module_path/$repo"
		if [[ ! -e $repo_in_git ]]; then
			log_warning "Repo in git at $repo_in_git not found"
		elif ! $FORCE; then
			log_warning dryrun: rm -rf "$repo_in_git"
		elif ! rm -rf "$repo_in_git"; then
			log_warning "removing rm -rf failed for $repo_in_git"
		fi
		# if this is a submodule inside another repo then
		# .git will actually be a pointer

		if ! $FORCE; then
			log_warning dryrun: git commit -m "Deleted submodule $repo"
		elif ! git commit -m "Deleted submodule $repo"; then
			log_warning git commit -m "Deleted submodule $repo" failed
		fi
	done
	popd >/dev/null || true

	if ! $FORCE; then
		log_warning dryrun: to actually make the change rerun with FORCE flag
	fi

	if $VERBOSE || $FORCE; then
		log_warning current submodules are
		git submodule
	fi
}

# ============ dispatcher ============
usage() {
	cat <<-EOF
		usage: $(basename "$0") <verb> [ flags ] [ args... ]
		verbs: pull track push fix reset install hooks add rm
		run '$(basename "$0") <verb> -h' for verb help
	EOF
}

verb="${1:-pull}"
if [[ $# -gt 0 ]]; then shift; fi
case "$verb" in
-h | --help | help) usage ;;
pull | track | push | fix | reset | install | hooks | add | rm)
	# subshell so a verb's exit never leaks and its variables stay isolated
	(cmd_"$verb" "$@")
	;;
*)
	echo "unknown verb: $verb" >&2
	usage >&2
	exit 2
	;;
esac
