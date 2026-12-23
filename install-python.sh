#!/usr/bin/env bash
## vi: se noet ts=4 sw=4:
## The above gets the latest bash on Mac or Ubuntu
##
#
## Install Python system-wide using Homebrew
## This installs the system-wide python versions that brew packages depend on
## For per-project python version management, use mise (see install-mise.sh)
##
##
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
# Version managers (pyenv, conda) are DEPRECATED — use mise instead.
# install-pyenv.sh and install-conda.sh have been merged here as stubs.
# To install a specific python version: mise use python@3.12
install_deprecated_version_managers() {
	local mgr="${1:-}"
	case "$mgr" in
	pyenv)
		log_warning "pyenv is deprecated; use: mise use python@VERSION"
		package_install pyenv
		;;
	conda)
		log_warning "conda is deprecated; use: mise use python@VERSION + uv"
		brew_install anaconda
		;;
	*) log_verbose "No deprecated version manager requested" ;;
	esac
}

SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}

VERBOSE="${VERBOSE:-false}"
DEBUGGING="${DEBUGGING:-false}"
ANACONDA="${ANACONDA:-false}"
PIPENV="${PIPENV:-false}"
POETRY="${POETRY:-true}"
UV="${UV:-true}"

NEW_PYTHON="${NEW_PYTHON:-@3.13}"
OLD_PYTHON="${OLD_PYTHON:-@3.12}"
PYTHON_VERSION="${PYTHON_VERSION:-$NEW_PYTHON}"
# PYENV removed - use mise for per-project python version management
OPTIND=1
# which user is the source of secrets
while getopts "hdvaeop:u" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Install system-wide python and related commands and pip packages
			using homebrew or pipx. This is for the system python that brew
			packages depend on. For per-project versions use mise.

			Also installs other virtual environments optionally.

			If you are using mise this will be into the execution, then depending on where the script is running
			it will install the specific shared shim.

			Note that if you install Anaconda, then that python version will mask the Homebrew version
			even if conda is not activated. So you need to manage the conda version at all times.

			usage: $SCRIPTNAME [flags...]
			  -h help
			  -d $(! $DEBUGGING || echo "no ")debugging
			  -v $(! $VERBOSE || echo "not ")verbose
			  -a $(! $ANACONDA || echo "no ")anaconda install
			  -o $(! $POETRY || echo "no ")poetry install
			  -e $(! $PIPENV || echo "no ")pipenv install
			  -u $(! $UV || echo "no ")uv install
			  -p install python version (default: ${PYTHON_VERSION:-$OLD_PYTHON})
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
	a)
		ANACONDA="$($ANACONDA && echo false || echo true)"
		;;
	o)
		POETRY="$($POETRY && echo false || echo true)"
		;;
	e)
		PIPENV="$($PIPENV && echo false || echo true)"
		;;
	p)
		PYTHON_VERSION="$OPTARG"
		;;
	u)
		UV="$($UV && echo false || echo true)"
		;;
	*)
		echo "no -$opt flag" >&2
		;;
	esac
done
# shellcheck disable=SC1091
if [[ -e $SCRIPT_DIR/include.sh ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-util.sh lib-config.sh lib-install.sh
shift $((OPTIND - 1))

# favor the brew packages vs pip
# flake8 and black are replaced by ruff and ruff also does markdownlint so move
# to install-lint
PACKAGE+=(

	mypy       # mypy - python type checking
	postgresql # postgresql - database
	redis
	pipx      # run python cli in venv
	pkgconfig # pkgconfig used by build tools
	# python-argcomplete removed: brew deprecated this formula (policy, not obsolete)
	#                   use pipx install argcomplete instead (see PIPX_PACKAGE below)
	ruff # fast linter replaces flake8, pydocstyle, black
	tox  # tox - python test runner for different versions of python

)

if in_os linux; then
	# needed to build python from source
	APT_PACKAGE+=(
		make
		build-essential
		libssl-dev
		zlib1g-dev
		libbz2-dev
		libreadline-dev
		libsqlite3-dev
		wget
		curl
		llvm
		libncursesw5-dev
		xz-utils
		tk-dev
		libxml2-dev
		libxmlsec1-dev
		libffi-dev
		liblzma-dev
	)

	log_verbose "Linux installs ${APT_PACKAGE[*]}"
	apt_install "${APT_PACKAGE[@]}"
fi

if [[ -v PYTHON_VERSION ]]; then
	log_verbose "will install $PYTHON_VERSION"
	PACKAGE+=("python$PYTHON_VERSION")
fi

if [[ $PYTHON_VERSION =~ @ ]]; then
	log_warning "Installing a python variant $PYTHON_VERSION"
	log_warning "This is keg-only and requires manually linking"
fi

if ! config_mark; then
	config_add <<-EOF
		command -v brew >/dev/null && if ! echo \$PATH | grep -q "python$PYTHON_VERSION/libexec/bin"; then PATH="\$PATH:\$(brew --prefix)/opt/python$PYTHON_VERSION/libexec/bin"; fi
	EOF
fi

if $POETRY; then
	log_verbose "Poetry for per project directory installed"
	PACKAGE+=(poetry)
fi
if $PIPENV; then
	PACKAGE+=(pipenv)
	log_verbose "use pipenv per project directory pipenv install"
fi
if $ANACONDA; then
	log_verbose "use anaconda"
	"$SCRIPT_DIR/install-conda.sh"
fi
if $UV; then
	# uv is owned by mise (install-mise.sh declares uv = "latest"); a second brew copy
	# goes stale behind the mise shim, so upgrade the mise one instead of brew-installing
	log_verbose "use uv (mise-managed)"
	mise upgrade --yes uv || log_warning "mise upgrade uv failed, run 'mise upgrade uv' manually"
	PIPX_PACKAGE+=(poetry_to_uv)
fi

# Note do not quote, want to process each as separate arguments
log_verbose "installing ${PACKAGE[*]}"
# packages are ok globbed
# shellcheck disable=SC2086
package_install "${PACKAGE[@]}"

# Post-install: grant macOS TCC permissions for uv (r-cto-dev157-brew-tcc).
# brew upgrade uv changes the versioned Cellar path, resetting TCC grants.
# uv-tcc-grant.sh grants both the stable keg symlink and the resolved path.
# The launchd WatchPath agent (ai.tne.uv-tcc-grant) re-runs on every upgrade.
if $UV && command -v uv &>/dev/null; then
	bash "$SCRIPT_DIR/uv-tcc-grant.sh" || log_warning "uv-tcc-grant: run manually or grant Terminal Full Disk Access"
fi

for version in "$OLD_PYTHON" "$NEW_PYTHON"; do
	log_verbose "Install other python $version"
	package_install "python$version"
done

# These should only be command line utilities, not packages for python compute
# those packages should be installed in the venv system you are using

# install into user's python default installation
# these are onlyi available only as pip packages, we favor homebrew
#if ! command -v brew; then
#log_verbose "no homebrew so can install these packages but want everywhere so use pipx"
# pipx creates python cli in venv with PATH links so use for real python apps
# which need isolation, favor homebrew first then use pipx, if you wnat
# an installation just in a venv use pip install.
PIPX_PACKAGE+=(

	# autocomplete
	# pydantic - data validation and type checking integrates with mypy
	# pymdown-extensions - Markdown helpers
	# autoimport - add and remove imports
	# pdoc3 - python documentation extraction from comments (deprecated use ruff)
	# nptyping - types fo rnumpy
	# pyyaml # pyyaml - python yaml parser (moved from brew install)
	# pytest # pytest - python test runner
	# pytest-cov
	# pytest-timeout
	# pytest-xdist
	# types-requests ## mypy needs this for checking
	argcomplete # pipx shell tab completion — official method per `pipx completions`
	# register-python-argcomplete is exposed globally via pipx bin dir
	# must run eval "$(register-python-argcomplete pipx)" AFTER compinit in .zshrc

)

log_warning "install-mise.sh should come first so pipx version is defined"
log_verbose "installing ${PIPX_PACKAGE[*]}"
pipx install "${PIPX_PACKAGE[@]}"

# https://pipx.pypa.io/latest/installation/
# pipx make sure it can change global and local paths

# https://pipx.pypa.io/latest/installation/
# pipx make sure it can change global and local paths
# a bug does not work on linux sudos improperly
pipx ensurepath
if in_os mac; then
	sudo pipx ensurepath --global
fi

if [[ $(command -v python) =~ "conda" ]]; then
	log_warning "Anaconda is installed so pip packages will go into conda environment"
	log_warning "And not into the system base environment, usually homebrew"
	log_warning "you must comment out the conda activation lines in .bash_profile and .zshrc"
	log_warning "to change the system or homebrew python environments"
elif [[ $(command -v python) =~ "mise" ]]; then
	log_warning "Running in a mise environment for the script directory"
	log_warning "pip packages will go into the mise python environment"
	log_warning "to install in the system or homebrew python environment you"
	log_warning "should install outside of a mise environment where a .mise.toml file exists"
fi

# should not be set as pipx is preferred
if [[ -n ${PYTHON_PACKAGE[*]} ]]; then
	log_verbose "installing python packages ${PYTHON_PACKAGE[*]} in the base system and upgrade dependencies"
	pip_install --upgrade "${PYTHON_PACKAGE[@]}"
fi

log_verbose "checking profiles"
for profile in "$(config_profile_nonexportable_zsh)" "$(config_profile_nonexportable_bash)"; do
	log_verbose "checking $profile"
	if ! config_mark "$profile"; then
		config_add "$profile" <<-EOF
			# register argcomplete for pipx
			# ~/.local/bin may not be on PATH yet when .bash_profile chains here, so check the tool itself
			_argc="\$(command -v register-python-argcomplete || ls "\$HOME/.local/bin/register-python-argcomplete" 2>/dev/null)"
			if command -v pipx >/dev/null && [[ -n "\$_argc" ]]; then eval "\$("\$_argc" pipx)"; fi
			unset _argc
		EOF
	fi
done

log_verbose "User Site packages are in $(brew --prefix)/lib/python*/site-packages"
