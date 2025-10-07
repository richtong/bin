#!/usr/bin/env bash
##
## install node and npm on Debian/Ubuntu or Mac OS X
##
##@author Rich Tong
##@returns 0 on success
#
set -u && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
# for bashdb
trap 'exit $?' ERR
SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}

DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

VERSION="${VERSION:-22}"

OPTIND=1
while getopts "hdvfr:x" opt; do
	case "$opt" in
	h)
		cat <<EOF
    $SCRIPTNAME: Install Node and NPM
    flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -f $($FORCE && echo "do not ")force install
           -r release of node [default: $VERSION]
           -x $($BREW && echo "no ")installation with homebrew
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
		VERSION="$OPTARG"
		;;
	*)
		log_warning "invalid flag $opt"
		;;
	esac
done

# shellcheck disable=SC1090
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-version-compare.sh lib-util.sh lib-config.sh
shift $((OPTIND - 1))

# Now assumes brew is in linux
# the old way was node 4.0, now using node 6
# package_install nodejs4 npm 2
# change from package to brew
# package_install nodejs6 npm2
log_verbose install brew
PACKAGES+=(
	"node@$VERSION"
	nvm
	pnpm # much faster npm
	vite # the laltest in build tools long live webpack
	yarn # an alternative npm from Facebook
	yarn-completion
)
package_install "${PACKAGES[@]}"

# if command -v node >/dev/null && vergte "$(node --version)" "v$VERSION"; then
# 	log_verbose "have node $VERSION or higher no need to install over it"
# 	exit
# fi
# make sure to purge the old installation
# package_uninstall node
# regular node install works
# This install node 0.1 and npm 1.1 on ubuntu 14.04 from standard repo
#package_install nodejs nodejs-legacy npm

# To get node 4.x, npm 2.x and node to point to nodejs
# https://github.com/nodesource/distributions#debinstall
# curl -sL https://deb.nodesource.com/setup_4.x | sudo -E bash -
# To get node 6.x with ES6 support and includes node-legacy now
# curl -sL "https://deb.nodesource.com/setup_${VERSION}.x" | sudo -E bash -
# package_install "node@$NODE_VERSION"

# https://stackoverflow.com/questions/15054388/global-node-modules-not-installing-correctly-command-not-found
log_verbose "checking for profile path"
if ! config_mark; then
	log_verbose "adding profile"
	config_add <<-EOF
		if command -v brew >/dev/null && ! echo "\$PATH" | grep -q  "opt/node"; then \
		        PATH="\$(brew --prefix)/opt/node@$VERSION/bin:\$PATH"; fi
	EOF
fi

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
