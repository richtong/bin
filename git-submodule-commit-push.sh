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
COMMIT_DIRTY="${COMMIT_DIRTY:-false}"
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
			           -a auto-commit dirty submodules before pushing (default: $COMMIT_DIRTY)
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
# auto_commit_depth_first: recursively commit dirty submodules
# from leaves upward. Uses non-recursive foreach at each level
# to avoid fataling on broken nested submodules.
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
		# shellcheck disable=SC2086
		$DRY_RUN git add -A
		# shellcheck disable=SC2086
		$DRY_RUN git commit -m "$COMMIT_MSG" ||
			log_verbose "${indent}warning: $name commit failed"
		((dirty_count++)) || true
	fi
	popd >/dev/null || true
}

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

		# Auto-commit dirty working tree if -a flag is set
		if $COMMIT_DIRTY; then
			if [[ -n "$(git status --porcelain 2>/dev/null)" ]]; then
				echo "auto-commit: $repo (dirty)"
				$DRY_RUN git add -A
				$DRY_RUN git commit -m "$COMMIT_MSG" || log_verbose "warning: $repo commit failed"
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
	# 1. set-branch.sh  → configure .gitmodules tracking
	# 2. update.sh -R   → init + sync + switch default + pull --rebase
	# 3. foreach         → upstream rebase + push (unique to commit-push)
	# =========================================================
	log_verbose "recursive mode: all submodules"

	# Step 1: Set default branch tracking via the dedicated script.
	log_verbose "step 1: set default branch tracking for submodules"
	# shellcheck disable=SC2086
	"$SCRIPT_DIR/git-submodule-set-branch.sh" $DRY_RUN_ARG -l "$ORIGIN_REMOTE" -p "$DEST_REPO_PATH" ||
		log_verbose "warning: set-branch script had failures"

	# Step 2: Init, sync, switch to default, and pull via update script.
	# The -R flag uses --rebase instead of --ff-only so local commits
	# are replayed on top of remote changes (needed before pushing).
	log_verbose "step 2: update submodules (init + switch + pull --rebase)"
	# shellcheck disable=SC2086
	"$SCRIPT_DIR/git-submodule-update.sh" -R $DRY_RUN_ARG -l "$ORIGIN_REMOTE" -p "$DEST_REPO_PATH" ||
		log_verbose "warning: update script had failures"

	# Step 2.5: Auto-commit dirty submodules (if -a flag is set).
	# Depth-first: recurses into nested submodules and commits from
	# leaves upward, so parent submodules see new commits from children
	# when they run git add -A. Uses non-recursive foreach at each
	# level to skip broken .gitmodules entries gracefully.
	if $COMMIT_DIRTY; then
		log_verbose "step 2.5: auto-committing dirty submodules (depth-first)"
		dirty_count=0
		while IFS= read -r submod_path; do
			[[ -z "$submod_path" ]] && continue
			auto_commit_depth_first "$submod_path" 1
		done < <(git submodule foreach --quiet 'pwd' 2>/dev/null)
		echo "--- auto-committed $dirty_count dirty submodule(s) ---"
	else
		log_verbose "skipping dirty submodule commit (pass -a to enable)"
	fi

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
			$DRY_RUN git push "$UPSTREAM_REMOTE" "$origin_default:$upstream_default" $FORCE ||
				log_verbose "warning: $local_name push to upstream failed"
		fi

		# Push to origin
		log_verbose "$local_name: pushing to $ORIGIN_REMOTE"
		# shellcheck disable=SC2086
		$DRY_RUN git push $FORCE ||
			log_verbose "warning: $local_name push to origin failed"

		popd >/dev/null || true
	done < <(git submodule foreach --recursive --quiet 'pwd' 2>/dev/null)
fi

# Commit and push updated submodule references in parent repo.
# The parent repo may itself be a submodule (e.g., app is a submodule of src),
# so it could be in detached HEAD from a prior `git submodule update`.
log_verbose "checking for submodule reference changes..."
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
	$DRY_RUN git add -A
	$DRY_RUN git commit -m "$COMMIT_MSG" || log_verbose "warning: parent commit failed"
	$DRY_RUN git pull --rebase || true
	$DRY_RUN git push
elif ! git diff --quiet 2>/dev/null; then
	log_verbose "committing updated submodule references"
	$DRY_RUN git add -u
	$DRY_RUN git commit -m "chore: update submodule references"
	$DRY_RUN git pull --rebase || true
	$DRY_RUN git push
else
	log_verbose "no changes to commit"
fi

popd >/dev/null || true
