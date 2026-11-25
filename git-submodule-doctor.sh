#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Scan a repo's submodules (recursively) for problems that would break
## other git-submodule-* scripts. Auto-fixes easy problems (stale entries,
## detached HEAD, uninitialized submodules). Reports unfixable issues with
## instructions and exits non-zero if any remain.
##
## HOW GIT SUBMODULES WORK (the short version)
## --------------------------------------------
## A submodule is a full git repo nested inside another repo. Three things
## must stay in sync for everything to work:
##
##   1. .gitmodules (the manifest)
##      A text file listing every submodule: its nickname, path on disk,
##      and the URL to clone it from.  Think of it as a shopping list.
##
##   2. The git index (gitlinks)
##      Inside .git/index git stores a special "gitlink" (mode 160000) for
##      each submodule. A gitlink is just a pointer — it records *which
##      commit* of the submodule the parent repo is currently pinned to.
##      No file content lives here, just a SHA.
##
##   3. The filesystem
##      The actual cloned directory on disk where the submodule lives.
##      After `git submodule update --init` this is a real git repo.
##
## When those three fall out of sync you get the eight problem categories
## this script detects and fixes (see below).
##
## WHAT THIS SCRIPT DOES
## ---------------------
## 1. Walk up from the current directory to find the root .gitmodules.
## 2. Recursively scan every declared submodule (depth-first).
## 3. For each submodule run eight health checks in order.
## 4. Auto-fix what can be fixed safely (no commit or push here —
##    that is left to git-submodule-sync.sh which calls us as Step 0).
## 5. Report anything that needs a human and exit 1 if problems remain.
##
##@author Rich Tong
##@returns 0 if all clean (or all fixed), 1 if unfixed problems remain
#
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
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
			sync the fixes via git-submodule-sync.sh.

			Auto-fixes (applied immediately unless -n):
			  NOMAPPING → gitlink in index with no .gitmodules entry
			  NOURL     → .gitmodules section with no url
			  STALE     → .gitmodules entry with no directory on disk
			  DETACHED  → git switch <default branch>

			Opt-in fixes (require -i flag):
			  EMPTY     → git submodule update --init <path>

			After fixes, the caller is responsible for committing and pushing.
			(git-submodule-sync.sh calls this as Step 0.)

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
# git-submodule-sync.sh calls this as Step 0 and handles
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
