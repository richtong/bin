#!/usr/bin/env bash
# vim: sw=4 ts=4 noet:
## The above gets the latest bash on Mac or Ubuntu
##
## bootstrap to install.sh copy this down and you will have enough to get the
## src repo note this must run on factory version of bash in MasOS so no bash 4.x isms
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
OPTIND=1

REPO_ORG="${REPO_ORG:-"tne-ai"}"
WS_DIR="${WS_DIR:-"$HOME/ws"}"
VERACRYPT="${VERACRYPT:-false}"
VERBOSE="${VERBOSE:-false}"
DEBUGGING="${DEBUGGING:-false}"

while getopts "hdvg:c" opt; do
	case "$opt" in
	h)
		cat <<EOF
$SCRIPTNAME: Prebuild before install.sh can run requires no other files
	It installs assuming Bash 3.x and add 1Password
	Then links to the key one and copies in a temporary ssh config

flags: -h help
		-d debugging (default: $DEBUGGING)
		-v verbose (default: $VERBOSE)
		-g Github Organization (default: $REPO_ORG)
		-c Veracrypt install (deprecated) (default: $VERACRYPT)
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
		# add the -v which works for many commands
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	g)
		export REPO_ORG="$OPTARG"
		;;
	c)
		VERACRYPT="$($VERACRYPT && echo false || echo true)"
		;;
	*)
		echo "no -$opt" >&2
		;;
	esac
done

# shellcheck source=./include.sh
# if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

set -u

echo "$SCRIPTNAME: install homebrew and bash" >&2
if [[ $(uname) =~ Linux ]]; then
	# git-lfs no longer used
	sudo apt install -y -qq curl git
fi
if ! command -v brew >/dev/null; then
	/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

# Force Homebrew first in PATH for ALL shells (login, non-login, subshells,
# every `#!/usr/bin/env bash` script) — system-wide and persistent.
#
# Background: macOS's /etc/profile invokes /usr/libexec/path_helper which
# builds PATH from /etc/paths (system dirs) first, then APPENDS each file
# in /etc/paths.d/. Homebrew's installer drops a /etc/paths.d/homebrew file
# with /opt/homebrew/bin, but appending puts it AFTER /usr/bin and /bin —
# so /bin/bash (3.2) wins over /opt/homebrew/bin/bash (5.x). Shell-rc
# tricks like `eval "$(brew shellenv)"` only fix interactive login shells;
# the env-bash shebang in scripts still loses.
#
# Right fix: prepend /opt/homebrew/bin (or arch-correct equivalent) to
# /etc/paths so path_helper itself emits the correct order. Idempotent:
# we only edit if the homebrew prefix isn't already the first line.
HOMEBREW_BIN=""
if [[ $OSTYPE =~ darwin ]]; then
	if [[ -x /opt/homebrew/bin/brew ]]; then
		HOMEBREW_BIN=/opt/homebrew/bin
	elif [[ -x /usr/local/bin/brew ]]; then
		HOMEBREW_BIN=/usr/local/bin
	fi
fi
if [[ -n $HOMEBREW_BIN && -f /etc/paths ]]; then
	if [[ $(head -1 /etc/paths) != "$HOMEBREW_BIN" ]]; then
		echo "$SCRIPTNAME: prepending $HOMEBREW_BIN to /etc/paths (needs sudo)" >&2
		sudo sh -c "
			cp /etc/paths /etc/paths.bak.\$(date +%Y%m%d%H%M%S)
			grep -vx '$HOMEBREW_BIN' /etc/paths > /tmp/paths.\$\$
			(echo '$HOMEBREW_BIN'; cat /tmp/paths.\$\$) > /etc/paths
			rm /tmp/paths.\$\$
		"
		echo "$SCRIPTNAME: /etc/paths updated. New login shells will pick up Homebrew first." >&2
	else
		echo "$SCRIPTNAME: /etc/paths already has $HOMEBREW_BIN first" >&2
	fi
fi

# Shell profile chain scaffolding — see lib/lib-config.sh for full explanation.
#
# Goal: PATH (including ~/.local/bin for pipx tools) must be available in ALL
# bash contexts: login shells, non-login subshells, pipenv, Claude Code, etc.
#
# The chain we build:
#   .bash_profile → .profile → .bashrc   (login shells: Terminal, iTerm2, ssh)
#   .bashrc → .profile → .bashrc         (non-login shells, via _PROFILE_SOURCED guard)
#
# Key insight: on macOS, Terminal/iTerm2 open LOGIN shells and read .bash_profile
# first. Since .bash_profile exists, .profile is NEVER read directly — only via
# our explicit `source .profile` in .bash_profile. Non-login shells (subshells,
# pipenv, Claude Code) skip .bash_profile entirely and only read .bashrc.
#
# The _PROFILE_SOURCED guard closes the gap:
#   .profile sets:   export _PROFILE_SOURCED=1
#   .bashrc checks:  if [ -z "$_PROFILE_SOURCED" ]; then source .profile; fi
# This ensures .profile runs exactly once regardless of shell type, without
# infinite recursion (.profile sources .bashrc which would re-source .profile).
#
# .zshrc and .zprofile cannot have any output because p10k instant prompt
# complains. zsh does not need the guard — .zshrc is always sourced.
# implements the strategy in ./lib/lib-config.sh
# .bash_profile -> .profile -> (if BASH) -> .bashrc
pushd "$HOME" >/dev/null
for PROFILE in .profile .bash_profile .bashrc .zprofile .zshrc; do

	if [[ ! -e $PROFILE ]]; then
		# Pick shebang. A naive `A && echo bash || B && echo zsh || echo sh`
		# chain is broken: when echo bash succeeds, the next `&& echo zsh`
		# still runs (the `||` only short-circuits the immediately preceding
		# clause, not the whole expression), so the file gets `bash\nzsh`.
		case "$PROFILE" in
		*bash*) SHEBANG_INTERP="bash" ;;
		.z*) SHEBANG_INTERP="zsh" ;;
		*) SHEBANG_INTERP="sh" ;;
		esac
		cat >"$PROFILE" <<-EOF
			#!/usr/bin/env $SHEBANG_INTERP
		EOF
	fi

	if ! grep -q "^# Added by $SCRIPTNAME" "$PROFILE"; then
		echo "$SCRIPTNAME: update $PROFILE" >&2
		echo "# Added by $SCRIPTNAME on $(date)" >>"$PROFILE"
		case $PROFILE in
		.profile)
			cat >>"$PROFILE" <<-'EOF'
				# echo ".profile called from $0"
				# Guard: mark .profile as sourced so .bashrc can detect non-login shells.
				# Chain: login shells go .bash_profile -> .profile -> .bashrc
				#        non-login shells go .bashrc -> (sees _PROFILE_SOURCED unset) -> .profile -> .bashrc
				#        The guard prevents the infinite loop when .profile re-sources .bashrc.
				export _PROFILE_SOURCED=1
				# Always re-run brew shellenv — /etc/profile's path_helper rebuilds PATH
				# on every login and demotes Homebrew. Without re-running this, the
				# Homebrew prefix (incl. homebrew bash) ends up after /usr/bin.
				HOMEBREW_PREFIX="/opt/homebrew"
				if  uname | grep -q Linux; then
					HOMEBREW_PREFIX="/home/linuxbrew/.linuxbrew"
				elif uname | grep -q Darwin && uname -m | grep -q x86_64; then
					HOMEBREW_PREFIX="/usr/local"
				fi
				if [ -x "$HOMEBREW_PREFIX/bin/brew" ]; then
					eval "$($HOMEBREW_PREFIX/bin/brew shellenv)"
				fi
				# chaining to if BASH .bash_profile -> .profile -> .bashrc
				if echo "$BASH" | grep -q "bash" && [ -f "$HOME/.bashrc" ]; then . "$HOME/.bashrc"; fi
			EOF

			echo "$SCRIPTNAME: make brew available in this script source $PROFILE" >&2
			# need to turn off set -u as undefined variables as the profile may have these
			set +u
			echo "source $PROFILE" >&2
			# Some installs may have missing files so ignore them
			# shellcheck disable=SC1091,SC1090
			if ! source "$PROFILE"; then
				echo "SCRIPTNAME: warning $PROFILE failure"
			fi

			;;
		.bash_profile)
			# because macos Terminal only calls .bash_profile, chain to .profile
			cat >>"$PROFILE" <<-'EOF'
				echo ".bash_profile: ${BASH_SOURCE[0]} called from $0"
				if [[ -r $HOME/.profile ]]; then source "$HOME/.profile"; fi
			EOF
			;;
		.bashrc)
			cat >>"$PROFILE" <<-'EOF'
				# echo ".bashrc: $BASH_SOURCE[0] called from $0"
				# Non-login shells (subshells, Claude Code, pipenv) skip .bash_profile and
				# .profile, so PATH (including ~/.local/bin for pipx) is never set.
				# Source .profile here if it hasn't run yet. The _PROFILE_SOURCED guard
				# in .profile prevents the infinite loop (.profile re-sources .bashrc).
				if [ -z "$_PROFILE_SOURCED" ] && [ -f "$HOME/.profile" ]; then . "$HOME/.profile"; fi
				# make sure to guard interactives with if [[ $- == *i* ]]; then XXX; fi
			EOF
			;;
		.zprofile)
			# zsh does NOT auto-source ~/.profile (unlike bash login via .bash_profile).
			# Per r-cto-dev145, explicitly source ~/.profile here so shell-agnostic env
			# exports reach zsh users via the canonical login chain:
			# .zshenv -> .zprofile -> .zshrc -> .zlogin
			# No output (p10k instant prompt complains about output before its hook).
			cat >>"$PROFILE" <<-'EOF'
				# Source ~/.profile for shell-agnostic env exports (r-cto-dev145).
				[[ -f "$HOME/.profile" ]] && . "$HOME/.profile"
			EOF
			;;
		.zshrc)
			# .zshrc is read by zsh on every interactive shell (login + non-login).
			# Login: .zprofile already sourced .profile above; nothing to do here.
			# Non-login: source .profile here so subshells get PATH/env.
			# No output before any p10k instant-prompt block.
			cat >>"$PROFILE" <<-'EOF'
				# Source ~/.profile for non-login interactive zsh (r-cto-dev145).
				# Login zsh already sourced it via .zprofile.
				[[ -z "$_PROFILE_SOURCED" ]] && [[ -f "$HOME/.profile" ]] && . "$HOME/.profile"
			EOF
			;;
		esac
	fi
done
popd >/dev/null

# Detect HOMEBREW_PREFIX and run brew shellenv to put Homebrew ahead of /usr/bin.
# Sourcing .profile is unsafe here: .profile chains to .bashrc, and with set -eo
# pipefail any non-zero exit in that chain kills this script prematurely.
HOMEBREW_PREFIX="/opt/homebrew"
if uname | grep -q Linux; then
	HOMEBREW_PREFIX="/home/linuxbrew/.linuxbrew"
elif uname | grep -q Darwin && uname -m | grep -q x86_64; then
	HOMEBREW_PREFIX="/usr/local"
fi
if [[ -x "$HOMEBREW_PREFIX/bin/brew" ]]; then
	eval "$("$HOMEBREW_PREFIX/bin/brew" shellenv)"
fi

if ! command -v brew >/dev/null; then
	echo "$SCRIPTNAME: Brew installation failed" >&2
	exit 1
fi

# coreutils gets us readlink
# since this forces a brew update and upgrade need to
# run this first and this require xcode
echo "$SCRIPTNAME: brew update and greedy upgrade"
brew update
if [[ $OSTYPE =~ darwin ]] && ! xcode-select -p; then
	xcode-select --install
	# greedy is only for casks
	brew upgrade --greedy
else
	brew upgrade
fi

echo "$SCRIPTNAME: install latest bash and git"
for package in bash zsh coreutils git gh; do
	if ! brew list "$package" &>/dev/null; then
		brew install "$package"
	fi
done

if [[ ! $(command -v bash) =~ $HOMEBREW_PREFIX ]]; then
	echo "$SCRIPTNAME: Brew installation of bash failed" >&2
	exit 2
fi

# https://github.com/thoughtbot/laptop/issues/447
echo "$SCRIPTNAME: change login shell to homebrew bash" >&2
if ! grep -q "$HOMEBREW_PREFIX/bin/bash" /etc/shells; then
	sudo tee -a /etc/shells >/dev/null <<<"$HOMEBREW_PREFIX/bin/bash"
fi
# Only run chsh if the login shell is not already set correctly
current_shell=$(dscl . -read /Users/"$USER" UserShell 2>/dev/null | awk '{print $2}')
if [[ $current_shell != "$HOMEBREW_PREFIX/bin/bash" ]]; then
	chsh -s "$HOMEBREW_PREFIX/bin/bash"
else
	echo "$SCRIPTNAME: login shell already set to $HOMEBREW_PREFIX/bin/bash"
fi

echo "$SCRIPTNAME: make sure we can see brew and coreutils on reboot"

# fail the next command if no 1Password.app
if [[ $OSTYPE =~ darwin ]]; then
	echo "$SCRIPTNAME: Use 1password for all credentials enable developer settings"
	PACKAGES="1password"

	if $VERACRYPT; then
		echo "$SCRIPTNAME: veracrypt and backing google drive installed"
		PACKAGES+=" veracrypt google-drive"
	fi

	# shellcheck disable=SC2086
	for package in $PACKAGES; do
		if ! brew list "$package" &>/dev/null; then
			brew install --force "$package"
		fi
	done
	# deprecated use 1Password mode
	# read -rp "$SCRIPTNAME: Login with Google Drive with Veracrypt vault, press enter when done"
	# open -a "Google Drive"
elif [[ $OSTYPE =~ linux ]] && lspci | grep -q VMware; then
	echo "In VMWare assume we use 1Password and SS keys from the host"
elif ! command -v 1password >/dev/null; then
	# https://support.1password.com/install-linux/
	KEYRING="/usr/share/keyrings/1password-archive-keyring.gpg"
	if [[ ! -e $KEYRING ]]; then
		curl -sS https://downloads.1password.com/linux/keys/1password.asc |
			sudo gpg --dearmor --output "$KEYRING"
	fi
	REPO="https://downloads.1password.com/linux/debian/amd64"
	sudo touch /etc/apt/sources.list.d/1password.list
	if ! grep -q "$REPO" /etc/apt/sources.list.d/1password.list; then
		echo "deb [arch=amd64 signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] $REPO stable main" |
			sudo tee /etc/apt/sources.list.d/1password.list
	fi
	DEBSIG="/etc/debsig/policies/AC2D62742012EA22/"
	sudo mkdir -p "$DEBSIG"
	if [[ ! -e $DEBSIG/1password.pol ]]; then
		curl -sS https://downloads.1password.com/linux/debian/debsig/1password.pol |
			sudo tee "$DEBSIG/1password.pol"
	fi
	KEYRING_DIR="/usr/share/debsig/keyrings/AC2D62742012EA22"
	sudo mkdir -p "$KEYRING_DIR"
	if [[ ! -e $KEYRING_DIR/debsig.gpg ]]; then
		curl -sS https://downloads.1password.com/linux/keys/1password.asc |
			sudo gpg --dearmor --output "$KEYRING_DIR/debsig.gpg"
	fi
	if sudo apt-get update -y && sudo apt-get install -y 1password 1password-cli; then
		echo "apt install 1password failed do snap install"
		if command -v snap >/dev/null && ! snap install 1password >&/dev/null; then
			echo "1Password snap install failed"
		fi
	fi

	# https://linuxhint.com/google_drive_installation_ubuntu/
	echo "On Ubuntu go to Settings > Online Accounts > Google and sign on"

	if $VERACRYPT; then
		echo "$SCRIPTNAME: install veracrypt"
		if ! command -v veracrypt >/dev/null && ! command -v snap >/dev/null && ! snap install veracrypt &>/dev/null; then
			# https://linuxhint.com/install-use-veracrypt-ubuntu-22-04/
			sudo add-apt-repository -y ppa:unit193/encryption
			sudo apt-get update -y && sudo apt-get install -y veracrypt
		fi
	fi
fi

if ! mkdir -p "$WS_DIR/git"; then
	echo "SCRIPT_NAME: Cannot create $WS_DIR/git"
	exit 2
fi

if [[ ! -e "$WS_DIR/git/src" ]]; then
	if [[ $OSTYPE =~ darwin ]]; then
		echo "$SCRIPTNAME: opening 1Password — finish sign-in, enable the SSH agent" >&2
		echo "  (Settings → Developer → Use the SSH agent), then load your GitHub key." >&2
		open -a "1Password" || true
		read -rp "$SCRIPTNAME: press Enter once 1Password SSH agent is configured..."
	fi
	echo "$SCRIPTNAME: when calling gh auth login make sure to name the key so it appears properly in gnome-keyring"
	gh auth login
	echo "$SCRIPTNAME: gh auth login creates a key ~/.ssh/id_ed25519 do not delete from .ssh/config"
	git clone "git@github:$REPO_ORG/src"
	pushd src
	git submodule update --init --remote bin lib
fi
echo "$SCRIPTNAME: Restart the terminal to get new bash and profile"
