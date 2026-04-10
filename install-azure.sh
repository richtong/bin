#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Install Microsoft Azure CLI (az)
## https://docs.microsoft.com/en-us/cli/azure/install-azure-cli
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdv" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install Microsoft Azure CLI
			    usage: $SCRIPTNAME [ flags ]
			    flags: -h help
			           -d debug $($DEBUGGING && echo "off" || echo "on")
			           -v verbose $($VERBOSE && echo "off" || echo "on")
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
	*)
		echo "no -$opt" >&2
		;;
	esac
done
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
shift $((OPTIND - 1))
source_lib lib-install.sh lib-util.sh

if command -v az >/dev/null 2>&1; then
	log_exit "az already installed: $(az --version 2>/dev/null | head -1)"
fi

if in_os mac; then
	log_verbose "Installing azure-cli via brew"
	package_install azure-cli
	log_exit "Mac: azure-cli installed"
fi

# Linux: use Microsoft's official install script
# https://docs.microsoft.com/en-us/cli/azure/install-azure-cli-linux
log_verbose "Linux: installing azure-cli via Microsoft script"
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
log_exit "Linux: azure-cli installed"
