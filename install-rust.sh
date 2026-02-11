#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Installs Rust using mise for version management
## Replaces rustup with mise
#
## @author Rich Tong
## @returns 0 on success
#
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

RUST_VERSION="${RUST_VERSION:-latest}"
OPTIND=1
while getopts "hdvfr:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Rust using mise for version management
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -f $($FORCE && echo "do not ")force install even $SCRIPTNAME exists
				   -r Rust version for mise (default: $RUST_VERSION)

		EOF
		exit 0
		;;
	d)
		# invert the variable when flag is set
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;&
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
		RUST_VERSION="$OPTARG"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-util.sh lib-config.sh

log_verbose "Ensure mise is installed"
"$SCRIPT_DIR/install-mise.sh"

log_verbose "Install Rust $RUST_VERSION via mise"
mise use -g rust@"$RUST_VERSION"

PACKAGE+=(
	protobuf # needed by qdrant
)

log_verbose "Install ${PACKAGE[*]}"
package_install "${PACKAGE[@]}"

log_verbose "rustfmt is included with mise rust installation"
