#!/usr/bin/env bash
#
# neovim inpsired by python specific fixes
# https://www.vimfromscratch.com/articles/vim-for-python/
# https://hanspinckaers.com/posts/2020/01/vim-python-ide/
#
set -u && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
export SCRIPTNAME
trap 'exit $?' ERR
SCRIPT_DIR=${SCRIPT_DIR:-"$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"}

# Pass the force flag down
FORCE="${FORCE:-false}"
FLAGS="${FLAGS:-""}"
ALIAS="${ALIAS:-true}"
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"

LAZYVIM="${LAZYVIM:-true}"
# change this to your own fork if you want to keep updates going
# of create your own tracking branch
LAZYVIM_REPO="${LAZYVIM_REPO:-https://github.com/LazyVim/starter}"
# another vim variant
LUNARVIM="${LUNARVIM:-false}"

NVIM_CONFIG="${NVIM_CONFIG:-"$HOME/.config/nvim"}"

OPTIND=1
while getopts "hdvfalu" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install neovim with all the plugins
			      Install lazyvim and lunarvim as alternative

			flags:
			      -h help
			  -d $($DEBUGGING || echo "no ")debugging
			  -v $($VERBOSE || echo "not ")verbose
			  -f $($FORCE || echo "no ")force install
			  -a $($ALIAS || echo "no ")set alias as vi
			        -l $($LAZYVIM || echo "no ")lazyvim install
			        -u $($LUNARVIM || echo "no ")lunarvim install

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
	f)
		FORCE="$($FORCE && echo false || echo true)"
		FLAGS+=" -f "
		;;
	a)
		ALIAS="$($ALIAS && echo false || echo true)"
		;;
	l)
		LAZYVIM="$($LAZYVIM && echo false || echo true)"
		;;
	u)
		LUNARVIM="$($LUNARVIM && echo false || echo true)"
		;;
	*)
		echo "no flag $opt"
		;;
	esac
done
# https://github.com/hadolint/hadolint/issues/343
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-util.sh lib-config.sh

PACKAGE+=(
	# black             # python code formatter use ruff instead
	# for none-ls which pretends it is null-ls in :checkhealth
	# it let's non-LSP tools brdge in LSP to use telescope and trouble
	# vimtex for Latex in LazyVim
	# biber  # LaTeX bibliography backend, not needed
	fd  # better find used by LazyVim
	fzf # fuzzy finder used by LazyVim picker
	git
	jq                # JSON processor used to inject lazyvim.json extras
	hadolint          # Dockerfile linter
	lazygit           # git in nvim
	luarocks          # lua package manager
	node              # node provider for neovim LSP servers via Mason
	lynx              # web browser used by copilot-chat
	markdownlint-cli2 # latest markdown linter
	neovim            # used by LazyVim
	prettier          # code formatter
	rg                # ripgrep searching
	shfmt             # bash formatter
	stylua            # lua formatter
)

package_install "${PACKAGE[@]}"

log_verbose "neovim python provider (pynvim) is deprecated, most LazyVim plugins are Lua"
log_verbose "if you need it: uv tool install pynvim"
log_verbose "ruff-lsp is deprecated, ruff has built-in LSP since v0.5.3"

# node provider for neovim (rarely needed with modern Lua plugins)
log_verbose "install neovim node provider"
if command -v npm >/dev/null; then
	npm install -g neovim 2>/dev/null || log_warning "npm install neovim failed"
fi

log_verbose "tiktoken for copilot-chat neovim plugin"
luarocks install tiktoken_core 2>/dev/null || log_warning "luarocks tiktoken_core failed"

# log_verbose "latexmk for LazyVim vimtex"
# if ! command -v latexmk >/dev/null; then
#	"$SCRIPT_DIR/install-latex.sh" || log_warning "install-latex.sh failed, run it manually for vimtex support"
# fi

# log_verbose "install IDE tools done by install.sh"
# "$SCRIPT_DIR/install-lint.sh"

log_verbose "ALIAS set: $ALIAS"
if $ALIAS; then
	# Pure env exports (VISUAL, EDITOR) — migrated to config_profile_no_script per r-cto-dev145.
	if ! config_mark "$(config_profile_no_script)"; then
		log_verbose "adding VISUAL=nvim to ~/.profile"
		config_add "$(config_profile_no_script)" <<-EOF
			export VISUAL="$(brew --prefix)/bin/nvim"
			export EDITOR="\$VISUAL"
		EOF
		config_profile_no_script_wire_login
	fi

	# log_verbose "create vi as alias for nvim and set git to use it"
	# use a null string because this will get the default shell
	# put into .zshrc even though it could go into .zprofile
	# since these are just paths
	#	for PROFILE in "" "$(config_profile_nonexportable_zsh)"; do
	#		log_verbose "Adding config to ${PROFIlE:-default}"
	#		# shellcheck disable=SC2086
	#		if ! config_mark $PROFILE; then
	#			# shellcheck disable=SC2086
	#			config_add $PROFILE <<-'EOF'
	#				if command -v nvim >/dev/null; then
	#					VISUAL="$(command -v nvim)"
	#					export VISUAL
	#					export EDITOR="$VISUAL"
	#				fi
	#			EOF
	#		fi
	#	done
	# alias should go into the .bashrc and .zshrc for interactive shell
	for SHELL_PROFILE in "$(config_profile_nonexportable_bash)" "$(config_profile_nonexportable_zsh)"; do
		log_verbose "Add alias to the interactive shell to $SHELL_PROFILE"
		if ! config_mark "$SHELL_PROFILE"; then
			config_add "$SHELL_PROFILE" <<-EOF
				if command -v nvim >/dev/null; then alias vi=nvim; fi
			EOF
		fi
	done
fi
git config --global core.editor "nvim"

# lunarvim runs as lvim and is a separate configuration
if $LUNARVIM; then
	log_verbose "Install LunarVim, the full IDE variant as lvim"
	LV_BRANCH='release-1.4/neovim-0.9' bash <(curl -s https://raw.githubusercontent.com/LunarVim/LunarVim/release-1.4/neovim-0.9/utils/installer/install.sh)
fi

# if [[ -e $NVIM_CONFIG ]] && ! $FORCE; then
#	log_exit "$NVIM_CONFIG exists use -f to overwrite"
# fi

# https://wiki.archlinux.org/index.php/Neovim
# you cannot use a tilde here readlink does not like it in lib-config
log_verbose "checking $NVIM_CONFIG"
mkdir -p "$NVIM_CONFIG"

log_verbose "Checking for LAZYVIM: $LAZYVIM"
if $LAZYVIM; then
	log_verbose "Install lazyvim as a repo in $NVIM_CONFIG"
	log_verbose "Remove $NVIM_CONFIG/.git if you do not want updates from $LAZYVIM_REPO"

	# https://github.com/LazyVim/starter/tree/main/lua/config
	log_verbose "YOu can use chezmoi to get the installation which is recommended"
	log_verbose " But you need just two files init.lua and lazy.lua will install if not present"
	log_verbose "Best to copy them from LazyVim/starter but this is a startup copy"
	mkdir -p "$HOME/.config/nvim/config"
	mkdir -p "$HOME/.config/nvim/plugins"
	if ! config_mark "$HOME/.config/nvim/init.lua" "--"; then
		config_add "$HOME/.config/nvim/init.lua" <<-EOF
			      require("config.lazy")
		EOF
	fi
	# Inject LazyVim extras into lazyvim.json so :LazyExtras picks them up.
	# Stale/broken extras (codeium, supermaven, avante built-in) are intentionally omitted.
	LAZYVIM_JSON="$HOME/.config/nvim/lazyvim.json"
	LAZYVIM_EXTRAS=(
		"lazyvim.plugins.extras.ai.copilot"
		"lazyvim.plugins.extras.ai.copilot-chat"
	)
	if ! config_mark "$LAZYVIM_JSON"; then
		for extra in "${LAZYVIM_EXTRAS[@]}"; do
			log_verbose "Adding lazyvim extra: $extra"
			config_add_json "$LAZYVIM_JSON" .extras "$extra"
		done
	fi

	if ! config_mark "$HOME/.config/nvim/lua/config/lazy.lua" "--"; then
		config_add "$HOME/.config/nvim/lua/config/lazy.lua" <<-EOF
			local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
			if not (vim.uv or vim.loop).fs_stat(lazypath) then
			  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
			  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
			  if vim.v.shell_error ~= 0 then
			    vim.api.nvim_echo({
			      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
			      { out, "WarningMsg" },
			      { "\nPress any key to exit..." },
			    }, true, {})
			    vim.fn.getchar()
			    os.exit(1)
			  end
			end
			vim.opt.rtp:prepend(lazypath)

			require("lazy").setup({
			  spec = {
			    -- add LazyVim and import its plugins
			    { "LazyVim/LazyVim", import = "lazyvim.plugins" },
			    -- import/override with your plugins
			    { import = "plugins" },
			  },
			  defaults = {
			    -- By default, only LazyVim plugins will be lazy-loaded. Your custom plugins will load during startup.
			    -- If you know what you're doing, you can set this to $(true) to have all your custom plugins lazy-loaded by default.
			    lazy = false,
			    -- It's recommended to leave version=false for now, since a lot the plugin that support versioning,
			    -- have outdated releases, which may break your Neovim install.
			    version = false, -- always use the latest git commit
			    -- version = "*", -- try installing the latest stable version for plugins that support semver
			  },
			  install = { colorscheme = { "tokyonight", "habamax" } },
			  checker = {
			    enabled = true, -- check for plugin updates periodically
			    notify = false, -- notify on update
			  }, -- automatically check for plugin updates
			  performance = {
			    rtp = {
			      -- disable some rtp plugins
			      disabled_plugins = {
			        "gzip",
			        -- "matchit",
			        -- "matchparen",
			        -- "netrwPlugin",
			        "tarPlugin",
			        "tohtml",
			        "tutor",
			        "zipPlugin",
			      },
			    },
			  },
			})
		EOF
	fi
else
	# https://www.linode.com/docs/tools-reference/tools/how-to-install-neovim-and-plugins-with-vim-plug/
	# https://www.reddit.com/r/neovim/comments/3z6c2i/how_does_one_install_vimplug_for_neovim/
	# we actually just source .vimrc and expect install-vim.sh to be nvim
	# compatible
	NVIM_INIT="${NVIM_INIT:-"$NVIM_CONFIG/init.vim"}"
	log_verbose "creating $NVIM_INIT to point to .vimrc"
	if ! config_mark "$NVIM_INIT" '"'; then
		log_verbose "creating $NVIM_INIT"
		config_add "$NVIM_INIT" <<-'EOF'
			      " check for vim-plug install if needed
			      " https://github.com/junegunn/vim-plug/issues/739
			      let data_dir = has('nvim') ? stdpath('data') . '/site' : '~/.vim'

					        set runtimepath^=~/.vim runtimepath+=~/.vim/after
					        let &packpath = &runtimepath
					        source ~/.vimrc

		EOF
	fi
fi
