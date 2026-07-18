#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Standardize pre-commit hooks across all tne-ai owned submodules.
##
## Discovers submodules from .gitmodules (never a hardcoded list — see
## r-cto-dev98-makefile Law XIV) and, for each one whose remote is under
## the tne-ai GitHub org (extern/* third-party submodules are skipped),
## installs the pre-commit git hook if the submodule has its own
## .pre-commit-config.yaml.
##
##@author Rich Tong
##@returns 0 on success, 1 if any submodule failed
#
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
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
