#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
# the check we need to do this for DRY_RUN since we don't want to glob
##
##
## For git submodule which do not have a default branch set
##
##@author Rich Tong
##@returns 0 on success
#
# To enable compatibility with bashdb instead of set -e
# https://marketplace.visualstudio.com/items?itemName=rogalmic.bash-debug
# use the trap on ERR
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}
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

if ! pushd "$DEST_REPO_PATH" >/dev/null; then
	log_error 1 "no $DEST_REPO_PATH"
fi
log_verbose "in $PWD"

if ! git_repo; then
	log_error 2 "$DEST_REPO_PATH is not a git repo"
fi

# Set default branch tracking for each submodule using git_default_branch.
# foreach gives us three values per submodule (tab-separated):
#   pwd       = absolute path to the submodule (for entering it)
#   $toplevel = absolute path to the immediate parent superproject
#   $sm_path  = path relative to $toplevel (needed for set-branch)
# For nested submodules, $toplevel is the parent submodule, NOT the top-level
# repo, so set-branch must run from $toplevel with $sm_path as the argument.
log_verbose "setting default branch tracking for submodules"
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

# Update submodules to track the branches we just set.
# Allow partial failure (broken nested submodules should not block).
log_verbose "updating submodules to track set branches"
# shellcheck disable=SC2086
$DRY_RUN git submodule update --init --recursive --remote ||
	log_warning "some submodules failed to update"

log_verbose "done — review .gitmodules and commit the changes"
