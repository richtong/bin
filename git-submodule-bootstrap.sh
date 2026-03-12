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
