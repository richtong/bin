#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Scan a repo's submodules (recursively) for problems that would break
## other git-submodule-* scripts. Reports all issues and exits non-zero
## if any are found, so the user can fix them before running commit-push.
##
##@author Rich Tong
##@returns 0 if no problems found, 1 if problems detected
#
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
OPTIND=1
ORIGIN_REMOTE="${ORIGIN_REMOTE:-origin}"
DEST_REPO_PATH="${DEST_REPO_PATH:-"$PWD"}"
export FLAGS="${FLAGS:-""}"
while getopts "hdvl:p:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Scan submodules for broken .gitmodules entries, missing paths,
			uninitialized repos, and other problems that break recursive
			git operations.

			    usage: $SCRIPTNAME [ flags ]
			    flags: -h help
			           -d debug $($DEBUGGING && echo "off" || echo "on")
			           -v verbose $($VERBOSE && echo "off" || echo "on")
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

if ! pushd "$DEST_REPO_PATH" >/dev/null; then
	log_error 1 "no $DEST_REPO_PATH"
fi

if ! git_repo; then
	log_error 2 "$DEST_REPO_PATH is not a git repo"
fi

# =========================================================
# Problem categories tracked:
#   STALE    - .gitmodules declares a path that doesn't exist on disk
#   EMPTY    - path exists but has no .git (not initialized / clone failed)
#   NOREMOTE - submodule has no configured remote
#   DETACHED - submodule is in detached HEAD
#   CONFLICT - submodule has merge conflicts
# =========================================================
declare -a PROBLEMS=()

# =========================================================
# scan_repo: check .gitmodules in a given directory for problems,
# then recurse into each healthy child.
#
# usage: scan_repo <dir> [depth]
# =========================================================
scan_repo() {
	local dir="$1"
	local depth="${2:-0}"
	local indent=""
	for ((i = 0; i < depth; i++)); do indent+="  "; done

	local gitmodules="$dir/.gitmodules"
	if [[ ! -f "$gitmodules" ]]; then
		log_verbose "${indent}$(basename "$dir"): no .gitmodules, skipping"
		return
	fi

	log_verbose "${indent}scanning $(basename "$dir") ..."

	# Parse .gitmodules for declared submodule paths
	local sm_path
	while IFS= read -r sm_path; do
		[[ -z "$sm_path" ]] && continue
		# Strip leading/trailing whitespace
		sm_path="$(echo "$sm_path" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"

		local full_path="$dir/$sm_path"
		local display_path="${full_path#"$DEST_REPO_PATH"/}"
		local name
		name="$(basename "$sm_path")"

		# Check 1: Does the path exist on disk?
		if [[ ! -d "$full_path" ]]; then
			echo "${indent}STALE: $display_path (declared in .gitmodules but missing on disk)"
			PROBLEMS+=("STALE: $display_path")
			continue
		fi

		# Check 2: Is it a valid git repo (has .git file or directory)?
		if [[ ! -e "$full_path/.git" ]]; then
			echo "${indent}EMPTY: $display_path (directory exists but not initialized)"
			PROBLEMS+=("EMPTY: $display_path")
			continue
		fi

		# Check 3: Does the submodule have a remote configured?
		if ! (cd "$full_path" && git remote 2>/dev/null | grep -q .); then
			echo "${indent}NOREMOTE: $display_path (no remotes configured)"
			PROBLEMS+=("NOREMOTE: $display_path")
			continue
		fi

		# Check 4: Is it in detached HEAD?
		local branch
		branch=$(cd "$full_path" && git branch --show-current 2>/dev/null)
		if [[ -z "$branch" ]]; then
			local head_sha
			head_sha=$(cd "$full_path" && git rev-parse --short HEAD 2>/dev/null || echo "???")
			echo "${indent}DETACHED: $display_path (at $head_sha, not on a branch)"
			PROBLEMS+=("DETACHED: $display_path")
		else
			log_verbose "${indent}  ok: $display_path ($branch)"
		fi

		# Check 5: Merge conflicts?
		local conflicts
		conflicts=$(cd "$full_path" && git diff --name-only --diff-filter=U 2>/dev/null || true)
		if [[ -n "$conflicts" ]]; then
			echo "${indent}CONFLICT: $display_path (unmerged files)"
			PROBLEMS+=("CONFLICT: $display_path")
		fi

		# Recurse into this submodule's children
		scan_repo "$full_path" $((depth + 1))

	done < <(git config -f "$gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}')
}

echo "=== Scanning submodules for problems ==="
echo "Repo: $DEST_REPO_PATH"
echo ""

scan_repo "$DEST_REPO_PATH" 0

echo ""
echo "==========================================="

# Summarize by category
stale=0 empty=0 noremote=0 detached=0 conflict=0
for p in "${PROBLEMS[@]+"${PROBLEMS[@]}"}"; do
	case "$p" in
	STALE:*) ((stale++)) || true ;;
	EMPTY:*) ((empty++)) || true ;;
	NOREMOTE:*) ((noremote++)) || true ;;
	DETACHED:*) ((detached++)) || true ;;
	CONFLICT:*) ((conflict++)) || true ;;
	esac
done

total=${#PROBLEMS[@]}
if [[ "$total" -eq 0 ]]; then
	echo "No problems found. All submodules are healthy."
	popd >/dev/null || true
	exit 0
fi

echo "Problems found: $total"
echo "  STALE (missing path):     $stale"
echo "  EMPTY (not initialized):  $empty"
echo "  NOREMOTE (no remotes):    $noremote"
echo "  DETACHED (detached HEAD): $detached"
echo "  CONFLICT (merge conflict):$conflict"
echo ""
echo "How to fix:"
if ((stale > 0)); then
	echo "  STALE: Remove the stale entry from .gitmodules and .git/modules/:"
	echo "    git rm --cached <path>  # then edit .gitmodules to remove the section"
fi
if ((empty > 0)); then
	echo "  EMPTY: Initialize the submodule:"
	echo "    git submodule update --init <path>"
fi
if ((noremote > 0)); then
	echo "  NOREMOTE: Add a remote to the submodule:"
	echo "    cd <path> && git remote add origin <url>"
fi
if ((detached > 0)); then
	echo "  DETACHED: Switch to a branch (commit-push -a handles this automatically):"
	echo "    cd <path> && git switch main"
fi
if ((conflict > 0)); then
	echo "  CONFLICT: Resolve merge conflicts in the submodule:"
	echo "    cd <path> && git mergetool"
fi
echo ""
echo "Fix these issues, then re-run your git-submodule-* scripts."
popd >/dev/null || true
exit 1
