#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Find all directories with .pre-commit-config.yaml and run pre-commit install
## Walks directory trees to find repos with pre-commit configs
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
DRY_RUN="${DRY_RUN:-false}"

OPTIND=1
export FLAGS="${FLAGS:-""}"

while getopts "hdvn" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Find all .pre-commit-config.yaml files and run pre-commit install
			    usage: $SCRIPTNAME [ flags ] [ search_dirs... ]
			    flags: -h help
			           -d $($DEBUGGING && echo "no ")debugging
			           -v $($VERBOSE && echo "not ")verbose
			           -n $($DRY_RUN && echo "no ")dry run
			    positional: directories to search
			               (default: \$SOURCE_DIR)

			Recursively finds all .pre-commit-config.yaml files, skipping
			node_modules, .git, and virtual environment directories.
			Installs the pre-commit, commit-msg, pre-push and pre-rebase hook types in each
			directory that is also a git repo. Repos that set core.hooksPath are
			skipped with a warning: pre-commit refuses to install into them, so
			unset it (git config --unset-all core.hooksPath) or manage hooks there.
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
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

source_lib lib-debug.sh

# positional args override default
if (($# > 0)); then
	SEARCH_DIRS=("$@")
else
	SEARCH_DIRS=("$SOURCE_DIR")
fi

log_verbose "SEARCH_DIRS=${SEARCH_DIRS[*]}"

declare -i success=0
declare -i failed=0
declare -i skipped=0

for search_dir in "${SEARCH_DIRS[@]}"; do
	if [[ ! -d $search_dir ]]; then
		log_warning "directory not found: $search_dir"
		continue
	fi

	log_verbose "searching $search_dir for .pre-commit-config.yaml"

	while IFS= read -r config_file; do
		dir="$(dirname "$config_file")"

		# skip if not a git repo
		if [[ ! -d "$dir/.git" && ! -f "$dir/.git" ]]; then
			log_verbose "skipping $dir (not a git repo)"
			((++skipped))
			continue
		fi

		if $DRY_RUN; then
			log_message "DRY RUN would run: pre-commit install in $dir"
			continue
		fi

		# pre-commit refuses ("Cowardly refusing...") when core.hooksPath is set, and
		# git ignores .git/hooks in that case, so there is nothing we can install.
		if git -C "$dir" config --get core.hooksPath >/dev/null 2>&1; then
			log_warning "skipping $dir: core.hooksPath is set (pre-commit cannot install hooks there)"
			((++skipped))
			continue
		fi

		log_message "installing pre-commit hooks in $dir"
		if (cd "$dir" && pre-commit install --hook-type pre-commit --hook-type commit-msg --hook-type pre-push --hook-type pre-rebase); then
			((++success))
		else
			log_warning "pre-commit install failed in $dir"
			((++failed))
		fi

	done < <(find "${search_dir}" \
		-name node_modules -prune -o \
		-name .git -prune -o \
		-name '*-env' -prune -o \
		-name venv -prune -o \
		-name .venv -prune -o \
		-name .pre-commit-config.yaml -print)
done

log_message "done: $success succeeded, $failed failed, $skipped skipped (not git repos or core.hooksPath set)"
