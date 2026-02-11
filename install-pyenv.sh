#!/usr/bin/env bash
##
## Install Pyenv to manage multiple python versions
## DEPRECATED: prefer install-mise.sh for python version management
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
OPTIND=1
while getopts "hdv" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Pyenv to manage multiple python versions
			DEPRECATED: use install-mise.sh instead for python version management
			    usage: $SCRIPTNAME [ flags ]
			    flags: -d debug, -v verbose, -h help
		EOF
		exit 0
		;;
	d)
		export DEBUGGING=true
		;;
	v)
		export VERBOSE=true
		;;
	*)
		echo "no -$opt" >&2
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-config.sh lib-install.sh lib-util.sh

log_warning "pyenv is deprecated, prefer install-mise.sh for python version management"

if ! in_os mac; then
	log_exit "Mac only"
fi

log_verbose "installing pyenv"
package_install pyenv

# https://opensource.com/article/19/5/python-3-default-mac
if ! config_mark; then
	log_verbose "adding to profile"
	config_add <<-"EOF"
		command -v pyenv >/dev/null && eval "$(pyenv init -)" || true
	EOF
fi

log_warning "updated profile, source it to activate"
