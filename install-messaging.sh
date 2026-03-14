#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## install messaging and chat applications
## Installs WhatsApp, Telegram, Discord, Slack, Signal, Zoom, and Microsoft Teams
## Merges and supersedes install-slack.sh
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

OPTIND=1
export FLAGS="${FLAGS:-""}"

while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs messaging and chat applications via Homebrew
			usage: $SCRIPTNAME [ flags ]
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -f $($FORCE && echo "do not ")force reinstall

			Installs these messaging apps:
				WhatsApp    - Meta messaging (brew cask)
				Telegram    - Telegram messaging (brew cask)
				Discord     - Discord chat (brew cask)
				Slack       - Slack workspace chat (brew cask)
				Signal      - Signal private messenger (brew cask)
				Zoom        - Zoom video conferencing (brew cask)
				Microsoft Teams - Teams chat and meetings (brew cask)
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
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

if [[ $SCRIPT_DIR =~ /Volumes ]]; then
	# shellcheck disable=SC1091
	source lib-install.sh lib-mac.sh lib-util.sh
else
	source_lib lib-install.sh lib-mac.sh lib-util.sh
fi

if in_os docker; then
	log_exit "no need for messaging apps in docker"
fi

CASK_FLAGS=()
if $FORCE; then
	CASK_FLAGS+=(--force)
fi

CASK=(
	whatsapp
	telegram
	discord
	slack
	signal
	zoom
	microsoft-teams
)

if in_os mac; then

	log_verbose "Installing messaging apps via brew cask: ${CASK[*]}"
	# shellcheck disable=SC2068
	cask_install ${CASK_FLAGS[@]+"${CASK_FLAGS[@]}"} "${CASK[@]}"

elif in_os linux; then

	log_verbose "Installing messaging apps on Linux"
	snap_install --classic slack
	snap_install discord
	snap_install telegram-desktop
	snap_install signal-desktop
	snap_install zoom-client

	log_warning "Microsoft Teams: use the web app at https://teams.microsoft.com"
	log_warning "WhatsApp: use the web app at https://web.whatsapp.com"

fi
