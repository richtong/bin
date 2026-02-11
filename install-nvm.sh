#!/usr/bin/env bash
##
## Installs Node Version Manager
## DEPRECATED: prefer install-mise.sh for node version management
#
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}"
OPTIND=1
while getopts "hdv" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs node version manager (nvm)
			DEPRECATED: use install-mise.sh instead for node version management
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
source_lib lib-install.sh lib-config.sh lib-util.sh

log_warning "nvm is deprecated, prefer install-mise.sh for node version management"

brew_install nvm
mkdir -p "$HOME/.nvm"

# http://dev.topheman.com/install-nvm-with-homebrew-to-use-multiple-versions-of-node-and-iojs-easily/
log_verbose "installing nvm"
if ! config_mark; then
	config_add <<-'EOF'
		export NVM_DIR="$HOME/.nvm"
		if command -v brew >/dev/null; then source "$(brew --prefix nvm)/nvm.sh"; fi
	EOF
fi
