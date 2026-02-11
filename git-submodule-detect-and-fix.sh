#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Scan a repo's submodules (recursively) for problems that would break
## other git-submodule-* scripts. Auto-fixes easy problems (stale entries,
## detached HEAD, uninitialized submodules), then calls commit-push to
## commit and push the fixes. Reports unfixable issues with instructions
## and exits non-zero if any remain.
##
##@author Rich Tong
##@returns 0 if all clean (or all fixed), 1 if unfixed problems remain
#
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}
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
			commit-push the fixes via git-submodule-commit-push.sh.

			Auto-fixes (applied immediately unless -n):
			  NOMAPPING → gitlink in index with no .gitmodules entry
			  NOURL     → .gitmodules section with no url
			  STALE     → .gitmodules entry with no directory on disk
			  DETACHED  → git switch <default branch>

			Opt-in fixes (require -i flag):
			  EMPTY     → git submodule update --init <path>

			After fixes, calls commit-push to commit and push all changes.

			Auto-fix (requires gh CLI + admin access):
			  ARCHIVED  → unarchive if fork with live parent

			Reported (manual action needed):
			  ARCHIVED  → non-fork or parent also dead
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

# If DEST_REPO_PATH has no .gitmodules, walk up to find the nearest
# parent that does. This lets you run the script from any subdirectory
# (e.g., src/bin) and it will find src/.gitmodules automatically.
if [[ ! -f "$DEST_REPO_PATH/.gitmodules" ]]; then
	search_dir="$(cd "$DEST_REPO_PATH" && pwd -P)"
	found=false
	while [[ "$search_dir" != "/" ]]; do
		if [[ -f "$search_dir/.gitmodules" ]]; then
			DEST_REPO_PATH="$search_dir"
			found=true
			break
		fi
		search_dir="$(dirname "$search_dir")"
	done
	if ! $found; then
		echo "error: no .gitmodules found in $DEST_REPO_PATH or any parent directory"
		exit 1
	fi
fi

if ! pushd "$DEST_REPO_PATH" >/dev/null; then
	log_error 1 "no $DEST_REPO_PATH"
fi

if ! git_repo; then
	log_error 2 "$DEST_REPO_PATH is not a git repo"
fi

# =========================================================
# Problem categories:
#   NOMAPPING - gitlink in index but no .gitmodules entry  (auto-fix)
#   NOURL     - .gitmodules section has no url             (auto-fix)
#   STALE     - .gitmodules path doesn't exist on disk     (auto-fix)
#   EMPTY     - path exists but not initialized            (opt-in -i)
#   NOREMOTE  - submodule has no configured remote         (manual fix)
#   ARCHIVED  - remote repo is archived on GitHub          (auto-fix forks)
#   DETACHED  - submodule is in detached HEAD              (auto-fix)
#   CONFLICT  - submodule has merge conflicts              (manual fix)
# =========================================================
declare -a PROBLEMS=()
declare -a FIXED=()
HAS_GH=false
if command -v gh &>/dev/null; then HAS_GH=true; fi

# =========================================================
# remove_submodule_entry: clean up a submodule from .gitmodules,
# .git/config, the index, and .git/modules/.
# usage: remove_submodule_entry <dir> <gitmodules> <sm_section> <sm_path>
# =========================================================
remove_submodule_entry() {
	local dir="$1" gitmodules="$2" sm_section="$3" sm_path="$4"
	# 1. Remove the section from .gitmodules
	git config -f "$gitmodules" --remove-section "$sm_section" 2>/dev/null || true
	# 2. Remove from .git/config if present
	(cd "$dir" && git config --remove-section "$sm_section" 2>/dev/null || true)
	# 3. Remove from the index if cached
	(cd "$dir" && git rm --cached "$sm_path" 2>/dev/null || true)
	# 4. Remove .git/modules/<sm_path> if it exists
	local git_dir
	git_dir=$(cd "$dir" && git rev-parse --git-dir 2>/dev/null)
	if [[ -n "$git_dir" && -d "$dir/$git_dir/modules/$sm_path" ]]; then
		rm -rf "$dir/$git_dir/modules/$sm_path"
	fi
}

# =========================================================
# check_orphan_gitlinks: find gitlinks in the index that have
# no corresponding entry in .gitmodules (NOMAPPING).
# Auto-fix: git rm --cached <path>
#
# usage: check_orphan_gitlinks <dir> [depth]
# =========================================================
check_orphan_gitlinks() {
	local dir="$1"
	local depth="${2:-0}"
	local indent=""
	for ((i = 0; i < depth; i++)); do indent+="  "; done

	local gitmodules="$dir/.gitmodules"

	# Collect declared paths from .gitmodules into an associative array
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
		# Skip if it's declared in .gitmodules
		if [[ -n "${known_paths[$gitlink_path]+x}" ]]; then
			continue
		fi
		local display_path="${dir#"$DEST_REPO_PATH"/}/$gitlink_path"
		[[ "$dir" == "$DEST_REPO_PATH" ]] && display_path="$gitlink_path"
		if $DRY_RUN_FLAG; then
			echo "${indent}NOMAPPING: $display_path (would run: git rm --cached $gitlink_path)"
			PROBLEMS+=("NOMAPPING: $display_path")
		else
			echo "${indent}NOMAPPING: $display_path → fixing: git rm --cached $gitlink_path"
			if (cd "$dir" && git rm --cached "$gitlink_path" 2>/dev/null); then
				echo "${indent}  FIXED"
				FIXED+=("NOMAPPING: $display_path")
			else
				echo "${indent}  FAILED"
				PROBLEMS+=("NOMAPPING: $display_path")
			fi
		fi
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
	local indent=""
	for ((i = 0; i < depth; i++)); do indent+="  "; done

	# Check for orphan gitlinks before scanning .gitmodules
	# (catches cases like app-blue/web where there's no .gitmodules at all)
	check_orphan_gitlinks "$dir" "$depth"

	local gitmodules="$dir/.gitmodules"
	if [[ ! -f "$gitmodules" ]]; then
		log_verbose "${indent}$(basename "$dir"): no .gitmodules, skipping"
		return
	fi

	log_verbose "${indent}scanning $(basename "$dir") ..."

	# Parse .gitmodules for declared submodule paths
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
		# Check 0: Does the section have a URL?
		# Auto-fix: remove the broken section entirely
		# ---------------------------------------------------------
		local sm_url
		sm_url=$(git config -f "$gitmodules" --get "${sm_section}.url" 2>/dev/null || true)
		if [[ -z "$sm_url" ]]; then
			if $DRY_RUN_FLAG; then
				echo "${indent}NOURL: $display_path (would remove section with no url)"
				PROBLEMS+=("NOURL: $display_path")
			else
				echo "${indent}NOURL: $display_path → fixing: removing section with no url"
				remove_submodule_entry "$dir" "$gitmodules" "$sm_section" "$sm_path"
				echo "${indent}  FIXED"
				FIXED+=("NOURL: $display_path")
			fi
			continue
		fi

		# ---------------------------------------------------------
		# Check 1: Does the path exist on disk?
		# Auto-fix: remove stale entry from .gitmodules, index, and .git/modules/
		# ---------------------------------------------------------
		if [[ ! -d "$full_path" ]]; then
			if $DRY_RUN_FLAG; then
				echo "${indent}STALE: $display_path (would remove from .gitmodules, index, .git/modules/)"
				PROBLEMS+=("STALE: $display_path")
			else
				echo "${indent}STALE: $display_path → fixing: removing stale entry"
				remove_submodule_entry "$dir" "$gitmodules" "$sm_section" "$sm_path"
				echo "${indent}  FIXED"
				FIXED+=("STALE: $display_path")
			fi
			continue
		fi

		# ---------------------------------------------------------
		# Check 2: Is it initialized (has .git)?
		# Only auto-fix with -i flag (clones from remote, can be slow/large).
		# ---------------------------------------------------------
		if [[ ! -e "$full_path/.git" ]]; then
			if ! $INIT_EMPTY_FLAG; then
				echo "${indent}EMPTY: $display_path (not initialized — pass -i to clone)"
				PROBLEMS+=("EMPTY: $display_path")
			elif $DRY_RUN_FLAG; then
				echo "${indent}EMPTY: $display_path (would run: git submodule update --init -- $sm_path)"
				PROBLEMS+=("EMPTY: $display_path")
			else
				echo "${indent}EMPTY: $display_path → fixing: git submodule update --init -- $sm_path"
				if (cd "$dir" && git submodule update --init -- "$sm_path" 2>&1); then
					echo "${indent}  FIXED"
					FIXED+=("EMPTY: $display_path")
				else
					echo "${indent}  FAILED (remote may not exist)"
					PROBLEMS+=("EMPTY: $display_path")
				fi
			fi
			# If still not initialized after fix attempt, skip recursion
			if [[ ! -e "$full_path/.git" ]]; then
				continue
			fi
		fi

		# ---------------------------------------------------------
		# Check 3: Does the submodule have a remote configured?
		# ---------------------------------------------------------
		if ! (cd "$full_path" && git remote 2>/dev/null | grep -q .); then
			echo "${indent}NOREMOTE: $display_path (no remotes configured)"
			PROBLEMS+=("NOREMOTE: $display_path")
			continue
		fi

		# ---------------------------------------------------------
		# Check 3b: Is the remote repo archived on GitHub?
		# Auto-fix: if it's a fork and the parent is alive, unarchive it.
		# Otherwise report for manual removal.
		# ---------------------------------------------------------
		if $HAS_GH; then
			local remote_url
			remote_url=$(cd "$full_path" && git remote get-url "$ORIGIN_REMOTE" 2>/dev/null || true)
			if [[ "$remote_url" =~ github\.com[:/]([^/]+/[^/.]+) ]]; then
				local gh_repo="${BASH_REMATCH[1]}"
				gh_repo="${gh_repo%.git}"
				# Single API call, tab-separated: archived\tfork\tparent_name\tparent_archived
				local gh_info
				gh_info=$(gh api "repos/$gh_repo" --jq '[
					.archived,
					.fork,
					(.parent.full_name // ""),
					(.parent.archived // false)
				] | @tsv' 2>/dev/null || echo "unknown	false		false")
				local is_archived is_fork parent_name parent_archived
				IFS=$'\t' read -r is_archived is_fork parent_name parent_archived <<< "$gh_info"
				if [[ "$is_archived" == "true" ]]; then
					# Auto-fix: fork with a live parent → unarchive
					if [[ "$is_fork" == "true" && -n "$parent_name" && "$parent_archived" != "true" ]]; then
						if $DRY_RUN_FLAG; then
							echo "${indent}ARCHIVED: $display_path ($gh_repo is archived fork of $parent_name, would unarchive)"
							PROBLEMS+=("ARCHIVED: $display_path")
						else
							echo "${indent}ARCHIVED: $display_path ($gh_repo is archived fork of $parent_name) → fixing: unarchiving"
							if gh api "repos/$gh_repo" -X PATCH -f archived=false --silent 2>/dev/null; then
								echo "${indent}  FIXED"
								FIXED+=("ARCHIVED: $display_path")
							else
								echo "${indent}  FAILED (may lack admin permissions)"
								PROBLEMS+=("ARCHIVED: $display_path")
							fi
						fi
					else
						# Not a fork or parent is also dead → report only
						local extra=""
						if [[ "$is_fork" == "true" && "$parent_archived" == "true" ]]; then
							extra=" (fork of $parent_name, also archived)"
						elif [[ "$is_fork" == "true" && -z "$parent_name" ]]; then
							extra=" (fork, parent deleted)"
						fi
						echo "${indent}ARCHIVED: $display_path ($gh_repo is archived${extra})"
						PROBLEMS+=("ARCHIVED: $display_path")
					fi
				fi
			fi
		fi

		# ---------------------------------------------------------
		# Check 4: Is it in detached HEAD?
		# Auto-fix: git switch <default branch>
		# ---------------------------------------------------------
		local branch
		branch=$(cd "$full_path" && git branch --show-current 2>/dev/null)
		if [[ -z "$branch" ]]; then
			local head_sha def_branch
			head_sha=$(cd "$full_path" && git rev-parse --short HEAD 2>/dev/null || echo "???")
			def_branch=$(cd "$full_path" && git_default_branch "$ORIGIN_REMOTE")
			if $DRY_RUN_FLAG; then
				echo "${indent}DETACHED: $display_path (at $head_sha, would run: git switch $def_branch)"
				PROBLEMS+=("DETACHED: $display_path")
			else
				echo "${indent}DETACHED: $display_path (at $head_sha) → fixing: git switch $def_branch"
				if (cd "$full_path" && git switch "$def_branch" 2>&1); then
					echo "${indent}  FIXED"
					FIXED+=("DETACHED: $display_path")
				else
					echo "${indent}  FAILED (branch $def_branch may not exist locally)"
					PROBLEMS+=("DETACHED: $display_path")
				fi
			fi
		else
			log_verbose "${indent}  ok: $display_path ($branch)"
		fi

		# ---------------------------------------------------------
		# Check 5: Merge conflicts?
		# ---------------------------------------------------------
		local conflicts
		conflicts=$(cd "$full_path" && git diff --name-only --diff-filter=U 2>/dev/null || true)
		if [[ -n "$conflicts" ]]; then
			echo "${indent}CONFLICT: $display_path (unmerged files)"
			PROBLEMS+=("CONFLICT: $display_path")
		fi

		# Recurse into this submodule's children
		scan_repo "$full_path" $((depth + 1))

	done < <(git config -f "$gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null)
}

echo "=== Scanning submodules for problems ==="
echo "Repo: $DEST_REPO_PATH"
if $DRY_RUN_FLAG; then
	echo "Mode: DRY RUN (no changes will be made)"
fi
echo ""

scan_repo "$DEST_REPO_PATH" 0

echo ""
echo "==========================================="

# Summarize fixed
fixed_total=${#FIXED[@]}
if ((fixed_total > 0)); then
	echo "Auto-fixed: $fixed_total"
	for f in "${FIXED[@]}"; do
		echo "  $f"
	done
	echo ""
fi

# Summarize remaining problems by category
nomapping=0 nourl=0 stale=0 empty=0 noremote=0 archived=0 detached=0 conflict=0
for p in "${PROBLEMS[@]+"${PROBLEMS[@]}"}"; do
	case "$p" in
	NOMAPPING:*) ((nomapping++)) || true ;;
	NOURL:*) ((nourl++)) || true ;;
	STALE:*) ((stale++)) || true ;;
	EMPTY:*) ((empty++)) || true ;;
	NOREMOTE:*) ((noremote++)) || true ;;
	ARCHIVED:*) ((archived++)) || true ;;
	DETACHED:*) ((detached++)) || true ;;
	CONFLICT:*) ((conflict++)) || true ;;
	esac
done

total=${#PROBLEMS[@]}
# =========================================================
# If any fixes were applied, commit and push via commit-push
# =========================================================
if ((fixed_total > 0)) && ! $DRY_RUN_FLAG; then
	echo ""
	echo "=== Committing and pushing fixes via git-submodule-commit-push.sh ==="
	local_dry_run=""
	commit_push_script="$SCRIPT_DIR/git-submodule-commit-push.sh"
	if [[ -x "$commit_push_script" ]]; then
		"$commit_push_script" -a -M "fix: auto-fix submodule problems (stale, detached)" -p "$DEST_REPO_PATH"
	else
		echo "warning: $commit_push_script not found, skipping commit-push"
		echo "  Run manually: git-submodule-commit-push.sh -a -p $DEST_REPO_PATH"
	fi
fi

if [[ "$total" -eq 0 ]]; then
	if ((fixed_total > 0)); then
		echo "All problems were auto-fixed and committed."
	else
		echo "No problems found. All submodules are healthy."
	fi
	popd >/dev/null || true
	exit 0
fi

echo "Remaining problems: $total"
if ((nomapping > 0)); then echo "  NOMAPPING (orphan gitlink):  $nomapping"; fi
if ((nourl > 0)); then echo "  NOURL (no url in section):   $nourl"; fi
if ((stale > 0)); then echo "  STALE (missing path):        $stale"; fi
if ((empty > 0)); then echo "  EMPTY (not initialized):     $empty"; fi
if ((noremote > 0)); then echo "  NOREMOTE (no remotes):       $noremote"; fi
if ((archived > 0)); then echo "  ARCHIVED (read-only repo):   $archived"; fi
if ((detached > 0)); then echo "  DETACHED (detached HEAD):    $detached"; fi
if ((conflict > 0)); then echo "  CONFLICT (merge conflict):   $conflict"; fi
echo ""
echo "Manual fixes needed:"
if ((nomapping > 0)); then
	echo "  NOMAPPING: git rm --cached failed; manually remove the gitlink"
fi
if ((nourl > 0)); then
	echo "  NOURL: Auto-fix failed; manually edit .gitmodules to remove the section"
fi
if ((stale > 0)); then
	echo "  STALE: Auto-fix failed for $stale entries (section not found in .gitmodules)"
	echo "    Manually remove: git rm --cached <path> && edit .gitmodules"
fi
if ((empty > 0)); then
	echo "  EMPTY: Initialize with -i flag, or manually:"
	echo "    $SCRIPTNAME -i -p $DEST_REPO_PATH  # auto-init all empty submodules"
	echo "    git submodule update --init <path>  # init one at a time"
	echo "    # or remove: git rm <path> && edit .gitmodules"
fi
if ((noremote > 0)); then
	echo "  NOREMOTE: Add a remote to the submodule:"
	echo "    cd <path> && git remote add origin <url>"
fi
if ((archived > 0)); then
	echo "  ARCHIVED: These repos are archived on GitHub (not forks, or parent also dead)."
	echo "    Consider removing: git rm <path> && edit .gitmodules"
	echo "    Or unarchive manually: gh api repos/<owner>/<repo> -X PATCH -f archived=false"
fi
if ((detached > 0)); then
	echo "  DETACHED: Switch failed. Create the branch or fetch first:"
	echo "    cd <path> && git fetch origin && git switch main"
fi
if ((conflict > 0)); then
	echo "  CONFLICT: Resolve merge conflicts in the submodule:"
	echo "    cd <path> && git mergetool  # or manually resolve and git add"
fi
echo ""
echo "Fix these issues, then re-run: $SCRIPTNAME -p $DEST_REPO_PATH"
popd >/dev/null || true
exit 1
