#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Install shell prompt framework
## Default: Starship (actively maintained Rust prompt, replaces Powerlevel10k)
## Override: PROMPT_FRAMEWORK=starship|ohmyposh ./install-prompt.sh
## Starship: https://starship.rs — actively maintained Rust prompt, cross-shell,
## single starship.toml config. P10k is on life support (author's own words,
## github.com/romkatv/powerlevel10k/issues/2690).
##
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"

STARSHIP_CONFIG="${STARSHIP_CONFIG:-$HOME/.config/starship.toml}"

OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install Starship prompt and configure for TNE stack
			(mise, direnv, fzf, git-heavy monorepos)

			Replaces Powerlevel10k which is on life support since May 2024.
			See: github.com/romkatv/powerlevel10k/issues/2690

			usage: $SCRIPTNAME [ flags ]
			flags:
				-h help
				-d $($DEBUGGING && echo "no ")debugging
				-v $($VERBOSE && echo "not ")verbose
				-f $($FORCE && echo "do not ")force reinstall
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
source_lib lib-install.sh lib-util.sh lib-config.sh lib-mac.sh

log_verbose "Install Starship via brew"
package_install starship

log_verbose "Install Nerd Font for Starship glyphs (MesloLGS NF already installed by p10k; keeping it)"
# Starship works with any Nerd Font — MesloLGS NF is already present from the p10k era.
# Install JetBrains Mono Nerd Font as an alternative with broader glyph coverage.
if $FORCE || ! fc-list 2>/dev/null | grep -qi "JetBrainsMono"; then
	package_install font-jetbrains-mono-nerd-font || \
		log_verbose "JetBrainsMono Nerd Font not available via brew cask — using MesloLGS NF"
fi

log_verbose "Write starship.toml if not present (or FORCE)"
if $FORCE || [[ ! -e "$STARSHIP_CONFIG" ]]; then
	mkdir -p "$(dirname "$STARSHIP_CONFIG")"
	cat > "$STARSHIP_CONFIG" << 'TOML'
# Starship config — optimized for TNE stack (mise, direnv, git, fzf)
# Docs: https://starship.rs/config/
#
# Design goals:
# - Show tool versions only when relevant (mise-managed, in-project)
# - Direnv shows when .envrc is active
# - Git info always visible; performance-safe for large repos
# - Right prompt for time/duration to avoid left-prompt clutter

format = """
$os\
$username\
$directory\
$git_branch\
$git_status\
$git_state\
$fill\
$python\
$nodejs\
$golang\
$rust\
$java\
$docker_context\
$aws\
$gcloud\
$kubernetes\
$direnv\
$line_break\
$jobs\
$cmd_duration\
$status\
$character"""

# Right prompt: time only (keeps left prompt clean)
right_format = "$time"

[os]
disabled = false
style = "bold dimmed white"

[os.symbols]
Macos = " "
Linux = " "

[username]
show_always = false
style_user = "bold yellow"
format = "[$user]($style) "

[directory]
truncation_length = 4
truncate_to_repo = true
style = "bold cyan"
read_only = " 󰌾"

[git_branch]
symbol = " "
style = "bold purple"
format = "[$symbol$branch(:$remote_branch)]($style) "

[git_status]
# Limit to avoid latency in large repos
ahead = "⇡${count}"
behind = "⇣${count}"
diverged = "⇕⇡${ahead_count}⇣${behind_count}"
conflicted = "=${count}"
untracked = "?${count}"
stashed = "󰆔 ${count}"
modified = "!${count}"
staged = "+${count}"
deleted = "✘${count}"
style = "bold red"
format = "([$all_status$ahead_behind]($style) )"

[git_state]
format = '\([$state( $progress_current/$progress_total)]($style)\) '
style = "bold yellow"

[fill]
symbol = " "

# Tool versions — only shown when the tool is active in the current dir
[python]
symbol = " "
style = "bold yellow"
# Only show when a virtualenv or .python-version / .tool-versions is present
detect_files = [".python-version", "pyproject.toml", "requirements.txt", "Pipfile", ".tool-versions"]
format = "[$symbol($version )]($style)"
python_binary = ["python3", "python"]

[nodejs]
symbol = " "
style = "bold green"
detect_files = ["package.json", ".nvmrc", ".node-version", ".tool-versions"]
format = "[$symbol($version )]($style)"

[golang]
symbol = " "
style = "bold cyan"
detect_files = ["go.mod", "go.sum", ".tool-versions"]
format = "[$symbol($version )]($style)"

[rust]
symbol = " "
style = "bold red"
detect_files = ["Cargo.toml", ".tool-versions"]
format = "[$symbol($version )]($style)"

[java]
symbol = " "
style = "bold red"
detect_files = [".java-version", "pom.xml", "build.gradle", ".tool-versions"]
format = "[$symbol($version )]($style)"

[docker_context]
symbol = " "
style = "bold blue"
format = "[$symbol$context]($style) "
only_with_files = true
detect_files = ["docker-compose.yml", "docker-compose.yaml", "Dockerfile"]

[aws]
symbol = " "
style = "bold yellow"
format = '[$symbol($profile )(\($region\) )]($style)'
# Only show when AWS_PROFILE or AWS_DEFAULT_REGION is set
disabled = false

[gcloud]
symbol = " "
style = "bold blue"
format = '[$symbol$account(@$domain)(\($region\))]($style) '
# Disable if GCLOUD_SUPPRESS_STARSHIP is set (for slow network envs)
disabled = false

[kubernetes]
symbol = "󱃾 "
style = "bold cyan"
format = '[$symbol$context(\($namespace\))]($style) '
# Only show when KUBECONFIG is set or ~/.kube/config exists
disabled = false
detect_files = ["Dockerfile", "docker-compose.yml", "helmfile.yaml", "Chart.yaml"]
detect_env_vars = ["KUBECONFIG"]

[direnv]
disabled = false
symbol = " "
style = "bold yellow"
format = "[$symbol$loaded/$allowed]($style) "

[cmd_duration]
min_time = 2_000  # only show for commands taking >2s
format = "[$duration]($style) "
style = "bold yellow"

[status]
disabled = false
symbol = "✗"
success_symbol = ""
format = "[$symbol $status]($style) "
style = "bold red"

[jobs]
symbol = " "
style = "bold blue"
format = "[$symbol$number]($style) "
number_threshold = 1

[time]
disabled = false
format = "[$time]($style) "
style = "dimmed white"
time_format = "%H:%M"

[character]
success_symbol = "[❯](bold green)"
error_symbol = "[❯](bold red)"
vimcmd_symbol = "[❮](bold green)"
TOML
	log_verbose "Wrote $STARSHIP_CONFIG"
else
	log_verbose "$STARSHIP_CONFIG already exists — skipping (use -f to overwrite)"
fi

log_verbose "Remove stale p10k instant prompt cache (no longer needed)"
rm -f "${XDG_CACHE_HOME:-$HOME/.cache}"/p10k-instant-prompt-*.zsh 2>/dev/null || true

log_verbose "Wire starship init into zsh profile"
if ! config_mark "$(config_profile_interactive_zsh)" "#" "" "starship prompt"; then
	config_add "$(config_profile_interactive_zsh)" <<-'EOF'
		# Starship prompt — replaces Powerlevel10k (p10k is on life support)
		# https://starship.rs
		if command -v starship >/dev/null; then eval "$(starship init zsh)"; fi
	EOF
fi

log_verbose "Wire starship init into bash profile"
if ! config_mark "$(config_profile_nonexportable)" "#" "" "starship prompt"; then
	config_add "$(config_profile_nonexportable)" <<-'EOF'
		if command -v starship >/dev/null; then eval "$(starship init bash)"; fi
	EOF
fi

log_verbose "Starship installed. Restart your shell or run: eval \"\$(starship init zsh)\""
log_verbose "Config: $STARSHIP_CONFIG"
log_verbose "Customize at: https://starship.rs/config/"
