#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## install Go using mise for version management
## Replaces brew go and snap/apt with mise
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
GOPATH="${GOPATH:-"$HOME/go"}"
GO_VERSION="${GO_VERSION:-latest}"
OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvg:r:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Go using mise for version management
			    usage: $SCRIPTNAME [ flags ]
			    flags:
			           -h help
			           -d $(! $DEBUGGING || echo "no ")debugging
			           -v $(! $VERBOSE || echo "not ")verbose
			           -g path for go (default: $GOPATH)
			           -r Go version for mise (default: $GO_VERSION)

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
	g)
		GOPATH="$OPTARG"
		;;
	r)
		GO_VERSION="$OPTARG"
		;;
	*)
		echo "no -$opt" >&2
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091,SC1090
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-config.sh lib-util.sh

log_verbose "Ensure mise is installed"
"$SCRIPT_DIR/install-mise.sh"

log_verbose "Install Go $GO_VERSION via mise"
mise use -g go@"$GO_VERSION"

mkdir -p "$GOPATH"
# Pure env exports: GOPATH + PATH. Migrated to config_profile_no_script
# per r-cto-dev145-shell-config-no-script-profile.
if ! config_mark "$(config_profile_no_script)"; then
	log_verbose "adding GOPATH config to ~/.profile"
	# https://golang.org/doc/code.html#GOPATH
	config_add "$(config_profile_no_script)" <<-EOF
		export GOPATH="$GOPATH"
		export PATH="\$PATH:\$(go env GOPATH)/bin"
	EOF
	config_profile_no_script_wire_login
fi
