#!/usr/bin/env bash
##
## Install jenv for Java version management
## DEPRECATED: prefer install-mise.sh for java version management
## http://www.jenv.be
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdv" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs jenv for Java version management
			DEPRECATED: use install-mise.sh instead for java version management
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

log_warning "jenv is deprecated, prefer install-mise.sh for java version management"

if ! in_os mac; then
	log_exit "Mac only"
fi

brew_install jenv
if ! config_mark; then
	config_add <<-'EOF'
		if ! echo "$PATH" | grep -q ".jenv/bin"; then PATH="$HOME/.jenv/bin:$PATH"; fi
		eval "$(jenv init -)"
	EOF
fi
source_profile
