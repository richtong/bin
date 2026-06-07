#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## install Zsh
## https://phuctm97.com/blog/zsh-antigen-ohmyzsh
## https://www.viget.com/articles/zsh-config-productivity-plugins-for-mac-oss-default-shell/
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
# do not need To enable compatibility with bashdb instead of set -e
# https://marketplace.visualstudio.com/items?itemName=rogalmic.bash-debug
# trap 'exit $?' ERR
OPTIND=1
CHSH="${CHSH:-false}"
export FLAGS="${FLAGS:-""}"
while getopts "hdvc" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Zsh
			    usage: $SCRIPTNAME [ flags ]
				flags: -h help
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
				-c change default shell (default: $CHSH)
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
	c)
		CHSH=true
		;;
	*)
		echo "not flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck source=./include.sh
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

source_lib lib-util.sh lib-config.sh lib-install.sh

brew_install zsh zinit
# install these with zinit so we don't have to add source
#zsh-autosuggestion zsh-syntax-highlighting

log_verbose "Add homebrew zsh to /etc/shells"
ZSH_PATH="$(brew --prefix)/bin/zsh"
config_add_shell "$ZSH_PATH"

if $CHSH; then
	log_verbose "Change default shell to zsh"
	config_change_default_shell "$ZSH_PATH"
fi

log_verbose "Adding Oh My Zsh"
# https://osxdaily.com/2021/11/15/how-install-oh-my-zsh-mac/
if [[ ! -e $HOME/.oh-my-zsh ]]; then
	log_verbose "Install Oh My Zsh"
	# KEEP_ZSHRC=yes  : do not overwrite our existing .zshrc (chezmoi-managed
	#                   or stowed); otherwise omz copies its template over it
	#                   and a fresh zsh hits 'compdef: command not found'
	#                   because the template calls compdef before compinit.
	# RUNZSH=no       : do not spawn a demo zsh at the end (interrupts the
	#                   parent install script and runs a stale env).
	# CHSH=no         : we set the login shell separately above; let chsh
	#                   stay user-controlled.
	# --unattended    : do not prompt for confirmation.
	KEEP_ZSHRC=yes RUNZSH=no CHSH=no \
		sh -c "$(curl -fsSL https://raw.github.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" \
		"" --unattended
fi

# https://travis.media/top-10-oh-my-zsh-plugins-for-productive-developers/
# from @atong suggestions and https://travis.media/top-10-oh-my-zsh-plugins-for-productive-developers/

PACKAGE+=(
	pygments
	autojump
)
log_verbose "Install Package ${PACKAGE[*]}"
package_install "${PACKAGE[@]}"

log_verbose "The F*ck requires special install"
"$BIN_DIR/./install-thefuck.sh"

log_verbose "Adding OMZ plugins"
log_verbose "Pygment syntax highlighter must be linked so overwrite"
brew link --overwrite pygments
log_verbose "Install fzf after vi-mode as the Ctrl-R conflict"

# deprecated
# btrestart - restart bluetooth
# pushdf - push finder dir, showfiles - sho hidden in Finder
# ipfs
# ubuntu - acs apt-cache search
# pipenv pcl is pipenv clean prun and psh and psy for sync
# ubuntu
# azure  # completions

# Plugins are split into two lists: zinit-compatible (lazy load) and zinit-broken (native OMZ only).
# Periodically verify the zinit-broken list — some may be fixed in newer zinit/OMZ versions.
# Last verified: 2026-05-10. Search: "zinit OMZP::<plugin> error site:github.com" to recheck.
#
# ZINIT-BROKEN: these must load via native OMZ plugins+=() because zinit breaks them.
# Verified broken as of 2026-05-10 (see tne-plugins/BUGS.md for root causes):
OMZ_PLUGIN+=(
	vi-mode              # zinit wait deferred load breaks Ctrl-R history ordering (must precede fzf)
	macos                # missing $ZSH_CACHE_DIR/completions when loaded via zinit
	wd                   # multi-file plugin; zinit only fetches one file (needs _fix-omz-plugin workaround)
	zsh-navigation-tools # incomplete file fetch via zinit causes "history not found"
)
# Candidates for migration to zinit (were broken, no longer confirmed broken as of 2026-05-10):
# emoji, encode6, git-escape-magic, rg — move to PLUGIN+=() below if they work for you

# ZINIT-COMPATIBLE: all other plugins load lazily via zinit (faster startup).
# Do NOT add plugins here that are in OMZ_PLUGIN above — that is a duplicate.
# Rule: if a plugin works via zinit, it belongs here, not in OMZ_PLUGIN.
PLUGIN+=(
	# vi-mode is in OMZ_PLUGIN (zinit-broken) — do not add here
	# 1password loaded separately below with [[ -o interactive ]] guard —
	# the omz plugin runs `op completion zsh` which triggers 1Password biometric
	# auth even in non-interactive login shells (e.g. claude-mem hook uses
	# $SHELL -lc 'echo $PATH' which sources .zshrc). See ~/ws/git/src/sys/tne-plugins/BUGS.md.
	alias-finder # if there is an alias for a command it suggests it
	aliases      # acs shows all alias by group
	mise         # mise - completions for universal version manager
	# autoenv           # source autoenv/activate.sh deprecated use direnv instread
	autojump          # autojump - j does a fuzzy search for a directory complements warp
	aws               #completions
	bgnotify          # baackground notify
	brew              # bubo brew update & brew outdated bubc brew update && brew
	chezmoi           # completions
	colored-man-pages # colored-man-pages - make man pages look nice
	colorize          # colorize - uses pygmenter to ccat files in color
	command-not-found # suggestions
	common-aliases    # l ls -lFh h history ff find . -type f -name hgrep
	conda             # aliases
	copybuffer        # Ctrl-O to copy current text to the clipbard
	copyfile          # puts the contents of the file to your clipboard
	copypath          # copy the last path onto clipboard
	dircycle          # cycle through the last 10 directories with CTRL-SHIFT ⬅️ and ➡️
	direnv            # hook
	dirhistory        # dirhistory - ALT-Left goes to previous directory, ALT-right so like dirs (does not work with AnnePro2)
	docker            # docker - completions and aliases like dbl for docker build
	docker-compose    # docker-compose - completions and alias
	doctl             # doctl - digital ocean command completions
	emoji-clock       # emoji-clock - emoji not characters for clock
	encode64          # encode64 - alias like e64
	extract           # extract - general file extract command
	fancy-ctrl-z      # fancy-ctrl-z - use with Ctrl-Z to return to normal mode instead of needing fg
	fzf               # fzf and vi-mode both use Ctrl-R so use fzf instead put later
	gcloud            # gcloud - google cloud completions
	gh                # gh - add command completions for gh
	git               # git -  ga git add, gca git commit -av, gd - git diff, gfa - git fetch --all --prune
	git-commit        # git-commit - alias for git commit like git build docs, style, wip
	git-escape-magic  # git-escape-magic - do not need to single quote complex expressions like [<>]
	git-lfs           # git-lfs - completions and alias like glfsi git lfs install glfsls
	gitignore         # gitignore - gi list shows all the .gitignore templates
	globalias         # globalias - touch {1..10}<space>
	gnu-utils         # gnu-utils - use gnu without the g prefix
	golang            # golang - alias like gob for go build
	helm
	history   # history - h for history and hs for history | grep but CTRL-R from fzf is
	iterm2    # iterm2 - iterm2_profile <profile> to change it
	jsontools # pp_json pretty print urlencode_json
	kubectl   # kubectl - completions and k kubectl, kaf kubectl apply -f
	# localstack  # deprecated no long maintained
	macos     # tab opens directory in new tab, ofd open in finder
	man       # insert man before previous command
	marked2   # markdown preview
	# microk8s  # removed — plugin deleted from OMZ
	# multipass # removed — plugin deleted from OMZ
	# npm  # removed — plugin deleted from OMZ
	# nvm removed - use mise for node version management
	opentofu   # open source terraform
	pip        # pip - command completion
	podman     # pbl: podman build
	poetry     # aliases
	poetry-env # each entry and poetry shell starts
	pre-commit # prc: pre-commit, prcr pre-commit run
	python     # python py for python, pyfind for find *.py pygrep rand-quote ripgrep
	rsync      # rsync - adda rsync-copy for -avz
	rust       # completions
	ssh        # host completion from ..ssh/config
	# sudo       # ESC twice to add sudo to previous command (too annoying)
	tailscale # completions
	# terraform removed - migrated to opentofu (listed above)
	themes
	thefuck    # ESC twice to correct command (conflicts with sudo plugin do not use together)
	tmux       #  ts for tmus attach -t, tl: tmux list-sessions
	tmuxinator # txs tmuxinator start
	transfer
	vscode               # vsc: code, vscg
	web-search           # google - runs google from command line, bing, ddg
	wp-cli               # Wordpress command line
	xcode                # xcb: xcodebuild
	z                    # yet another directory nav, z p: finds the directory that has p the most
	zsh-interactive-cd   # cd<TAB> starts fzf
	zsh-navigation-tools # n-history, n-cd, n-kill

)

# GitHub dropped SVN support Jan 2024 — OMZ:: used SVN for directory downloads, all 404.
# Use OMZP::name/name.plugin.zsh (raw single-file URL) instead.
# See: https://github.com/zdharma-continuum/zinit/issues/664
log_verbose "convert PLUGIN names to OMZP:: raw file snippets for zinit"
for i in "${!PLUGIN[@]}"; do
	name="${PLUGIN[$i]}"
	PLUGIN[$i]="OMZP::${name}/${name}.plugin.zsh"
done
log_verbose "Adding zinit ${PLUGIN[*]}"

log_verbose "adding zinit plugins must be done early in installation"
# https://gist.github.com/laggardkernel/4a4c4986ccdcaf47b91e8227f9868ded
# Prompt: Starship (replaces Powerlevel10k — p10k on life support since 2024)
# zsh-autosuggestions - long suggestions
# Fix: compinit must only run once. OMZ calls it; Zinit must not re-run it.
# Set ZINIT[COMPINIT_OPTS]=-C and call zinit cdreplay after snippets load.
# test if compaudit returns any bad permissions and if it does seal it up.
# https://stackoverflow.com/questions/12137431/test-if-a-command-outputs-an-empty-string
# note that compaudit does not always exist so check for it and then its output

# Ensure $SHELL is set before plugins load. Some plugins rely on $SHELL for
# syntax detection. Must be set early. See ~/ws/git/src/BUGS.md BUG-004.
if ! config_mark "$(config_profile_interactive_zsh)" "#" "" "SHELL export guard"; then
	config_add "$(config_profile_interactive_zsh)" <<-'EOF'
		export SHELL=${SHELL:-$(which zsh)}
	EOF
fi

# Clean up any stale p10k instant prompt caches (migration: p10k → starship)
rm -f "${XDG_CACHE_HOME:-$HOME/.cache}"/p10k-instant-prompt-*.zsh 2>/dev/null || true

if ! config_mark "$(config_profile_interactive_zsh)"; then
	config_add "$(config_profile_interactive_zsh)" <<-EOF
		command -v compaudit >/dev/null && [[ \$(compaudit) ]] && compaudit | xargs chmod g-w,o-w
		# plugins must be before the source on-my-zsh
		plugins+=(
			${OMZ_PLUGIN[*]}
		)
		# oh-my-zsh will utter it is in asdf so suppress the warning
		source \$ZSH/oh-my-zsh.sh &> /dev/null
		source "\$(brew --prefix)/opt/zinit/zinit.zsh"
		# https://github.com/zdharma-continuum/zinit
		# ZINIT[COMPINIT_OPTS]=-C: OMZ already ran compinit — skip Zinit re-run.
		# Prevents double-compinit startup tax (78-180ms per zprof; see research 2026-06-07).
		ZINIT[COMPINIT_OPTS]=-C
		zinit depth"1" wait for \\
			${PLUGIN[*]} \\
			zsh-users/zsh-autosuggestions zsh-users/zsh-syntax-highlighting oldratlee/hacker-quotes richtong/bash-my-gcp
		# Replay compdef calls deferred by Zinit turbo mode
		zinit cdreplay -q
		# Prompt: Starship — wired by install-starship.sh
		# (Powerlevel10k removed: on life support since 2024-05, no maintenance)
		if command -v starship >/dev/null; then eval "\$(starship init zsh)"; fi
	EOF
fi

# 1password omz plugin loaded separately with interactive guard.
# The plugin runs `op completion zsh` which triggers 1Password biometric auth even in
# non-interactive login subshells (e.g. claude-mem hooks use $SHELL -lc 'echo $PATH'
# which sources .zshrc). Cannot be guarded inside zinit's wait-for block — must be a
# standalone statement. Uses its own config_mark so it is idempotent on re-runs.
# See ~/ws/git/src/sys/tne-plugins/BUGS.md for full root-cause analysis.
if ! config_mark "$(config_profile_interactive_zsh)" "#" "" "1password interactive guard"; then
	config_add "$(config_profile_interactive_zsh)" <<-'EOF'
		[[ -o interactive ]] && zinit snippet OMZP::1password
	EOF
fi

# instead of replace, just append
# use -x so we don't replace if it is already there
# also run after the config_add above to get the mark
#log_warning "if plugins is already in .zshrc remove manually and rerun"
#config_replace -x "$(config_profile_interactive_zsh)" plugins "plugins=(${PLUGIN[*]})"

# https://github.com/zdharma-continuum/zinit/issues/418
if [[ ! -r $(brew --prefix)/opt/zinit/doc/zinit.1 ]]; then
	log_verbose "Patch for brew formula problem with zinit #418"
	ln -s "$(man --path zinit)" "$(brew --prefix)/opt/zinit/doc/zinit.1"
fi
