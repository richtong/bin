#!/usr/bin/env bash
##
## install Java using mise for version management
## Replaces jenv and asdf with mise
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

JAVA_VERSION="${JAVA_VERSION:-openjdk-21}"
export FLAGS="${FLAGS:-""}"
OPTIND=1
while getopts "hdvfr:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Java SDK using mise for version management
			    usage: $SCRIPTNAME [ flags ]
			    flags:
			           -h help
			           -d $($DEBUGGING && echo "no ")debugging
			           -v $($VERBOSE && echo "not ")verbose
			           -f $($FORCE && echo "do not ")force install
			           -r Java version for mise (default: $JAVA_VERSION)
			              examples: openjdk-21, openjdk-17, corretto-21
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
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	r)
		JAVA_VERSION="$OPTARG"
		;;
	*)
		echo "no -$opt" >&2
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-util.sh lib-config.sh

log_verbose "Ensure mise is installed"
"$SCRIPT_DIR/install-mise.sh"

log_verbose "Install Java $JAVA_VERSION via mise"
mise use -g java@"$JAVA_VERSION"

# jbang is like npx installs non permanently and caches
PACKAGE+=(
	jbang
)

log_verbose "Install ${PACKAGE[*]}"
package_install "${PACKAGE[@]}"
