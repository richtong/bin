# Infrastructure Binary Utility commands

[English](README.md) | [日本語](README-JP.md) | [中文](README-ZH.md) | [Español](README-ES.md)

This repository contains a collection of convenience scripts for installing and
managing development environments.

## Overview

These scripts are primarily designed for macOS and Linux (Ubuntu) and assist in
setting up various tools, applications, and system configurations. They are
intended to be experimental and are actively developed.

## Adding or Modifying Utilities

When adding a new install script or deciding which existing script to modify,
use **TNE Compass** (Claude Code with the TNE plugin) to run the
`p-cto-eco1-add-feature` process. This ensures the decision is documented,
the right script is chosen, and the rationale is captured in `TNE-CONTEXT/`
for future review.

Key decisions on which utilities to include and why are recorded in
`TNE-CONTEXT/cto/` so they can be reviewed, audited, and revisited.

## Documentation

For detailed information on every script, including its purpose, usage, and
parameters, please refer to the comprehensive guide:

**[>> Script and Tool Documentation (PROMPT.md)](PROMPT.md)**

## Quickstart

Most installation scripts can be found and run from this `bin` directory. To
find a specific installer, you can `grep` for it:

```bash
bash grep -i "docker" install-*.sh `
```

The primary installation script is `install.sh`, which handles core setup, while
`pre-install.sh` bootstraps essential tools like Homebrew.

## Shell Profile Chain

`pre-install.sh` scaffolds a profile chain so that PATH and environment variables
are available in **every** bash context — login shells, non-login subshells,
pipenv, Claude Code, and scripted `bash -i` invocations.

### The problem

On macOS, Terminal.app and iTerm2 open **login shells**, which read `~/.bash_profile`.
Since `~/.bash_profile` exists, `~/.profile` is **never** read directly — only via
an explicit `source ~/.profile` inside `.bash_profile`. Non-login shells (subshells,
pipenv, Claude Code) skip `.bash_profile` entirely and only read `~/.bashrc`, so
PATH entries in `~/.profile` (e.g. `~/.local/bin` for pipx tools) are missing.

Linux terminal emulators that open login shells have the same gap for non-login subshells.

### The fix — `_PROFILE_SOURCED` guard

`pre-install.sh` scaffolds all five profile files with this chain:

```text
Login shell (Terminal, iTerm2, ssh):
  .bash_profile → .profile (export _PROFILE_SOURCED=1, PATH setup) → .bashrc
  .bashrc sees _PROFILE_SOURCED set → skips re-sourcing .profile

Non-login shell (subshell, pipenv, Claude Code):
  .bashrc → _PROFILE_SOURCED unset → sources .profile
  .profile sets _PROFILE_SOURCED=1, PATH → sources .bashrc
  .bashrc sees _PROFILE_SOURCED set → skips (no infinite loop)
```

The guard variable prevents the infinite recursion that would otherwise occur
because `.profile` sources `.bashrc` which would re-source `.profile`.

### File roles

| File            | Role                                                                                                                                      |
| --------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `.profile`      | PATH and exported env vars. POSIX `sh` syntax only. Sets `_PROFILE_SOURCED=1`. Sources `.bashrc` when running under bash.                 |
| `.bash_profile` | Sources `.profile`. Nearly empty — exists only for macOS login shell lookup. Do not put config here; pipenv subshells skip it.            |
| `.bashrc`       | Aliases, functions, completions, history. Sources `.profile` via guard if not already sourced. Guard interactives with `[[ $- == *i* ]]`. |
| `.zprofile`     | Sources `.profile` for zsh login shells.                                                                                                  |
| `.zshrc`        | All zsh config. Always sourced by zsh (login and non-login), so no guard needed.                                                          |

See [`lib/lib-config.sh`](../lib/lib-config.sh) for the full explanation and
`pre-install.sh` for the scaffold implementation.

## Environment Management

- **Version Management:** `asdf` is used to manage tool versions (Node, Python,
  etc.) via `.tool-versions` files.
- **Directory-level Environments:** `direnv` is recommended for managing
  environment variables on a per-directory basis using `.envrc` files. This is
  ideal for loading secrets from 1Password or activating Python virtual
  environments.

## Package Customization

Install scripts use the `+=` append operator for package arrays (`PACKAGE`,
`PYTHON_PACKAGE`, `NODE_PACKAGE`, etc.). This means you can inject additional
packages by setting the array before running a script:

```bash
# Install markdown tools plus an extra brew package
PACKAGE=(my-extra-tool) ./install-markdown.sh

# Add extra Python packages alongside the script defaults
PYTHON_PACKAGE=(my-py-tool) ./install-markdown.sh
```

The script's own packages are appended to whatever you provide, so both your
extras and the script defaults get installed in a single run.

## Secrets Management

It is strongly recommended to avoid storing secrets "at rest." This repository
includes an opinionated framework using Veracrypt and `stow` for managing
encrypted secrets. See [`install-secrets.sh`](./install-secrets.sh) and the
documentation in [`PROMPT.md`](./PROMPT.md) for more details.

### `add-groups.sh`

Adds groups and users from a local file; detects and fixes UID/GID mismatches.
Experimental — longer-term goal is to connect to AWS IAM.

### `add-user.sh`

Adds a new user to the local machine, configuring their UID, groups, password,
and SSH keys.

### `change-string.sh`

A utility to perform a global search and replace for a string in one or more
files.

### `change-user.sh`

Changes the UID and GID of a user to match the values specified in a user file.

### `checkaws.py`

A Python script to check for and validate AWS credentials in the environment.

### `ccr-code`

Shim script so `claude-squad` can invoke `ccr code` as a single command.
Proxies Claude Code through `claude-code-router` to alternative models
(GLM-5, Qwen, DeepSeek, etc.). Usage: `claude-squad -p ccr-code --autoyes`.

### `claude.sh`

Launches Claude Code with configurable providers (Anthropic, Bedrock, Vertex).
Wraps the `claude` CLI to select the backend via environment variables.

### `claude-clean.sh`

Cleans up orphaned Claude Code processes (leaked node, bash, and zombie
processes). Without flags, only kills orphans and zombies. Use `-f` to force
kill all Claude-related processes, `-n` for a dry run, and `-9` for SIGKILL.

### `clean-ssh-keys.sh`

Cleans SSH keys: removes them from `ssh-add`, deletes `.ssh` files, and
archives them for safe-keeping.

### `cleanup-brew.sh`

A script for cleaning up Homebrew packages on macOS.

### `conda-activate.sh`

A simple script to activate the `restart` conda environment.

### `create-agents-authorized-keys.sh`

Aggregates user public keys to grant access to agent accounts.

### `create-prebuild-private.sh`

(Linux) Creates an encrypted directory for pre-build secrets.

### `create-private-prebuild.sh`

(macOS) Creates an encrypted disk image for pre-build scripts.

### `create-cloud.sh`

Runs the cloud self-host installation using environment variables to avoid
exposing secrets in shell history or `ps` output.

### `create-ml-aws.sh`

Creates a machine learning instance on Amazon AWS and moves secrets to a USB
key or Dropbox.

### `create-ml-fusion.sh`

Creates a machine learning instance with VMware Fusion and moves secrets to a
USB key or Dropbox.

### `create-prebuild-usb.sh`

Copies prebuild source files and encrypted secrets onto a USB key for
bootstrapping new machines.

### `create-react-app-in-docker.sh`

Creates a basic React application scaffold inside a Docker container.

### `create-ssl-request.sh`

Generates a self-signed SSL certificate request for self-hosted services.

### `delete-google-user.sh`

Deletes a Google Workspace user and archives their data.

### `disk-info.sh`

Displays detailed information about connected storage devices.

### `disk-wipe.sh`

Securely wipes a disk, including metadata left by RAID, LVM, or Device Mapper.
**Use with extreme caution.**

### `dns-flush.sh`

Flushes the DNS cache of old names on macOS and Linux.

### `docker-list-tags.sh`

Lists all tags for a Docker image on a public registry.

### `docker-machine-create.sh`

Creates a Docker Swarm on a series of hosts.

### `dotfiles-backup.sh`

Backs up existing dotfiles before linking from a repository.

### `dotfiles-stow.sh`

Installs dotfiles by symlinking them with GNU stow, using layered packages
(os.major.minor) for per-platform overrides.

### `dotfiles-to-repo.sh`

Moves dotfiles into a `stow`-managed repository.

### `download-acml.sh`

Downloads the AMD Core Math Library (ACML).

### `exif-copy.sh`

Copies EXIF metadata between image files.

### `find-broken-symlinks.sh`

Finds and lists broken symbolic links.

### `fix-ssh-permissions.sh`

Corrects file permissions for SSH keys and other sensitive directories.

### `gcloud-create.sh`

Sets up a Google Cloud Platform project for Terraform.

### `gcloud-serviceaccount-create.sh`

Creates a Google Cloud service account.

### `get-ip.sh`

Gets the IP address of a host.

### `git-ls-large.sh`

Lists large files in a git repository.

### `git-merge-repos.sh`

Merges one git repository into another.

### `git-set-default-branch.sh`

Changes the default branch of a GitHub repository.

### `git-submodule-rm.sh`

Deletes a git submodule.

### Git Submodule Workflow Scripts

These scripts manage submodules in a mono-repo with forked upstream repos. They
share common flags and are designed to call each other, following the Unix
philosophy of composable tools.

> **Renamed:** Scripts were renamed for clarity in March 2026. Old names still
> work via backward-compatible symlinks but are deprecated.

#### Pipeline

The scripts form a pipeline. Each higher-level script delegates to the ones
below it:

```text
git-submodule-fork-init.sh          (one-time setup: fork + add submodules)
  |
  +-- git-submodule-track.sh        (configure .gitmodules tracking)
  +-- git-submodule-checkout-default.sh (switch submodules to default branch)
  +-- git-submodule-pull.sh         (init + sync + pull)

git-submodule-sync.sh               (daily workflow: sync + push + commit parent)
  |
  +-- git-submodule-doctor.sh       (step 0: auto-fix submodule problems)
  +-- git-submodule-track.sh        (step 1: configure tracking)
  +-- git-submodule-pull.sh -R      (step 2: init + sync + pull --rebase)
  +-- foreach: upstream rebase + push (step 3: unique to sync)
  +-- parent repo: commit + push    (step 4: update submodule refs)
```

#### Common Flags

All scripts accept these flags:

| Flag | Description                                |
| ---- | ------------------------------------------ |
| `-h` | Show help                                  |
| `-d` | Toggle debug mode                          |
| `-v` | Toggle verbose output                      |
| `-n` | Dry run (print commands without executing) |
| `-l` | Origin remote name (default: `origin`)     |
| `-p` | Path to the repo (default: `$PWD`)         |

#### Shared Library

All scripts use `git_default_branch()`, `git_validate_repo_path()`,
`git_ensure_on_branch()`, and `git_foreach_submodule()` from `lib-git.sh`.

#### Individual Scripts

##### `git-submodule-track.sh`

Detects the default branch for each submodule and configures `.gitmodules` to
track it via `git submodule set-branch -b`. Run this after adding new
submodules or when upstream repos change their default branch.

```bash
git-submodule-track.sh          # all submodules in $PWD
git-submodule-track.sh -p /path/to/repo  # specific repo
git-submodule-track.sh -n       # dry run
```

##### `git-submodule-checkout-default.sh`

Switches all submodules (recursively) to their detected default branch. Useful
after a `git submodule update` leaves submodules in detached HEAD state.

```bash
git-submodule-checkout-default.sh      # switch all to default
git-submodule-checkout-default.sh -n   # dry run
```

Additional flag: `-m <branch>` override default branch, `-f` force push.

##### `git-submodule-pull.sh`

Initializes and updates all submodules to the latest remote commit, switches
each to its default branch, and pulls. This is a read-only sync (no pushes).

```bash
git-submodule-pull.sh              # safe sync (git pull --ff-only)
git-submodule-pull.sh -R           # rebase sync (git pull --rebase)
git-submodule-pull.sh -R -n        # dry run rebase sync
```

Additional flag: `-R` use `git pull --rebase` instead of `--ff-only`. The `-R`
flag is used by `sync.sh` to prepare submodules for pushing.

##### `git-submodule-sync.sh`

Full rebase + push cycle for all submodules, then commits updated submodule
references in the parent repo. Supports two modes:

**Recursive mode** (default): Delegates to `track.sh` and `pull.sh -R`,
then does the upstream rebase + push for each submodule, and finally commits
the parent repo.

**Explicit mode** (`-r "repo1 repo2"`): Operates on listed repos only, with
a full rebase chain (fetch, pull, rebase upstream, push to all remotes).

```bash
git-submodule-sync.sh                # recursive: all submodules
git-submodule-sync.sh -r "bin lib"   # explicit: specific repos
git-submodule-sync.sh -f             # force push
git-submodule-sync.sh -n             # dry run
```

Additional flags: `-u` upstream remote name, `-w` upstream default branch,
`-m` origin default branch, `-r` repos list (triggers explicit mode),
`-f` force push, `-a` auto-commit dirty submodules, `-M` commit message.

##### `git-submodule-doctor.sh`

Scans all submodules for problems (orphan gitlinks, missing URLs, stale entries,
detached HEADs, uninitialized repos, archived repos, merge conflicts) and
auto-fixes what it can. Called automatically by `sync.sh` as Step 0.

```bash
git-submodule-doctor.sh              # scan and fix
git-submodule-doctor.sh -n           # dry run (report only)
git-submodule-doctor.sh -i           # also initialize empty submodules
```

##### `git-submodule-fork-init.sh`

One-time setup: forks upstream repos, adds them as submodules, then runs
`track.sh`, `checkout-default.sh`, and `pull.sh` to configure tracking.

```bash
git-submodule-fork-init.sh -u richtong  # fork from richtong org
```

Additional flags: `-u` upstream org, `-g` GitHub URL, `-r` repos list.

##### `git-submodule-reset.sh`

Nuclear option: hard-resets all submodules and re-initializes them. Use when
submodules are too broken for `doctor.sh` to fix.

```bash
git-submodule-reset.sh              # reset everything
git-submodule-reset.sh -n           # dry run
```

##### `git-submodule-bootstrap.sh`

Installs Makefiles, `.gitignore`, pre-commit hooks, and GitHub Actions workflows
into each submodule via `make install-repo`.

```bash
git-submodule-bootstrap.sh          # bootstrap all submodules
git-submodule-bootstrap.sh -f       # force overwrite existing files
git-submodule-bootstrap.sh -n       # dry run
```

#### Deprecated Symlinks

Old script names are maintained as symlinks for backward compatibility:

| Old Name (deprecated)               | New Name                            |
| ----------------------------------- | ----------------------------------- |
| `git-submodule-update.sh`           | `git-submodule-pull.sh`             |
| `git-submodule-commit-push.sh`      | `git-submodule-sync.sh`             |
| `git-submodule-set-branch.sh`       | `git-submodule-track.sh`            |
| `git-submodule-switch-default.sh`   | `git-submodule-checkout-default.sh` |
| `git-submodule-upstream-install.sh` | `git-submodule-fork-init.sh`        |
| `git-submodule-clean-all.sh`        | `git-submodule-reset.sh`            |
| `git-submodule-detect-and-fix.sh`   | `git-submodule-doctor.sh`           |
| `git-submodule-install-lib.sh`      | `git-submodule-bootstrap.sh`        |

### `hashdeep-audit.sh`

Audits a directory against a hashdeep file.

### `hashdeep-create.sh`

Creates a hashdeep file for a set of files or directories.

### `install-3d.sh`

Installs WebODM and related 3D mapping and photogrammetry tools.

### `install-1password.sh`

Installs 1Password and its CLI.

### `install-11template.sh`

Installs 11template.

### `install-accounts.sh`

Adds groups and users from files (Deprecated).

### `install-agent.sh`

Installs the configuration for an unattended agent.

### `install-agents.sh`

Copies ssh and prebuild scripts for each agent.

### `install-ai.sh`

Installs desktop AI tools.

### `install-airflow.sh`

Installs Apache Airflow and the Breeze development environment.

### `install-android-tools.sh`

Installs Android Studio and platform tools.

### `install-android.sh`

Installs Android Studio.

### `install-ansible.sh`

Installs Ansible.

### `install-apollo.sh`

Installs Apollo from Baidu.

### `install-asdf.sh`

Installs asdf for managing multiple runtime versions.

### `install-atom.sh`

Installs the Atom text editor.

### `install-auth0.sh`

Installs the Auth0 CLI.

### `install-aws.sh`

Installs Amazon AWS components (CLI, SDK, and required credentials layout).

### `install-aws-config.sh`

Configures AWS credentials and settings.

### `install-aws-local.sh`

Installs tools for local AWS development.

### `install-bash-completion.sh`

Installs bash completion.

### `install-battery.sh`

Installs battery management utilities for laptops.

### `install-bazel.sh`

Installs the Bazel build tool.

### `install-bcm43228.sh`

Installs the BCM43228 Wi-Fi driver.

### `install-bcm4360.sh`

Installs the BCM4360 Wi-Fi adapter driver (MacBook Pro Retina 2014).

### `install-benchmark.sh`

Installs benchmarking tools.

### `install-boingo-wi-finder.sh`

Installs Boingo Wi-Finder for managed Wi-Fi hotspot access.

### `install-bonding.sh`

Installs link aggregation (bonding) using the IEEE 802.3ad LACP protocol;
requires multiple Ethernet ports.

### `install-btrfs.sh`

Installs and configures Btrfs on a server.

### `install-caffe.sh`

Installs prerequisites for the Berkeley Caffe deep learning framework.

### `install-chezmoi.sh`

Installs chezmoi for dotfile management.

### `install-choco.ps1`

(Windows) Installs the Chocolatey package manager.

### `install-claude.sh`

Installs Claude Code plugins, marketplaces, MCP servers, and configuration.
The primary bootstrap for the TNE Compass environment.

### `install-comfyui.sh`

Installs ComfyUI and its models.

### `install-cms.sh`

Installs website content management and blogging tools.

### `install-conda.sh`

Installs Miniconda or Anaconda.

### `install-crontab.sh`

Installs an hourly crontab job to run the current user's build script.

### `install-cssh.sh`

Installs ClusterSSH.

### `install-deluge.sh`

Installs the Deluge BitTorrent client.

### `install-dev-repos.sh`

Installs standard helper development repositories.

### `install-digitalocean.sh`

Installs DigitalOcean CLI tools.

### `install-divvy.sh`

Installs Divvy, a window manager for macOS.

### `install-docker-alternatives.sh`

Installs Docker alternatives like OrbStack, Podman, Lima, and Colima. Includes
an OrbStack health check to verify the VM is running after installation.

### `install-docker-for-mac.sh`

Installs Docker for Mac.

### `install-docker.sh`

Installs Docker, Docker Machine, and Docker Compose.

### `install-dorothy.sh`

Installs Dorothy, a dotfile manager.

### `install-dropbox.sh`

Installs Dropbox.

### `install-dwa182.sh`

Installs the D-Link DWA-182 Wi-Fi adapter driver.

### `install-ecryptfs.sh`

Installs and sets up eCryptfs.

### `install-enpass.sh`

Installs the Enpass password manager.

### `install-exo.sh`

Installs `exo`, a distributed AI inference framework for running large models
across multiple devices (Apple Silicon and Linux).

### `install-fig.sh`

Installs Fig, the terminal autocomplete helper that adds IDE-style completions
to any shell.

### `install-flocker.sh`

Installs the Flocker Docker volume manager.

### `install-flutter.sh`

Installs Flutter and Dart for iOS and Android development, along with the
Google Cloud SDK for use as a backend.

### `install-flux.sh`

Installs Flux, a CD tool for Kubernetes using GitOps. Works alongside
`install-kubernetes.sh` for full cluster setup.

### `install-fonts.sh`

Installs various fonts.

### `install-gazebo.sh`

Installs Gazebo, OpenDroneMap, and other drone simulation software.

### `install-git-lfs.sh`

Installs Git LFS from package cloud.

### `install-git-tools.sh`

Installs Git productivity tools (aliases, helpers, and diff utilities), `gh`
CLI extensions, and configures GitHub Actions runners for the org.

#### GitHub Actions: Blacksmith runners

[Blacksmith](https://www.blacksmith.sh) provides 2× faster GitHub Actions
runners with 3,000 free minutes/month for private repos (public repos always
use free GitHub-hosted runners at no cost).

`install-git-tools.sh` automatically sets the `RUNNER_LABEL` org-level
Actions variable to `blacksmith-4vcpu-ubuntu-2404`. Any workflow that uses:

```yaml
runs-on: ${{ github.event.repository.visibility == 'public' && 'ubuntu-latest' || vars.RUNNER_LABEL || 'ubuntu-latest' }}
```

will pick up Blacksmith automatically for private repos, with a safe fallback
to `ubuntu-latest` if the variable is unset.

**Manual setup** (requires org admin rights):

```bash
# Via gh CLI
gh variable set RUNNER_LABEL --org tne-ai --body "blacksmith-4vcpu-ubuntu-2404"

# Via Makefile
make runner-label

# Via GitHub UI
# https://github.com/organizations/tne-ai/settings/variables/actions
```

**What to run on Blacksmith** (set `runs-on: blacksmith-4vcpu-ubuntu-2404`
or use `vars.RUNNER_LABEL`):

| Workflow type                    | Runner          | Reason                                         |
| -------------------------------- | --------------- | ---------------------------------------------- |
| Pre-commit / lint (Python, Node) | Blacksmith      | Cold `pip`/`npm` installs — biggest speed win  |
| Marketplace stamp                | Blacksmith      | `uv` + Python — benefits from fast CPU         |
| Sync / deploy                    | Blacksmith      | Network-bound but faster start                 |
| Pure shell / path checks         | `ubuntu-latest` | Fast regardless — save Blacksmith minutes      |
| Public repos (any workflow)      | `ubuntu-latest` | Free on GitHub; no Blacksmith minutes consumed |

**Push triggers:** Limit to `branches: [main, master]` (not `"**"`) to avoid
burning minutes on every feature-branch push. PR checks via `pull_request:`
trigger are sufficient for CI on feature branches.

### `install-gitter.sh`

Installs the Gitter instant messaging tool.

### `install-go.sh`

Installs Go using `mise` for version management (replaces the Homebrew and
snap/apt approaches).

### `install-google-cloud-sdk.sh`

Installs the Google Cloud SDK and core components (`kubectl`,
`gke-gcloud-auth-plugin`), providing CLI management of GCP resources similar to
how the AWS CLI manages AWS. Optionally installs
[GAM](https://github.com/GAM-team/GAM) (Google Workspace Admin Manager) for
managing Google Workspace users, groups, and organizational units from the
command line.

```bash
# Install Google Cloud SDK only (default)
./install-google-cloud-sdk.sh

# Also install GAM for Google Workspace administration
./install-google-cloud-sdk.sh -g
```

### `install-google-chrome.sh`

Installs Google Chrome and Chrome Remote Desktop.

### `install-google-drive.sh`

Installs Google Drive on Mac and rclone on Linux.

### `install-gpg.sh`

Installs GPG and exports secret keys.

### `install-grub.sh`

Configures GRUB to not be silent during boot.

### `install-hammerspoon.sh`

Installs Hammerspoon and various window management Spoons.

### `install-hfs.sh`

Installs tools to mount HFS+ drives on Linux.

### `install-hugin.sh`

Installs Hugin panorama stitcher and its dependencies on Mac.

### `install-iam-key-daemon.sh`

Installs a daemon to sync AWS IAM keys to a Linux machine.

### `install-intel-opencl.sh`

Installs the Intel OpenCL SRB 5 package.

### `install-intel-realsense.sh`

Installs the Intel RealSense SDK on Mac.

### `install-iac.sh`

Installs Infrastructure as Code tools: OpenTofu (Terraform-compatible) and
Packer for building machine images.

### `install-iterm2.sh`

Installs iTerm2, dynamic profiles, and shell integrations.

### `install-java.sh`

Installs Java SDK with support for jenv or asdf.

### `install-jenv.sh`

Installs jenv for managing Java environments.

### `install-jupyter.sh`

Installs JupyterLab and many useful extensions.

### `install-kaggle.sh`

Installs the Kaggle downloader and API client.

### `install-karabiner-elements.sh`

Installs Karabiner-Elements for keyboard mapping (e.g., PC keyboards on Mac).

### `install-keychain.sh`

Installs and configures keychain for SSH key management. Deprecated on
Ubuntu 22.04+, which supports `id_25519` natively via GNOME Keyring.

### `install-kubernetes.sh`

Installs Kubernetes tools including `kubectl`.

### `install-latex.sh`

Installs BasicTeX for LaTeX support.

### `install-lint.sh`

Installs a suite of linters for various programming languages.

### `install-markdown.sh`

Installs Markdown linting and formatting tools (`markdownlint-cli2`,
`prettier`).

### `install-mise.sh`

Installs `mise` (mise-en-place) as a unified replacement for `asdf` and
`direnv`, with Chezmoi template support and 1Password secrets integration.

### `install-mkdocs.sh`

Installs MkDocs and the Material theme for generating documentation sites.

### `install-mac-wireless.sh`

A utility for managing wireless networks on macOS.

### `install-macapp.sh`

Installs a generic Mac application from a URL or Homebrew cask.

### `install-macports.sh`

Installs MacPorts; performs migration if the existing installation is broken.

### `install-mail.sh`

Checks and configures mail delivery; must be run by a sudoer (typically via
`prebuild-agents.sh`).

### `install-machines.sh`

(Deprecated) Installs and configures accounts for testing and deployment
machines.

### `install-menumeters.sh`

Installs MenuMeters for system monitoring on macOS.

### `install-messaging.sh`

Installs messaging and chat applications: WhatsApp, Telegram, Discord, Slack,
Signal, Zoom, and Microsoft Teams. Supersedes `install-slack.sh`.

### `install-minikube.sh`

Installs Minikube for running a local Kubernetes cluster.

### `install-ml.sh`

Pulls various Docker images for machine learning frameworks.

### `install-models.sh`

Installs and manages AI models for Ollama.

### `install-modular-boost.sh`

Installs the Modular Boost C++ library collection.

### `install-mongodb.sh`

Installs the MongoDB Community Edition.

### `install-mysql.sh`

Installs the MySQL client.

### `install-netlify.sh`

Installs Netlify CMS tools.

### `install-nfs-client.sh`

Installs NFS client utilities for mounting remote filesystems (Linux only;
macOS NFS is built-in and uses `/etc/auto_master`).

### `install-node.sh`

Installs Node.js and related tools.

### `install-nonfree.sh`

Adds non-free and contrib repositories to Debian.

### `install-nordvpn.sh`

Installs the NordVPN client.

### `install-nosleep.sh`

Installs the NoSleep utility for macOS to prevent sleep when the lid is closed.

### `install-obs.sh`

Installs Open Broadcaster Software (OBS) for screen recording and streaming.

### `install-nvidia-docker.sh`

Installs nvidia-docker to enable GPU support in Docker containers.

### `install-nvidia.sh`

Installs the proprietary NVIDIA graphics drivers.

### `install-nvim.sh`

Installs Neovim and its configurations.

### `install-nvm.sh`

Installs Node Version Manager (nvm). Deprecated — prefer `install-mise.sh`.

### `install-openclaw.sh`

Installs OpenClaw bridge with Claude Code: configures Docker container and
sets up the OpenClaw MCP server for local tool integration.

### `install-packages.sh`

A generic script to install packages.

### `install-pre-commit.sh`

Installs pre-commit hooks and propagates `.pre-commit-config.yaml` to all
submodules. Supports markdownlint-cli2 and prettier for Markdown formatting.

### `install-photo-video-tools.sh`

Installs photo and video editing tools, including Flux for screen color
temperature management on macOS.

### `install-pia.sh`

Installs the Private Internet Access VPN client.

### `install-pomodoro.sh`

Installs Pomatez, a free open-source Pomodoro timer for macOS.

### `install-post-macos-upgrade.sh`

A script to run after a major macOS upgrade to fix Homebrew.

### `install-powerline.sh`

Installs Powerline for enhanced shell and editor status lines.

### `install-pyenv.sh`

Installs Pyenv to manage multiple Python versions. Deprecated — prefer
`install-mise.sh`.

### `install-python.sh`

Installs Python system-wide using Homebrew (for brew package dependencies).
For per-project version management use `install-mise.sh`.

### `install-qgc.sh`

Installs QGroundControl.

### `install-quicktile.sh`

Installs `quicktile`, a tiling window manager for XFCE.

### `install-rdp.sh`

Installs Remote Desktop Protocol clients for connecting to Windows machines.

### `install-repos.sh`

Installs all standard development repositories; checks connectivity and
restricts pushes to main/master.

### `install-rkt.sh`

Installs `rkt`, a container runtime from CoreOS.

### `install-rpi-os.sh`

Writes a Raspberry Pi OS image to an SD card.

### `install-rstudio.sh`

Installs R and RStudio.

### `install-ruby.sh`

Installs Ruby.

### `install-rust.sh`

Installs the Rust programming language.

### `install-sec.sh`

Installs security scanning and hardening tools.

### `install-selfhost.sh`

Installs self-hosted service stacks (e.g., 1Password for Linux, eCryptfs,
CoreStorage). Entry point for on-premises deployments.

### `install-samba.sh`

Installs and configures Samba.

### `install-snap.sh`

Installs Snap package manager on WSL2.

### `install-scoop.ps1`

(Windows) Installs the Scoop package manager.

### `install-shiftit.sh`

Installs ShiftIt, a window manager for macOS.

### `install-solarized.sh`

Installs the Solarized color scheme for GNOME Terminal (Ubuntu) or Terminal.app
(macOS).

### `install-sound.sh`

Installs sound-related applications from Rogue Amoeba.

### `install-spotify.sh`

Installs Spotify for Linux.

### `install-sphinx.sh`

Installs Sphinx and its extensions.

### `install-ssh-config.sh`

Installs an opinionated SSH configuration that integrates with the Veracrypt
secrets layout.

### `install-ssh-keys.sh`

Installs SSH keys from an encrypted source.

### `install-ssh.ps1`

(Windows) Installs and configures OpenSSH.

### `install-ssh.sh`

Installs OpenSSH and the SSH server.

### `install-sshfs.sh`

Installs `sshfs` for mounting remote filesystems over SSH.

### `install-ssmtp.sh`

Installs and configures `ssmtp` for sending email.

### `install-streamlit.sh`

Installs Streamlit for building interactive Python data and ML web apps.

### `install-stylelint.sh`

Installs `stylelint` for linting CSS and PostCSS.

### `install-sublime.sh`

Installs Sublime Text and recommended packages.

### `install-tailscale.sh`

Installs Tailscale, a zero-config VPN.

### `install-tmux.sh`

Installs tmux and its plugins.

### `install-torbrowser.sh`

Installs the Tor Browser client.

### `install-travis-env.sh`

Deprecated. Upgrades Ubuntu 12.04 into a Travis CI-compatible environment for
local CI debugging.

### `install-travis.sh`

Installs the Travis CI command-line tool.

### `install-tinyclaw.sh`

Deploys TinyClaw, the messaging bridge that connects Claude Code agents to
WhatsApp, Telegram, and Discord via TinyAGI.

### `install-tensorflow.sh`

Installs TensorFlow.

### `install-thefuck.sh`

Installs `thefuck`, a command-line error correcting tool.

### `install-tlp.sh`

Installs TLP for laptop power management.

### `install-typescript.sh`

Installs TypeScript.

### `install-ubuntu-to-usb.sh`

Creates a bootable Ubuntu USB stick.

### `install-ufw.sh`

Installs and configures UFW (Uncomplicated Firewall).

### `install-unifi.sh`

Installs the Unifi apps and optionally the Unifi Controller (requires Java 8).

### `install-vagrant.sh`

Installs Vagrant and VirtualBox.

### `install-virtualbox.sh`

Installs VirtualBox.

### `install-vmware-tools.sh`

Installs VMware Fusion guest tools.

### `install-vpn.sh`

Installs VPN and privacy applications. Default: all Proton apps (VPN, Mail,
Drive, Pass, Mail Bridge). Pass `-n` to install NordVPN instead.

### `install-veracrypt.sh`

Installs the VeraCrypt disk encryption software.

### `install-whisper.sh`

Installs the Whisper CLI and speech-recognition models for local transcription.

### `install-window-manager.sh`

Installs a tiling window manager: Rectangle (macOS), Compiz (Ubuntu Unity
pre-18.04), or Quicktile (Debian).

### `install-world.sh`

Installs 3D mapping and geospatial software.

### `install-wxpython.sh`

Installs the wxPython GUI framework on Ubuntu.

### `install-vim.py`

A Python script to install a customized Vim configuration.

### `install-xhyve.sh`

Installs the xhyve Docker Machine driver (macOS hypervisor; used with
Minikube; no longer needed for Docker for Mac).

### `install-xquartz.sh`

Installs XQuartz for X11 support on macOS.

### `install-xrandr.sh`

Adds a new screen resolution using XRandR (Linux).

### `install-vscode.sh`

Installs Visual Studio Code and a list of extensions.

### `install-yay.sh`

Installs `yay`, a simple YAML parser for Bash (requires two-space indentation;
not a general-purpose parser).

### `install-yeoman.sh`

Installs the Yeoman generator framework for React projects.

### `install-yq.sh`

Installs `yq`, the YAML query and transform tool, with shell completion.

### `install-yubikey.sh`

Installs the YubiKey Manager and Authenticator applications.

### `install-zfs.sh`

Installs ZFS and configures it for the server, enabling NFS and Samba access.

### `install-zfs-auto-snapshot.sh`

Installs `zfs-auto-snapshot` for automated periodic snapshots.

### `install-zfs-datasets.sh`

Configures ZFS datasets, partitions, and shares.

### `install-zfs-quotas.sh`

Configures ZFS quotas for users and datasets.

### `install-zotero.sh`

Installs the Zotero reference manager.

### `install-zsh.sh`

Installs Zsh.

### `qwen.sh`

Runs a Qwen language model via the Ollama CLI, with provider selection.

### `run-whisper.sh`

Runs the Whisper CLI for audio transcription using locally installed models.

### `linux-install.sh`

Bootstraps Linux-specific setup: installs GRUB configuration and switches to
passwordless `sudo`.

### `login-container-registry.sh`

Installs Docker and logs into a container registry.

### `mac-install.sh`

Installs macOS development packages and developer tools.

### `macports-migrate.sh`

Migrates or reinstalls MacPorts when the existing installation is broken.

### `make-bin.sh`

Creates executable shims visible in `$WS_DIR/src/bin` using the Tunnelblick
format for VPN config and key co-location.

### `make-password.sh`

Generates a strong encrypted password from clear-text input; used by
`install-users.sh` when creating user passwords.

### `mkdir-accounts.sh`

Creates the standard directory layout on a file server and ensures correct
ownership and permissions.

### `mk-sshfs-files.sh`

Creates UID/GID mapping files for `sshfs --idmap=file` based on the current
host's IAM users.

### `mount-and-copy-ecryptfs.sh`

Mounts `~/Private` (eCryptfs) and copies `Dropbox/Private` to the per-user
private directory. Works on Ubuntu and Debian.

### `mount-ecryptfs.sh`

Mounts an eCryptfs volume at a configurable mount point (default:
`~/Dropbox/.Private` → `~/Dropbox/Private`).

### `mount-nfs.sh`

Creates a temporary (non-persistent) NFS mount.

### `mount-private-dmg.sh`

Mounts the `Private.dmg` encrypted disk image from Dropbox.

### `mount-sshfs.sh`

Mounts the main server (`ai0`) at `$WS_DIR` via SSHFS.

### `mount-volume.sh`

Automatically mounts SMB services (macOS only).

### `netdrones-install.sh`

Installs NetDrones-specific packages and configuration.

### `pandoc.sh`

Wrapper for Pandoc document conversion.

### `photos-backup.sh`

Backs up photos to an external destination.

### `pre-install.sh`

Bootstrap script: downloads and runs `install.sh` with only the factory bash
available on macOS. Must run on the factory bash (no Bash 4+ features).

### `propagate-ssh-keys.sh`

Propagates prebuild changes (SSH keys not in GitHub) to all hosts for
bootstrapping and debugging.

### `remove-accounts.sh`

Removes a standard set of users from the machine.

### `remove-agents.sh`

Removes what was installed by `install-agents.sh`.

### `remove-all.sh`

Removes all standard users and cleans up the machine.

### `remove-crontab.sh`

Comments out crontab jobs.

### `remove-git-file.sh`

Removes a file (e.g., `.env`) that was accidentally committed to a git repo,
rewriting history.

### `remove-nvidia.sh`

Removes proprietary NVIDIA drivers.

### `remove-prebuild.sh`

Removes prebuild artifacts such as injected `.bashrc` or `.bash_profile` lines.

### `rm-port.sh`

Removes all MacPorts packages; used when switching from MacPorts to Homebrew.

### `rsync-and-hash.sh`

Rsyncs a directory to a target and creates hashdeep integrity hashes.

### `rsync-existing.sh`

Copies only files that already exist in the target directory (`--existing
--update`), useful for syncing a subset of a `bin` directory.

### `run-benchmark.sh`

Runs benchmarks using Phoronix Test Suite.

### `run-ubuntu.sh`

Runs Ubuntu from the command line (Docker), mounting the current working
directory.

### `run-vino.sh`

Temporarily starts the Vino VNC server.

### `secrets-bootstrap.sh`

Bootstrap for a new hire's secrets: creates a Veracrypt volume on Dropbox and
moves existing `.ssh` keys into it.

### `secrets-create.sh`

Creates a new secret in the secrets volume and symlinks it to the target
directory (same layout as the target, enabling simple `stow`).

### `secrets-find-file-sharing.sh`

Locates Dropbox, Google Drive, or OneDrive, handling the corporate vs personal
folder naming variants.

### `secrets-generate.sh`

Creates all SSH key files for a new developer, formatted for GitHub and other
providers, wrapped in bcrypt format (OpenSSH 6.5+).

### `secrets-keygen.sh`

Creates SSH keys in `@rtong` syntax, wrapped in bcrypt format; optionally
rewraps existing keys.

### `secrets-mount-ecryptfs-and-dmg.sh`

Mounts the private secrets folder from eCryptfs (Linux) or a macOS DMG.

### `secrets-mount.sh`

Mounts the private secrets folder from a Dropbox Veracrypt volume (simpler
than the eCryptfs/DMG version).

### `secrets-op.sh`

Moves SSH keys to a new location (1Password integration helper).

### `secrets-passwd.sh`

Changes the password of a secrets volume; rewraps keys in bcrypt format.

### `secrets-stow.sh`

Stows secrets from the encrypted directory to `~/.ssh` and other destinations.

### `secrets-to-veracrypt.sh`

Moves `.ssh` keys into a Veracrypt vault, which can then be symlinked by
`secrets-stow.sh`.

### `set-console-or-graphical.sh`

Switches Ubuntu 16.04+ between graphical (`systemctl set-default graphical`)
and console (`multi-user`) targets.

### `set-hostname.sh`

Sets the pretty hostname using `hostnamectl`, following the
[mnx.io naming scheme](https://mnx.io/blog/a-proper-server-naming-scheme/).

### `set-passwd.sh`

Sets SMB and login passwords.

### `set-profile.sh`

Configures shell profiles (`PATH`, etc.) safely, avoiding duplicate entries.
Deprecated — use `config_setup`/`config_setup_end` instead.

### `set-ssh-agent.sh`

Finds or starts an `ssh-agent` and exports its socket; intended to be sourced.

### `sphinx-configure.sh`

Configures a Sphinx documentation directory.

### `split-frames.sh`

Splits video into individual frames.

### `ssh-copy-ids.sh`

Runs `ssh-copy-id` for all agents, using all authorized keys from the
`public-keys` repo.

### `start-vpn.sh`

Starts the VPN connection to surround.io.

### `stow-all.sh`

Stows secrets and dotfiles using layered packages (os.major.minor) from minor
to major for correct override priority.

### `stress.sh`

Stress-tests a Linux system.

### `surround-install.sh`

Installs surround.io-specific packages and configuration.

### `surround.sh`

Standard include (symlinked into each script directory); sources `include.sh`
from the current working directory.

### `system-run.sh`

Runs the build from crontab, passing parameters to `wscons`. Behavior depends
on `$USER`.

### `upgrade-python.sh`

Bumps from one Python minor version to the next (e.g., 3.9 → 3.10), handling
`asdf`, `direnv`, and Homebrew.

### `upgrade-release.sh`

Upgrades Ubuntu between major releases (e.g., 14.04 → 16.04).

### `upgrade.sh`

Upgrades all installed package managers (Homebrew, apt, pip, etc.).

### `veracrypt-create.sh`

Creates a VeraCrypt hidden volume.

### `veracrypt-find.sh`

Locates the Veracrypt store across Dropbox, Google Drive, and cloud-sync
variants with different folder names.

### `veracrypt-mount.sh`

Mounts a Veracrypt volume to a specified mount point.

### `verify-docker.sh`

Verifies that Docker is installed and running correctly.

### `win-install.sh`

Windows-specific installation to make the environment as Unix-like as possible
(WSL, Scoop, Chocolatey).

### `yaml-to-json.py`

Converts YAML from stdin to JSON on stdout.

### `zfs-add.sh`

Adds drives to a ZFS pool.

### `zfs-fix.sh`

Applies post-upgrade ZFS fixes.

### `zfs-rename.sh`

Renames a ZFS pool (requires the pool to be offline).

### `zfs-shapshot-rm.sh`

Removes all ZFS snapshots.

### `zfs-snapshot.sh`

Takes a ZFS snapshot for today.
