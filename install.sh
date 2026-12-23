#!/usr/bin/env bash
## vi: se ai sw=4 ts=4 noet :
## The above gets the latest bash on Mac or Ubuntu
##
## This script is designed to run *before* you have the git/src
##
##
#
# Re-exec under Homebrew bash if we're running on macOS's stock 3.2.
# macOS's `path_helper` builds PATH from /etc/paths first, so /bin/bash
# (3.2) wins over /opt/homebrew/bin/bash (5.x) when invoked via env bash.
# Rather than fight PATH, just point at the real binary if it exists.
if [[ ${BASH_VERSINFO[0]:-0} -lt 4 ]]; then
	for _candidate in /opt/homebrew/bin/bash /usr/local/bin/bash /home/linuxbrew/.linuxbrew/bin/bash; do
		if [[ -x $_candidate ]]; then
			exec "$_candidate" "$0" "$@"
		fi
	done
	echo "WARN: running under bash $BASH_VERSION; no Homebrew bash 4+ found. Run pre-install.sh first." >&2
fi
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
export REPO_USER="${REPO_USER:-richtong}"
export REPO_DOMAIN="${REPO_DOMAIN:-"example.com"}"
export REPO_ORG="${REPO_ORG:-"richtong"}"
REPO_EMAIL="${REPO_EMAIL:-"$REPO_USER@$REPO_DOMAIN"}"

USER_ORG="${USER_ORG:-tongfamily}"

DOCKER_INSTALL="${DOCKER_INSTALL:-none}"
DOCKER_LOGIN="${DOCKER_LOGIN:-true}"
DOCKER_USER="${DOCKER_USER:-richt}"
DOCKER_TOKEN_URI="${DOCKER_TOKEN_URI:-"op://${OP_VAULT_PRIVATE:-Private}/Docker Container Registry - $DOCKER_USER/token"}"
GITHUB_TOKEN_URI="${GITHUB_TOKEN_URI:-"op://${OP_VAULT_PRIVATE:-Private}/Docker Container Registry - $REPO_USER/token"}"
OTHER_DOCKER_REGISTRY="${OTHER_DOCKER_REGISTRY:-}"
OTHER_DOCKER_USER="${OTHER_DOCKER_USER:-}"
OTHER_DOCKER_TOKEN="${OTHER_DOCKER_TOKEN:-}"

# Note do not use GIT_DIR, this is a defined variable for git
NO_SUDO_PASSWORD="${NO_SUDO_PASSWORD:=false}"
NEW_HOSTNAME="${NEW_HOSTNAME:-"$HOSTNAME"}"
FORCE="${FORCE:-false}"
MAC_SYSTEM_UPDATE="${MAC_SYSTEM_UPDATE:-false}"
WS_DIR="${WS_DIR:-$HOME/ws}"
DATA="${DATA:-$WS_DIR/data}"
DATA_REPO_URL="${DATA_REPO_URL:-git@github.com:tne-ai/data}"

SSH_USE_KEYCHAIN="${SSH_USE_KEYCHAIN:-false}"
DOTFILES_STOW="${DOTFILES_STOW:-false}"
INSTALL_SECRETS="${INSTALL_SECRETS:-false}"
SECRETS_DIR_ROOT="${SECRETS_DIR_ROOT:-"$HOME/.secret"}"

# deprecated for building machines remotely
DEPLOY_MACHINE="${DEPLOY_MACHINE:-false}"
TESTING_MACHINE="${TESTING_MACHINE:-false}"
ACCOUNTS="${ACCOUNTS:-false}"
# which user is the source of secrets

OPTIND=1
while getopts "a:b:c:de:f:g:hi:j:k:l:mn:o:p:q:r:s:tu:vw:xy:zD:" opt; do
	case "$opt" in
	h)
		cat <<-EOF

			Bootstrap script

			usage: $SCRIPTNAME [flags...]

			To bootstrap you should install the base operating system either Mac or Linux

			1. Install brew install git
			2. mkdir ~/ws/git && cd ~/ws/git
			3. git clone https://github.com/$REPO_ORG/src && cd ~/ws/git/src/bin
			4. Run $SCRIPTNAME -h to see what you need

			Debugging flags:
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
				   -h you are reading it now

			Make sure these defaults are correct for your organization:
				   -e Email for user (default: $GIT_EMAIL)
				   -g repo name for github (default: $REPO_ORG)
				   -l Set the name for Logins (default: $REPO_USER)
				   -p Organization path for install (default: $REPO_ORG-install.sh)
				   -u User name for github (default: $GIT_USERNAME)

			Check these as well:
				-a $(! $DOTFILES_STOW && echo "Stow" || echo "Chez-moi") the dotfiles
				-y $(! $SSH_USE_KEYCHAIN && echo "Keychain" || echo "1Password") for ssh keys

			Login to a container registries docker.io and another registry
				   -D docker installation [ docker | colima | none ] (default: $DOCKER_INSTALL)
				   -k login to all docker container registries (default: $DOCKER_LOGIN)
				   -r dockeR.io user name (default: $DOCKER_USER)
				   -b other container registry url address (default: $OTHER_DOCKER_REGISTRY)
				   -j other container registry user name (default: $OTHER_DOCKER_USER)
				   -q other container registry token (default: $OTHER_DOCKER_TOKEN)

			You should not normally need these:
				   -f $(! $FORCE || echo "do not ") force a git pull of the origin
				   -m $(! $MAC_SYSTEM_UPDATE || echo "do not ")install the MacOS system updates as well
				   -n set the hostname of the system
				   -w the current workspace (default: $WS_DIR)
				   -x $($NO_SUDO_PASSWORD || echo "do not ")require a password when using sudo

			Experimental. Setup of key storage only use if Dropbox has your keys and
			are in a graphical installation does not work from ssh
			and you do not have SSH key forwarding available (experimental)
				   -i use @richtong opininated Veracrypt key storage (deprecated, use 1Password) (default: $INSTALL_SECRETS)
				   -s directory of private keys (default: $SECRETS_DIR_ROOT/$REPO_USER.vc)

			Setup of automated build machines (deprecated)
				   -c $(! DEPLOY_MACHINE && echo "do not ") create a deployment machine
				   -t $(! $TESTING_MACHINE || echo "do not ")create a test machine with unit test and system test
				   -z $(! $ACCOUNTS || echo "do not ")create all the accounts

		EOF

		exit 0
		;;
	d)
		# -d implies -v. Duplicate the verbose toggle rather than using
		# bash 4+ `;&` fall-through, so this script still parses under
		# macOS's default bash 3.2 (the version env bash resolves to
		# before Homebrew's bin/ takes precedence in PATH).
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		# add the -v which works for many commands
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;

	a)
		DOTFILES_STOW="$($DOTFILES_STOW && echo false || echo true)"
		export DOTFILES_STOW
		;;
	b)
		OTHER_DOCKER_REGISTRY="$OPTARG"
		;;
	c)
		DEPLOY_MACHINE="$($DEPLOY_MACHINE && echo false || echo true)"
		ACCOUNTS="$($ACCOUNTS && echo false || echo true)"
		;;
	e)
		GIT_EMAIL="$OPTARG"
		;;
	g)
		REPO_ORG="$OPTARG"
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		;;
	i)
		INSTALL_SECRETS="$($INSTALL_SECRETS && echo false || echo true)"
		;;
	j)
		OTHER_DOCKER_USER="$OPTARG"
		;;
	l)
		REPO_USER="$OPTARG"
		;;
	k)
		DOCKER_USER="$OPTARG"
		;;
	m)
		MAC_SYSTEM_UPDATE=true
		MAC_FLAGS=" -m "
		;;
	n)
		NEW_HOSTNAME="$OPTARG"
		;;
	o)
		DOCKER_LOGIN="$($DOCKER_LOGIN && echo false || echo true)"
		export DOCKER_LOGIN
		;;
	p)
		USER_ORG="$OPTARG"
		;;
	q)
		OTHER_DOCKER_TOKEN="$OPTARG"
		;;
	r)
		DOCKER_USER="$OPTARG"
		;;
	s)
		SECRETS_DIR_ROOT="$OPTARG"
		;;
	t)
		TESTING_MACHINE="$($TESTING_MACHINE && echo false || echo true)"
		ACCOUNTS="$($ACCOUNTS && echo false || echo true)"
		;;
	u)
		GIT_USERNAME="$OPTARG"
		;;
	w)
		WS_DIR="$OPTARG"
		;;
	y)
		SSH_USE_KEYCHAIN="$($SSH_USE_KEYCHAIN && echo false || echo true)"
		export SSH_USE_KEYCHAIN
		;;
	x)
		NO_SUDO_PASSWORD="$($NO_SUDO_PASSWORD && echo false || echo true)"
		;;
	z)
		ACCOUNTS="$($ACCOUNTS && echo false || echo true)"
		;;
	D)
		DOCKER_INSTALL="$OPTARG"
		;;
	*)
		echo "$opt not valid"
		;;
	esac
done
# https://github.com/koalaman/shellcheck/wiki/SC1090
# does not work in vi
# shellcheck source=include.sh
# disable following source
# shellcheck disable=SC1091
if [[ -e $SCRIPT_DIR/include.sh ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-util.sh lib-version-compare.sh lib-git.sh \
	lib-ssh.sh lib-install.sh lib-docker.sh \
	lib-keychain.sh lib-config.sh
shift $((OPTIND - 1))

log_verbose "Run pre-install.sh to get brew and 1Password installed."
log_verbose "pre-install.sh can be run standalone to bootstrap everything"
# this does the basic scaffolding connection .bashrc -> .profile -> .bash_profile
"$SCRIPT_DIR/pre-install.sh" -g "$REPO_ORG"

log_verbose "add the $WS_DIR paths assumes WS_DIR set by .envrc"
if ! config_mark; then
	config_add <<-'EOF'
		if [ -z "$WS_DIR" ]; then WS_DIR="$HOME/ws"; fi
		if ! echo "$PATH" | grep -q "$WS_DIR/git/src/bin"; then PATH="$PATH:$WS_DIR/src/bin"; fi
		if ! echo "$PATH" | grep -q "$HOME/.local/bin"; then PATH="$PATH:$HOME/.local/bin"; fi
	EOF
fi

log_verbose "install brew for linux and mac as common installer"
"$SCRIPT_DIR/install-brew.sh"

log_verbose "install gnu with BASH=$BASH"
"$SCRIPT_DIR/install-gnu.sh"

# not used anymore
# "$SCRIPT_DIR/install-java.sh"

# deprecating using asdf so now need a Java install
# "$SCRIPT_DIR/install-asdf.sh"

log_verbose "Install git and git tooling"
package_install git
# Install secrets before doing a git

# 1Password must be installed BEFORE mac-install.sh and install-git-tools.sh:
# - The 1Password SSH agent is the credential provider for all SSH-based git
#   operations (github.com via .ssh/config IdentityAgent).
# - install-git-tools.sh's `gh auth login --git-protocol ssh` relies on the
#   agent being live so the device-code flow's verification key works.
# - Note: pre-install.sh already installed the 1Password *app* via brew, so
#   the GUI is available; this script installs the CLI, plugins, .ssh/config.
# Lay down dotfiles via chezmoi (or legacy stow) BEFORE any tooling that
# consumes them — .ssh/config (1Password agent), .gitconfig (git-tools), etc.
if $DOTFILES_STOW; then
	log_verbose "put into .bak all files that need to be stowed"
	"$SCRIPT_DIR/dotfiles-backup.sh"
	log_verbose "install dotfiles note that this needs the personal repo installed to work"
	"$SCRIPT_DIR/dotfiles-stow.sh"
	log_verbose "in the stow process if .ssh is touched the permissions will be too wide"
else
	log_verbose "init from chezmoi (auto-detects new vs existing repo)"
	"$SCRIPT_DIR/install-chezmoi.sh"
fi

log_verbose "install 1Password CLI and SSH agent config"
"$SCRIPT_DIR/install-1password.sh"

if [[ $OSTYPE =~ darwin ]]; then
	log_verbose "mac-install.sh with ${MAC_FLAGS-no flags}"
	"$SOURCE_DIR/bin/mac-install.sh" "${MAC_FLAGS-}"
	# to get the latest mac ports, need to source the new .profile
	# note make sure that things like :ll
	source_profile
	log_verbose "using bash at $(command -v bash)"
fi

if $INSTALL_SECRETS; then
	log_verbose "Bailing secrets from veracrypt"
	"$SCRIPT_DIR/install-secrets.sh"
fi

if $SSH_USE_KEYCHAIN; then
	log_verbose "Adding .ssh key passphrases to keychain or keyring"
	"$SCRIPT_DIR/install-ssh-config.sh"
else
	log_verbose "Make sure to enable 1Password"
fi

# docker or colima installation (default: none to save RAM)
case "$DOCKER_INSTALL" in
docker)
	log_verbose "Installing Docker Desktop"
	if ! "$BIN_DIR/install-docker.sh"; then
		log_exit 0 "need to logout and return to get into the docker group"
	fi
	log_verbose "Multiple login to all container registries with -a"
	"$BIN_DIR/login-container-registry.sh"
	;;
colima)
	log_verbose "Installing Colima (lightweight Docker alternative)"
	"$BIN_DIR/install-docker-alternative.sh" -c
	log_verbose "Multiple login to all container registries with -a"
	"$BIN_DIR/login-container-registry.sh"
	;;
*)
	log_verbose "Skipping docker installation (use -D docker or -D colima to install)"
	;;
esac

# install-git-tools needs python
log_verbose "installing python"
"$SCRIPT_DIR/install-python.sh"

# the {-} means replace with null if FORCE_FLAG is not set
log_verbose "Installing git tools"
"$SCRIPT_DIR/install-git-tools.sh" -u "$REPO_USER" -e "$REPO_EMAIL"
# The pre-commit binary comes from the brew PACKAGES list above; this wires its
# git hooks into every repo under $SOURCE_DIR that has a .pre-commit-config.yaml
# so a first run leaves all of them with working hooks. Non-fatal: a repo that
# cannot take hooks must not abort the rest of the install.
log_verbose "Installing pre-commit hooks in repos under $SOURCE_DIR"
"$SCRIPT_DIR/install-pre-commit.sh" "$SOURCE_DIR" ||
	log_warning "install-pre-commit.sh returned $?"
# git-lfs no longer used — keep call commented for easy re-enable
# log_verbose must be installed is git lfs is used before installing repos
# "$BIN_DIR/install-git-lfs.sh"  (retire LFS in a repo: remove-git-lfs.sh)
log_verbose install repos only if not in docker

# now assume we are installing src, src/bin and src/lib
# if ! in_os docker &&
#	"$SCRIPT_DIR/install-repos.sh" "${FORCE_FLAG-}"; then
#	log_warning "install-repos.sh returned $?"
#fi

# required before install-zsh
"$SCRIPT_DIR/install-tmux.sh"
"$SCRIPT_DIR/install-prompt.sh" # was install-powerline.sh → install-prompt.sh (r-cto-dev-install-naming)
"$SCRIPT_DIR/install-solarized.sh"
"$SCRIPT_DIR/install-nvim.sh"
# install this after you stow
log_verbose "Install Zsh options"
"$SCRIPT_DIR/install-zsh.sh"

"$SCRIPT_DIR/install-go.sh"
"$SCRIPT_DIR/install-rust.sh"

log_warning mac-install.sh must be run first before sourcing libraries
# These are set later as they depend on variables that can be
# positional parameters

# No long use these entries instead all keys are used and config file
# FULL_GIT_KEY="$REPO_USER@$GIT_KEY"
# FULL_LOCAL_KEY="$REPO_USER@$LOCAL_KEY"
# log_verbose assembling the full git key as $FULL_GIT_KEY and $FULL_LOCAL_KEY
# the installation of packages

if in_os linux; then
	log_verbose "checking if this is bare metal linux"
	"$SCRIPT_DIR/linux-install.sh"

fi

log_verbose "Install markdown and mkdocs tools"
"$BIN_DIR/install-mkdocs.sh"
# deprecated Sphinx use Markdown
# "$SCRIPT_DIR/install-sphinx.sh"
"$SCRIPT_DIR/install-markdown.sh"

mkdir -p "$WS_DIR"

# Clone the data repo (default: tne-ai/data) into $DATA (default: $WS_DIR/data).
# Used by convert-hf-to-gguf.sh and other scripts under $DATA/. Override the
# location with DATA= or the source with DATA_REPO_URL= at the top of this
# script. Skipped if already cloned; `git pull` is left to the user so we
# don't surprise-overwrite uncommitted local changes in a dataset tree.
if [[ -d $DATA/.git ]]; then
	log_verbose "$DATA already cloned (skipping; use 'git -C $DATA pull' to update)"
elif [[ -d $DATA && -n "$(ls -A "$DATA" 2>/dev/null)" ]]; then
	log_warning "$DATA exists and is non-empty but not a git repo — refusing to clone over it"
else
	log_verbose "cloning $DATA_REPO_URL into $DATA"
	if ! git clone "$DATA_REPO_URL" "$DATA"; then
		log_warning "could not clone $DATA_REPO_URL (check 1Password SSH agent and gh auth)"
	fi
fi

# common packages

# bfg - remove passwords and big files you didn't mean to commit this is snap only
# curl - not clear if needed but MacOS doesn't have the latest
# fzf - fast search for directories etc.
# gh - github cli
# mandoc - To get the version with man --path
# ripgrep - way better grepping
# sudo - Linux only
# lua - for lib-config.sh and neovim
# luarocks - lua package manager
# stylua - style checker for lua

PACKAGES+=(

	bashdb
	curl
	direnv # manage environment variables with .envrc
	font-alegreya-sc
	font-source-serif-pro
	fzf
	golang
	lua
	luarocks
	stylua
	graphviz
	mandoc
	mmv
	pre-commit
	ripgrep

)

if ! in_os mac; then
	log_verbose "install linux packages"
	PACKAGES+=(uuid-runtime)
	# qemu-user-static allows qemu to run non-Intel binaries as does bin-fmt-supprt
	# ppa-purge to remove ubuntu repos
	# v4l-utils for usb cameras
	PACKAGES+=(qemu-user-static binfmt-support v4l-utils)
	# This needs to be installed before docker-py which is no longer needed
	# PYTHON_PACKAGES+=" requests[security] "
	# find members of a group needed by ZFS tools
	PACKAGES+=(members)
	# password generator
	PACKAGES+=(pwgen)

	# Note that http://stackoverflow.com/questions/29099404/ssl-insecureplatform-error-when-using-requests-package
	# So this docker-py used to requires requests[security]
	# name also changed to just docker
	log_verbose "no pip install docker install docker-py instead"
	log_verbose if you mistakely install docker, you need to remove both docker and docker-py
	log_verbose before installing docker-py again

	if ! in_wsl; then
		log_verbose "install snap packages only in real linux not in wsl"
		# https://snapcraft.io/install/bfg-repo-cleaner/ubunt-
		sudo snap install bfg-repo-cleaner --beta
	fi

fi

# Note do not quote, want to process each as separate arguments
log_verbose "installing ${PACKAGES[*]}"
# `[[ -v VAR ]]` is bash 4.2+; use the ${var+x} idiom for bash 3.2 fallback.
if [[ -n ${PACKAGES+x} ]]; then
	package_install "${PACKAGES[@]}"
fi

# currently no python packages are needed
if [[ -n ${PYTHON_PACKAGES+x} ]]; then
	log_verbose "installing python packages ${PYTHON_PACKAGES[*]} in user mode and upgrade dependencies"
	# pip_install --user --upgrade "${PYTHON_PACKAGES[@]}"
	pipx_install "${PYTHON_PACKAGES[@]}"
fi

# https://kislyuk.github.io/argcomplete/ for pytest
log_verbose "complete argcomplete parse"
# this is not found in the instalation
#activate-global-python-argcomplete

log_verbose "installing development and devops systems"
"$SCRIPT_DIR/install-node.sh"
"$SCRIPT_DIR/install-google-cloud-sdk.sh"
# Jupyter not used, use claude instead
# "$SCRIPT_DIR/install-jupyter.sh"
"$SCRIPT_DIR/install-google-chrome.sh"
if in_os mac; then cask_install brave-browser signal wechat whatsapp; fi
"$SCRIPT_DIR/install-vscode.sh"
"$SCRIPT_DIR/install-ai.sh"

# ── Health check: verify the full AI stack after install ──────────────────────
log_verbose "Running AI stack health check (compass.sh --status)"
"$SCRIPT_DIR/compass.sh" --status || log_warning "compass.sh --status reported issues — review output above"

"$SCRIPT_DIR/install-messaging.sh"
"$SCRIPT_DIR/install-pomodoro.sh"

"$SCRIPT_DIR/install-ssh.sh"
log_verbose Also allow ssh into this machine so you can switch to using consoler
if [[ $OSTYPE =~ darwin ]]; then
	systemsetup -setremotelogin on
fi
log_verbose ssh has now been installed and iam-key server as well
log_verbose you can now quit this and run the rest via ssh
log_verbose and use ssh key forwarding to handle credentials

if [[ $OSTYPE =~ darwin ]]; then
	log_verbose mac post installation for things that need ssh keys
	log_verbose runs after the stow so that dotfiles are not overwritten

fi

# Now installed by bootstrap-dev but no harm to run again
log_verbose install nvidia
# install nvidia and cuda
"$SCRIPT_DIR/install-nvidia.sh"

log_verbose check for various wifi adapters
"$SCRIPT_DIR/install-dwa182.sh"
"$SCRIPT_DIR/install-bcm4360.sh"
"$SCRIPT_DIR/install-bcm43228.sh"

log_verbose install linters
"$SCRIPT_DIR/install-lint.sh"

# need to make sure we quoting correctly as bash version contains parentheses
# Bump now using bash version 5
log_assert "bash --version | awk 'NR==1 {print \$4}' | grep -q '^[45]'" "bash version 4 detected"
# This script can run in Bash 3, but you need to make sure that all the
if [[ $BASH_VERSION != 4* && $BASH_VERSION != 5* ]]; then
	log_warning "$SCRIPTNAME running $BASH_VERSION but subscripts running in $(bash --version | head -1)"
fi

log_verbose "Installing fonts"
"$BIN_DIR/install-fonts.sh"

# deprecated now use config_setup to do the same thing
# if ! "$SCRIPT_DIR/set-profile.sh"; then
# log_warning
# fi
# config_setup
log_verbose "source profiles in case we did not reboot"
source_profile

log_verbose "Install organization specific componenets for $USER_ORG if any"
run_if "$SCRIPT_DIR/$USER_ORG-install.sh"

# Assumes that personal.git is at the same level as src
log_verbose Chain to your personal installs
# https://stackoverflow.com/questions/255898/how-to-iterate-over-arguments-in-a-bash-script
run_if "$SOURCE_DIR/user/$USER/bin/user-install.sh" "$@"

# not sure this is needed
# log_verbose "Now chain to .rc"
# config_setup_end

# log_verbose update all submodules only for special use cases
# "$SOURCE_DIR/scripts/build/update-all-submodules.sh"

# This next section is for linux only
if [[ $OSTYPE =~ darwin ]]; then
	log_exit "mac finished"
fi

log_verbose set hostname if needed
if [[ $NEW_HOSTNAME != "$HOSTNAME" ]]; then
	"$SCRIPT_DIR/set-hostname.sh" -f "$NEW_HOSTNAME"
	exit 4
fi

if ! groups | grep docker; then
	if sudo service iam-key status | grep running >/dev/null; then
		log_warning "$USER is not in group docker"
		log_warning edit the /etc/opt/tongfamily/iam-key.conf.yml to allow docker
		log_warning and also sudo, sudonopass and sambashare
		log_warning afterwards run sudo service iam-key restart
		log_warning and check that it worked with journalctld -xe | grep iam
		log_warning and the logout to have groups take effect
	else
		log_warning not in docker group, logout and return to this script
	fi
	log_error 1 "not in docker group"
fi

# Goodsync introduces a non-portable issue. On Mac OS X, you can have a space in
# a path name, but w-enable-docker barfs on it
# This intense like use \( \) to group parts of regex lookf or spaces
# not prefixed by a backslash and adds them
log_verbose fixup PATH to never have a space by itself
for profile in "$HOME/.bash_profile" "$HOME/.profile" "$HOME/.bashrc"; do
	if [[ -e $profile ]]; then
		sed -i 's/\(^PATH=\).*\([^\\]\)\( \)/\\&2/g' "$profile"
	fi
done

# log_verbose enable docker
# log_verbose if you wnat to run wscons then run "$SOURCE_DIR/local-bin/w-enable-docker"
# log_verbose "$SOURCE_DIR/local-bin/wscons pre" for unit tests
# log_verbose "$SOURCE_DIR/local-bin/wvrun"

log_verbose either logout and login or source "$HOME/.profile" to get development command
# deprecated, but you can setup machines if you want

# First way is to use conditional if
# http://wiki.bash-hackers.org/syntax/pe#use_an_alternate_value
# if variable is unset then it is nothing otherwise send a flag
# sending via flags but does not work if ACCOUNTS for instance
# set to false, so this only works if false is really an unset
#"$SOURCE_DIR/install-machines.sh" ${ACCOUNTS:+"-a"} \
#                                  ${DEPLOY_MACHINE:+"-x"} \
#                                  ${TESTING_MACHINE:+"-t"}
# alternate way to set variables

if $ACCOUNTS || $DEPLOY_MACHINE || $TESTING_MACHINE; then
	export ACCOUNTS DEPLOY_MACHINE TESTING_MACHINE
	"$SCRIPT_DIR/install-machines.sh"
	export -n ACCOUNTS DEPLOY_MACHINE TESTING_MACHINE
fi

log_warning to get the correct path, either source ~/.profile or logout
