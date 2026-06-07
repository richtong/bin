#!/usr/bin/env bash
##
## install node and npm using mise for version management
## Replaces brew node and nvm with mise
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
# NVM (Node Version Manager) is DEPRECATED — use mise instead.
# install-nvm.sh has been merged here as a stub.
# To install a specific node version: mise use node@20
install_deprecated_nvm() {
	log_warning "nvm is deprecated; use: mise use node@VERSION"
	brew_install nvm
}

SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}

DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

NODE_VERSION="${NODE_VERSION:-24}"
export FLAGS="${FLAGS:-""}"

OPTIND=1
while getopts "hdvfr:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Node and NPM using mise for version management
			    usage: $SCRIPTNAME [ flags ]
			    flags:
			           -h help
			           -d $($DEBUGGING && echo "no ")debugging
			           -v $($VERBOSE && echo "not ")verbose
			           -f $($FORCE && echo "do not ")force install
			           -r Node version for mise (default: $NODE_VERSION)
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
		NODE_VERSION="$OPTARG"
		;;
	*)
		echo "no -$opt" >&2
		;;
	esac
done
shift $((OPTIND - 1))

# shellcheck disable=SC1090
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-util.sh lib-config.sh

log_verbose "Ensure mise is installed"
"$SCRIPT_DIR/install-mise.sh"

log_verbose "Install Node $NODE_VERSION via mise"
mise use -g node@"$NODE_VERSION"

log_verbose "Install node@$NODE_VERSION via Homebrew so node-gyp and system tools use it"
package_install "node@$NODE_VERSION"
log_verbose "Make node@$NODE_VERSION the default Homebrew node (fixes node-gyp using wrong version)"
brew unlink node 2>/dev/null || true
brew link --overwrite "node@$NODE_VERSION"

PACKAGES+=(
	pnpm # much faster npm
	vite # the latest in build tools long live webpack
	yarn # an alternative npm from Facebook
	yarn-completion
)
log_verbose "Install ${PACKAGES[*]}"
package_install "${PACKAGES[@]}"

log_warning "npm install -g is not well defined depends on the node version running"
for shell_type in bash zsh; do
	if ! config_mark "$(config_profile_nonexportable_$shell_type)"; then
		config_add "$(config_profile_nonexportable_$shell_type)" <<-'EOF'
			if command -v npm >/dev/null && ! echo "$PATH" | grep -q "$(npm get prefix)/bin"; then
			  PATH="$PATH:$(npm get prefix)/bin"
			fi
		EOF
	fi
done
