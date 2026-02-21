#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Install lib templates into submodule repos
## Uses git submodule foreach to run make install-repo in each submodule
## If no Makefile exists, copies Makefile.base from lib first
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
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
			               (default: \$SOURCE_DIR/app)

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
	DEST_REPO=("$SOURCE_DIR/app")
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

	log_message "processing submodules in $repo_dir"

	# export so the subshell in git submodule foreach can see them
	export FORCE DRY_RUN MAKEFILE_BASE WS_DIR
	git -C "$repo_dir" submodule foreach \
		'if [ ! -e Makefile ]; then
			if $DRY_RUN; then
				echo "DRY RUN would copy $MAKEFILE_BASE -> Makefile in $name"
			else
				echo "copying Makefile.base -> Makefile in $name"
				cp "$MAKEFILE_BASE" Makefile
			fi
		fi
		if $DRY_RUN; then
			echo "DRY RUN would run: make install-repo install-pre-commit FORCE=$FORCE in $name"
		else
			make install-repo FORCE="$FORCE" || echo "WARNING: make install-repo failed in $name"
			make install-pre-commit FORCE="$FORCE" || echo "WARNING: make install-pre-commit failed in $name"
		fi'
done

log_message "done"
