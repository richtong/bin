#!/usr/bin/env bash
##
## Install Git Tools
## https://news.ycombinator.com/item?id=9091691 for linux gui
## https://news.ycombinator.com/item?id=8441388 for cli
## https://www.npmjs.com/package/onepass-cli for npm package
##
##@author Rich Tong
##@returns 0 on success
#
# To enable compatibility with bashdb instead of set -e
# https://marketplace.visualstudio.com/items?itemName=rogalmic.bash-debug
# use the trap on ERR
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
# this replace set -e by running exit on any error use for bashdb
trap 'exit $?' ERR
OPTIND=1
GIT_USERNAME="${GIT_USERNAME:-"${USER^}"}"
# Set GIT_EMAIL in your .envrc (a GitHub noreply address avoids a public email).
GIT_EMAIL="${GIT_EMAIL:-$(git config --global user.email 2>/dev/null || true)}"
export FLAGS="${FLAGS:-""}"
while getopts "hdvu:e:f" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Installs Github Tools
			    usage: $SCRIPTNAME [ flags ]
			    flags: -h help
				   -d $(! $DEBUGGING || echo "no ")debugging
				   -v $(! $VERBOSE || echo "not ")verbose
				   -u pretty git user name for git log (default $GIT_USERNAME )
				   -e git email (default $GIT_EMAIL)
				   -f blow away the .git defaults with these (default: $FORCE)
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
	u)
		GIT_USERNAME="$OPTARG"
		;;
	e)
		GIT_EMAIL="$OPTARG"
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		;;
	*)
		echo "no -$opt" >&2
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-git.sh lib-mac.sh lib-install.sh lib-util.sh \
	lib-version-compare.sh lib-config.sh

# the caret converts to title case
# https://stackoverflow.com/questions/11392189/converting-string-from-uppercase-to-lowercase-in-bash
# needs special handling for windows
# https://stackoverflow.com/questions/10418975/how-to-change-line-ending-settings
# https://stackoverflow.com/questions/11514075/what-is-the-difference-between-an-annotated-and-unannotated-tag
# https://stackoverflow.com/questions/5195859/how-do-you-push-a-tag-to-a-remote-repository-using-git
declare -A VAR+=(
	[push.followTags]="true"
	[user.email]="${GIT_EMAIL,,}"
	[user.name]="${GIT_USERNAME^}"
	[core.autocrlf]="$(in_os windows && echo true || echo input)"
	[init.defaultBranch]="main"
	[push.followTags]="true"
	[commit.verbose]="true"
	[ff.only]="only"
	[rebase.autoStash]="true"
	[checkout.defaultRemote]="origin"
	[log.date]="relative"
)
# Git is changing its default and this gets rid of warning messages
# There is no simple in git 1.7
if vergte "$(git version | cut -f3 -d' ')" 1.8; then
	log_verbose "git > 1.8 do simple push default"
	VAR+=(
		[push.default]="simple"
	)
fi

for FLAG in "${!VAR[@]}"; do
	log_verbose "checking if $FORCE or gitconfig --global $FLAG exists if not"
	if $FORCE || ! git config --global "$FLAG" >/dev/null; then
		log_verbose "git config --global $FLAG ${VAR[$FLAG]}"
		git config --global "$FLAG" "${VAR[$FLAG]}"
	fi
done

log_verbose "in the newest version of git specify fast forward only so you do not get accidental merges"
if [[ ! $(git config --global pull.ff) =~ only ]]; then
	git config pull.ff only
fi

# https://stackoverflow.com/questions/74486167/git-clone-recurse-submodules-throws-error-on-macos-transmission-type-file-n
# git submodules now failing with transmission type 'file' not allowed
# https://git-scm.com/book/en/v2/Git-Internals-Transfer-Protocols
# https://git-scm.com/book/en/v2/Git-Internals-Git-Objects
# https://bugs.launchpad.net/ubuntu/+source/git/+bug/1993586
# https://github.blog/2022-10-18-git-security-vulnerabilities-announcead/#cve-2022-39253
# this closes a security hole where a symlink in .git/objects causes a clone to
# copy that data
log_verbose "Allowing --recurse-submodules so make sure that all modules are trusted"
if [[ ! $(git config --global protocol.file.allow) =~ always ]]; then
	git config --global protocol.file.allow always
fi

# Rewrite HTTPS github.com clones to SSH so tools like brew that hardcode HTTPS
# (e.g. brew install --HEAD formulas) work with SSH key auth and no credentials.
# This is the canonical fix for "Device not configured" on private repo clones.
if [[ -z "$(git config --global url."git@github.com:".insteadOf)" ]]; then
	git config --global url."git@github.com:".insteadOf "https://github.com/"
fi

# https://git-scm.com/docs/git-config show summary of submodules
# the number of commits to show -1 means all of them
# this is very slow so remove for now particularly for WSL to Windows
#git config --global status.submodulesummary 2
# use lfs for now, s3 for very large files

# need for convenience with git and used in workflows so get used to it
# https://github.com/github/hub
# https://github.blog/2021-03-04-4-things-you-didnt-know-you-could-do-with-github-actions/
# Git hub

log_verbose "do not installed hub the completions inferior with git and it is deprecated"
PACKAGE+=(

	# act  # do not use does local run og fithub workflows
	# feat(install-1password)!: add feature or breaking change vs. fix:
	# hub : deprecated and breaks git completions so do not use
	gh              # gh : official github cli
	git-filter-repo # easy command with --invert-paths to remove from history
	gitlint         # gitlint - linting git commits
	lazygit         # lazygit - git character full screen interface
	nbdime          # nbdime: jupyter notebook diff and merge
	pre-commit      # pre-commit checks
	# pyyaml  # I forgot why we need this disabled 10-24

)

# meld is ugly compared with the default
# https://stackoverflow.com/questions/43317697/setting-up-and-using-meld-as-your-git-difftool-and-mergetool-on-a-mac
# PACKAGE+=" meld "

# shellcheck disable=SC2086
package_install "${PACKAGE[@]}"

# nbdime pyyaml virtualenv no long key only on ubuntu anyway
#if ! in_os mac; then
#	log_verbose "brew link virtualenv, pyyaml as they are keg-only"
# virtualenv used by pre-commit
#	brew link nbdime pyyaml virtualenv
#fi

pipx_install "${PYTHON_PACKAGE[@]}"

log_verbose "check if gh is authenticated"
if ! gh auth status 2>/dev/null | grep "Logged in" >/dev/null; then
	# We deliberately pass --git-protocol https here even though we want git
	# to use SSH. Reason: --git-protocol ssh triggers an interactive
	# "Generate a new SSH key to add to your GitHub account? (Y/n)" prompt
	# that has no flag to suppress. With --git-protocol https that prompt
	# is skipped entirely. We then flip gh's stored git_protocol to ssh
	# *after* auth so any subsequent `gh repo clone` writes git@ remotes
	# and git pushes through the 1Password SSH agent.
	# workflow scope lets gh edit .github/workflows files.
	log_verbose "gh auth login --web --git-protocol https --scopes workflow"
	gh auth login --web --git-protocol https --scopes workflow
	# Flip gh's stored protocol AFTER auth completes. The flip is what we
	# actually want for day-to-day use; https was only the value passed
	# during `gh auth login` to dodge the unsuppressable SSH-key prompt.
	#
	# Effect of git_protocol=ssh: `gh repo clone foo/bar` writes a
	# git@github.com:foo/bar.git remote (not https://...), so subsequent
	# `git fetch/pull/push` authenticate via the 1Password SSH agent
	# (IdentityAgent line in ~/.ssh/config) instead of via gh's HTTPS
	# credential helper. This keeps secrets in 1Password and out of any
	# credential store on disk.
	#
	# Existing repos with https://github.com/... remotes are unaffected —
	# they'll still use gh as a credential helper. Only newly-created
	# remotes follow the flipped protocol.
	log_verbose "switching gh's stored git_protocol to ssh (see comment above)"
	gh config set git_protocol ssh
fi
log_verbose "gh authenticated; git uses 1Password SSH agent for github.com"

# GH_ORG: default GitHub org for forks, new repos, and submodules.
# Set in ~/ws/git/src/.envrc; read by SessionStart hook and skills.
GH_ORG="${GH_ORG:-tne-ai}"
# Pure env export (GH_ORG) — migrated to config_profile_no_script per r-cto-dev145.
if ! config_mark "$(config_profile_no_script)" "# " "" "GH_ORG"; then
	config_add "$(config_profile_no_script)" <<-EOF
		# GitHub org — default for forks and new repos (override in .envrc)
		export GH_ORG="${GH_ORG}"
	EOF
	config_profile_no_script_wire_login
fi
log_verbose "GH_ORG=$GH_ORG"

# Second account: GH_USER (default: tne-ops) -- approver for repos with branch protection.
# Self-approval blocked by GitHub; cto-dev11-squash-merge reads GH_USER from env.
# Set GH_USER in ~/ws/git/src/.envrc to change the approver account.
# Per r-cto-dev126 Principle VII: pick the option that automates future instances.
GH_APPROVER="${GH_APPROVER:-tne-ops}"
if ! gh auth status 2>/dev/null | grep "$GH_APPROVER" >/dev/null; then
	log_verbose "Setting up $GH_APPROVER as secondary gh account for PR approvals"
	echo ""
	echo "==> Second GitHub account setup ($GH_APPROVER)"
	echo "    $GH_APPROVER approves PRs on repos where self-approval is blocked."
	echo "    GH_USER is set in ~/ws/git/src/.envrc -- override there to change."
	echo "    Log in as $GH_APPROVER when the browser opens. Skip with Ctrl-C if not available."
	echo ""
	gh auth login --hostname github.com --git-protocol ssh --scopes workflow ||
		log_warning "$GH_APPROVER login skipped -- run: gh auth login --hostname github.com to add later"
fi

# https://dev.to/softprops/digitally-unmastered-the-github-cli-edition-1cc4
# make it easy to set default-branch disable check as gh will interpret later
# shellcheck disable=SC2016
# deprecated
#gh alias set default-branch \
#	'api -X PATCH repos:/:owner/:repo --raw-field default_branch=$1'
#	deprecated
#gh default-branch main
# https://stackoverflow.com/questions/74960450/change-default-branch-via-cli
# gh repo edit --default-branch main

# https://github.com/topics/gh-extension
# gh-dash - dashboard
# gh-poi - safely delete local branches
# gh-markdown-preview - markdown preview of README.md
# gh-f - fuzzy finder inside repos
# gh-cp - copy files from remote repo without cloning
GH_EXTENSION+=(
	dlvhdr/gh-dash
	seachicken/gh-poi
	yusukebe/gh-markdown-preview
	gennaro-tedesco/gh-f
	mislav/gh-cp
)

for extension in "${GH_EXTENSION[@]}"; do
	log_verbose "Install gh extension $extension"
	gh extension install "$extension"
done

# https://www.blacksmith.sh — 2x faster GitHub Actions runners, 3000 free min/mo
# Set RUNNER_LABEL org variable so all private repo workflows using
# ${{ vars.RUNNER_LABEL }} automatically get Blacksmith runners.
# Requires org admin rights. Falls back with a warning if not available.
ORG="${ORG:-tne-ai}"
BLACKSMITH_RUNNER="${BLACKSMITH_RUNNER:-blacksmith-4vcpu-ubuntu-2404}"
log_verbose "Setting GitHub Actions RUNNER_LABEL=$BLACKSMITH_RUNNER for org $ORG"
if gh variable set RUNNER_LABEL \
	--org "$ORG" \
	--body "$BLACKSMITH_RUNNER" 2>/dev/null; then
	log_verbose "RUNNER_LABEL set: org $ORG will use $BLACKSMITH_RUNNER for private repo workflows"
else
	log_warning "Could not set RUNNER_LABEL for org $ORG (need org admin rights)"
	log_warning "Set manually: gh variable set RUNNER_LABEL --org $ORG --body $BLACKSMITH_RUNNER"
	log_warning "Or via: https://github.com/organizations/$ORG/settings/variables/actions"
fi

# Branch protection for ObjectSkills repos — idempotent, repo-scoped.
# Ensures the GitHub UI Merge button is blocked on tne-plugins and any other
# repos that adopt the ObjectSkills workflow. All merges must flow through
# /tne:cto-dev11-squash-merge, which stamps plugin.json, syncs graphs, and
# fast-forwards the marketplace clone before merging.
#
# Required status checks applied to main:
#   require-pr / check        — blocks direct pushes (existing)
#   require-tool-merge / check — blocks GitHub UI merge button (new)
#
# How it works:
#   cto-dev11-squash-merge labels the PR "merged-via-tool" before gh pr merge.
#   The require-tool-merge workflow checks for that label. Without it the
#   GitHub UI Merge button fails the required check and is blocked.
#
# Repos: space-separated list of org/repo slugs to protect.
OBJECTSKILLS_REPOS="${OBJECTSKILLS_REPOS:-tne-ai/tne-plugins}"
REQUIRED_CHECKS=(
	"require-pr / check"
	"require-tool-merge / check"
)

for repo_slug in $OBJECTSKILLS_REPOS; do
	log_verbose "Applying branch protection to $repo_slug main"
	CHECK_ARGS=()
	for check in "${REQUIRED_CHECKS[@]}"; do
		CHECK_ARGS+=(--field "checks[][context]=$check")
	done
	if gh api "repos/$repo_slug/branches/main/protection/required_status_checks" \
		--method PATCH \
		--field strict=true \
		"${CHECK_ARGS[@]}" \
		--silent 2>/dev/null; then
		log_verbose "Branch protection set: $repo_slug main requires ${REQUIRED_CHECKS[*]}"
	else
		log_warning "Could not set branch protection on $repo_slug (need repo admin rights)"
		log_warning "Set manually: gh api repos/$repo_slug/branches/main/protection/required_status_checks --method PATCH --field strict=true --field 'checks[][context]=require-pr / check' --field 'checks[][context]=require-tool-merge / check'"
	fi
done
# gh completion now handled by homebrew
# https://cli.github.com/manual/gh_completion
# eval "$(gh completion -s bash)"
# for old gh completion has bug where cannot source direction so create a file
#gh completion --shell bash >"$SCRIPT_DIR/gh-completion-bash.sh"
#if ! config_mark; then
#config_add <<-EOF
#source $$(gh completion --shell bash)
#Note this generates an error with an incorrect line at the end
#source "$SCRIPT_DIR/gh-completion-bash.sh"
#EOF
#fi

# do not like meld that much
# https://stackoverflow.com/questions/43317697/setting-up-and-using-meld-as-your-git-difftool-and-mergetool-on-a-mac
# git config --global merge.tool meld
# git config --global diff.guitool meld
# log_verbose "to use a graphical tool use for merges use git mergetool and for"
# log_verbose "diffs then use git difftool"
# https://medium.com/usevim/git-and-vimdiff-a762d72ced86

# https://github.blog/2020-07-27-highlights-from-git-2-28/#introducing-init-defaultbranch
log_verbose "install vimdiff can edit all files with vi $(git diff --name-only)"
git config --global diff.tool vimdiff
git config --global merge.tool vimdiff
# no prompting for next file
git config --global difftool.prompt false

log_verbose "main is now the default branch for all new repos"
git config --global init.defaultBranch main

# https://nbdime.readthedocs.io/en/latest/
# https://nbdime.readthedocs.io/en/latest/vcs.html
# nbdime config-git --enable --system
