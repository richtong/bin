# Infrastructure Binary Utility commands

[English](README.md) | [日本語](README-JP.md) | [中文](README-ZH.md) | [Español](README-ES.md) | [हिन्दी](README-HI.md)

This repository contains a collection of convenience scripts for installing and
managing development environments.

## Overview

These scripts are primarily designed for macOS and Linux (Ubuntu) and assist in
setting up various tools, applications, and system configurations. They are
intended to be experimental and are actively developed.

## Documentation

For detailed information on every script, including its purpose, usage, and
parameters, please refer to the comprehensive guide:

**[>> Script and Tool Documentation (PROMPT.md)](PROMPT.md)**

## Installation

`bin/` is a **developer environment** — it sits downstream of `tne-plugins`,
which owns the runtime platform. Install the platform first.

### Step 1 — Platform (no prior toolchain needed)

```bash
# Install Claude Code (pick one)
brew install --cask claude
# or: npm install -g @anthropic-ai/claude-code

# Install the TNE plugin
claude plugin install tne@tne-plugins

# Inside Claude Code — bootstrap runtime deps then AI stack:
/tne:p-cio-install0-bootstrap    # brew, bash 5, git, mise, direnv
/tne:p-cio-llm0-install          # litellm, cliproxyapi, LaunchAgent
```

### Step 2 — Developer environment (this repo)

Once tne-plugins is installed, `pre-install.sh` automates both steps above plus
clones the src monorepo. Or run `install.sh` directly if you already have the checkout:

```bash
bash pre-install.sh    # Homebrew + claude + plugin install + bootstrap (bare Mac)
bash install.sh        # 1Password, chezmoi dotfiles, zsh, git tools, SSH config
```

`install.sh` is **dev-only** — it assumes tne-plugins is already installed and
`p-cio-install0-bootstrap` has run. It adds tooling the platform itself does not need.

### What lives where

| Layer         | Location           | Contains                                             |
| ------------- | ------------------ | ---------------------------------------------------- |
| Platform      | `tne-plugins`      | Runtime deps, AI stack, LaunchAgent, service scripts |
| Developer env | `bin/` (this repo) | 1Password, chezmoi, zsh, git tools, install scripts  |
| Libraries     | `lib/`             | Shared bash/make libraries used by bin/ scripts      |

See `r-cio-install90-dep-layers` in tne-plugins for the full governing rule.

### Finding a specific installer

```bash
grep -i "docker" install-*.sh
```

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

## Known installation quirks

### uv and macOS TCC privacy prompts

`uv` is installed via `brew install uv` (system-wide, available to all users and LaunchAgents).

**The TCC prompt problem:** `brew install uv` places the binary at a versioned Cellar path
(e.g. `/opt/homebrew/Cellar/uv/0.11.23/bin/uv`). macOS TCC keys privacy grants to the
**exact resolved binary path**. Every `brew upgrade uv` creates a new Cellar directory —
TCC sees a new, unpermissioned binary and re-prompts with _"uv would like to access data
from other apps"_ at login from LaunchAgents.

**The fix — `uv-tcc-grant.sh`:** grants TCC to both the stable Homebrew keg symlink
(`/opt/homebrew/bin/uv`, which never changes on upgrade) and the current resolved Cellar
path (covers macOS versions that resolve symlinks when checking TCC). A `WatchPath` launchd
agent (`ai.tne.uv-tcc-grant`) watches `/opt/homebrew/Cellar/uv` and re-runs the grant
automatically after every `brew upgrade uv`, so the new Cellar path is always covered.

Run once after installation, or any time the prompts reappear:

```bash
bash bin/uv-tcc-grant.sh
```

Requires Terminal to have **Full Disk Access** in System Settings → Privacy & Security
(needed once to write the TCC database).

### 1Password shell completions — `[[ -o interactive ]]` guard is required

`OMZP::1password` (the oh-my-zsh 1Password plugin) unconditionally runs
`op completion zsh >| _op &|` (background, disowned) on every load — even when
the completion file already exists. If the 1Password daemon is locked or slow,
that background job hangs indefinitely in `SN` (sleeping, low-priority) state
and is never reaped. Over a long dev session where many non-interactive login
shells are spawned (Claude Code Bash tool, direnv hooks, launchd services), hundreds
of stuck `op completion zsh` processes accumulate.

`install-1password.sh` writes this guard to `~/.zshrc`:

```zsh
[[ -o interactive ]] && zinit snippet OMZP::1password
```

This ensures the plugin only loads in true interactive shells (iTerm tabs, VS Code
terminals) where the user has already unlocked 1Password. Non-interactive login
shells (`zsh -lc`, `bash -lc`) skip it entirely.

**`install-zsh.sh` does not write this block** — it is owned exclusively by
`install-1password.sh` so the rationale and the code live together.

If stuck processes accumulate, kill them with:

```bash
pkill -f 'op completion zsh'
```

## Required environment variables

No personal emails, org domains or 1Password vault names live in this repo. Set them
once in your `.envrc` (for example `~/ws/git/src/.envrc`):

| Variable                                          | Used by                                                      | Meaning                                                        |
| ------------------------------------------------- | ------------------------------------------------------------ | -------------------------------------------------------------- |
| `OP_VAULT_DEVOPS`                                 | `install-ai.sh`, `start-litellm.sh`                          | 1Password vault for dev and API secrets                        |
| `OP_VAULT_PRIVATE`                                | `install.sh`, `login-container-registry.sh`                  | personal vault (default `Private`)                             |
| `OP_VAULT_FINANCE`                                | `install-ai-data.sh`                                         | vault holding the data git-crypt key                           |
| `OP_VAULT_TNE`                                    | `azure-1password-setup.sh`                                   | vault holding Azure credentials                                |
| `OP_ACCOUNT`                                      | `install-ai-data.sh`                                         | 1Password account                                              |
| `OP_API_ACCOUNT_EMAIL`, `OP_EXTRA_ACCOUNT_EMAILS` | `install-1password.sh`                                       | accounts to register                                           |
| `CLAUDE_TOKEN_ACCOUNTS`, `CLAUDE_TOKEN_ACCOUNT`   | `install-ai-auth.sh`, `start-litellm.sh`                     | Claude token account list and the one `start-litellm.sh` reads |
| `EMAIL`, `PASSWORD`, `MAIL_TO`                    | `install-ssmtp.sh`, `install-mail.sh`                        | mail account, app password (from 1Password), test recipient    |
| `GIT_EMAIL`, `ORG_DOMAIN`                         | `install-git-tools.sh`, `secrets-keygen.sh`, `system-run.sh` | git identity and key domain                                    |
| `DEAD_LETTER_OFFICE`, `ARCHIVIST`                 | `delete-google-user.sh`                                      | Google Workspace hand-off accounts                             |

The `public-hygiene` pre-commit hook (`check-public-hygiene.sh`) blocks any literal
`op://<vault>/` reference. To also block your own domains, set `PUBLIC_GUARD_PATTERN`
in `.envrc` to a regex such as `@corp\.example`.

## Secrets Management

It is strongly recommended to avoid storing secrets "at rest." Use 1Password
(`install-1password.sh`). The older Veracrypt and `stow` framework is
deprecated and off by default; it is kept only as opt-in legacy. See [`install-secrets.sh`](./install-secrets.sh) and the
documentation in [`PROMPT.md`](./PROMPT.md) for more details.

### `add-user.sh`

Adds a new user to the local machine, configuring their UID, groups, password,
and SSH keys.

### `change-string.sh`

A utility to perform a global search and replace for a string in one or more
files.

### `change-user.sh`

Changes the UID and GID of a user to match the values specified in a user file.

### `claude-clean.sh`

Cleans up orphaned Claude Code processes (leaked node, bash, and zombie
processes). Without flags, only kills orphans and zombies. Use `-f` to force
kill all Claude-related processes, `-n` for a dry run, and `-9` for SIGKILL.

### `cleanup-brew.sh`

A script for cleaning up Homebrew packages on macOS.

### `compass-arena-all-models.sh`

Round-trips every model `litellm` currently reports via the `compass.sh`-started
proxy and classifies each as pass/skip/fail, writing a JSON summary
(`--base-url`, `--output`, `--min-pass-rate` flags; defaults to
`http://127.0.0.1:4000`, stdout, and an 80% pass-rate threshold). Skips models
matched against `arena-exclusions.yaml` (e.g. image-only or local-inference
models that don't speak the chat-completions contract) and classifies a 401/429
or a "no credentials configured" response body as a skip rather than a fail, so
one missing provider key doesn't sink the whole run. Requires
`LITELLM_MASTER_KEY` in the environment — run via
`op run --env-file ~/.config/tne/op-secrets.env -- compass-arena-all-models.sh`
against a `compass.sh`-started proxy that was itself started under `op run` (see
`compass.sh` below — a litellm process already running without secrets will not
be restarted or re-injected, and every model behind it reports "no credentials
configured"). Used by `tests/compass.bats` (e2e-full tier) and standalone.

As of 2026-10-24, against the full configured model list (81 entries): 44 pass,
20 skip (local/image/omni models with no credentials or an unsupported
contract), 17 fail — 72% pass rate, just under the 80% default threshold.
Remaining failures are per-provider, not systemic: four OpenRouter `or-*`
models and three `nemotron-*` models return 401 (stale/rotated OpenRouter key),
four OpenAI `gpt-5.4*`/`gpt-5.3-codex-spark`/`routellm` entries return 400
(request-shape or model-ID mismatch), four `gpt-6-*` entries and
`gemini-robotics-er-1.6-preview` return 404 (deprecated/renamed upstream model
IDs), and `gemini-nano-banana-2.1` returns 500. None of these point to a
`compass.sh`/litellm infrastructure problem — each is an individual
provider-key or model-catalog drift issue to track separately.

### `compass.sh`

Switchable-backend launcher and harness entrypoint (meta-harness) that owns
`litellm` and the general model-backend infra (mlflow, postgres, redis,
cliproxyapi, routellm, lms-server) so Claude Code and other harnesses can
switch between model backends via a single local litellm proxy. Flags are
`-H harness` (which CLI binary to exec, default `claude`) and `-P provider`
(which model/provider to route to via the proxy); everything after the flags,
or after a literal `--`, is passed verbatim to the resolved harness binary.
`--status` prints a port-by-port health table and exits; `--stop` kills
compass-owned sidecars (postgres/redis are left running).
With no flags/args, starts/verifies the stack and exits (service-only mode,
e.g. a LaunchAgent).

Requires every provider key in its validation list
(`LITELLM_MASTER_KEY`, `MOONSHOT_API_KEY`, `MINIMAX_API_KEY`,
`MINIMAX_PLAN_KEY`, `Z_AI_PLAN_KEY`, `ALIBABA_PLAN_KEY`, `DEEPSEEK_API_KEY`,
`OPENROUTER_API_KEY`, `GEMINI_API_KEY`, `SAMBANOVA_API_KEY`,
`CLIPROXYAPI_KEY`, `OPENAI_API_KEY`, `LM_STUDIO_API_TOKEN`) to be set in the
environment — canonical invocation is
`op run --env-file ~/.config/tne/op-secrets.env -- compass.sh`. It only starts
litellm `if ! port_open "$LITELLM_PORT"` — if a litellm process is already
listening on that port (e.g. from a previous, differently-sourced invocation)
`compass.sh` leaves it running as-is and does not re-inject secrets into it;
to pick up corrected secrets, `compass.sh --stop` then restart under `op run`.

### `conda-activate.sh`

A simple script to activate the `restart` conda environment.

### `create-agents-authorized-keys.sh`

Aggregates user public keys to grant access to agent accounts.

### `create-prebuild-private.sh`

(Linux) Creates an encrypted directory for pre-build secrets.

### `create-private-prebuild.sh`

(macOS) Creates an encrypted disk image for pre-build scripts.

### `delete-google-user.sh`

Deletes a Google Workspace user and archives their data.

### `disk-info.sh`

Displays detailed information about connected storage devices.

### `disk-wipe.sh`

Securely wipes a disk. **Use with extreme caution.**

### `docker-list-tags.sh`

Lists all tags for a Docker image on a public registry.

### `docker-machine-create.sh`

Creates a Docker Swarm on a series of hosts.

### `dotfiles-backup.sh`

Backs up existing dotfiles before linking from a repository.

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

### `git-create-repo.sh`

Creates a GitHub repo (private by default) and turns on delete_branch_on_merge, or applies that setting to an existing repo.

### `git-ls-large.sh`

Lists large files in a git repository.

### `git-merge-repos.sh`

Merges one git repository into another.

### `git-set-default-branch.sh`

Changes the default branch of a GitHub repository.

### `git-submodule.sh`

Single entry point for all git submodule workflows: `git-submodule.sh <verb>
[flags]`. With no verb it runs `pull`. It replaces the former
`git-submodule-*.sh` family (18 files, 8 of them symlink aliases); see
[Migration](#migration-from-git-submodule-sh) for old-name → new-verb mapping.

#### Verbs

| Verb      | What it does                                                                                                  |
| --------- | ------------------------------------------------------------------------------------------------------------- |
| `pull`    | Init + update all submodules, switch to default branch, pull (`-S`: switch only, `-R`: rebase)                |
| `track`   | Set each submodule's `.gitmodules` branch to its detected default                                             |
| `push`    | Daily cycle: `fix`, `track`, `pull -R`, upstream rebase + push, commit parent                                 |
| `fix`     | Scan submodules recursively for problems and auto-fix (stale entries, missing URL, detached HEAD, autodelete) |
| `reset`   | **Destructive**: `git reset --hard` + `git clean -xfd` on parent and submodules                               |
| `install` | Install lib Makefile, workflows and pre-commit via `make` in each submodule                                   |
| `hooks`   | Standardize pre-commit hooks across org-owned submodules (`-o` org, `-f` force)                               |
| `add`     | One-time setup: fork upstream repos and add as submodules, then `track` + `pull`                              |
| `rm`      | Remove a submodule or change its origin                                                                       |

`git-submodule.sh <verb> -h` shows per-verb flags.

#### Pipeline

```text
git-submodule.sh add                (one-time setup: fork + add submodules)
  +-- track                         (configure .gitmodules tracking)
  +-- pull -S                       (switch submodules to default branch)
  +-- pull                          (init + sync + pull)

git-submodule.sh push               (daily workflow: sync + push + commit parent)
  +-- fix                           (step 0: auto-fix problems)
  +-- track                         (step 1: configure tracking)
  +-- pull -R                       (step 2: init + sync + pull --rebase)
  +-- foreach: upstream rebase+push (step 3: unique to push)
  +-- parent repo: commit + push    (step 4: update submodule refs)
```

#### Common Flags

| Flag | Description                                |
| ---- | ------------------------------------------ |
| `-h` | Show help                                  |
| `-d` | Toggle debug mode                          |
| `-v` | Toggle verbose output                      |
| `-n` | Dry run (print commands without executing) |
| `-l` | Origin remote name (default: `origin`)     |
| `-p` | Path to the repo (default: `$PWD`)         |

Not every verb accepts every flag; check `-h` for the verb.

#### Examples

```bash
git-submodule.sh                   # same as: pull
git-submodule.sh pull -R -n        # dry run a rebase sync
git-submodule.sh pull -S           # just switch every submodule to its default branch
git-submodule.sh push              # recursive: fix, track, pull -R, rebase upstream, push, commit parent
git-submodule.sh push -r "bin lib" # explicit mode: listed repos only
git-submodule.sh hooks -o extern -p /path/to/repo
git-submodule.sh add -u richtong   # fork from richtong org
```

All verbs use `git_default_branch()` from `lib-git.sh` to detect the default
branch: cached `remote/HEAD` first (no network), then `git remote set-head -a`,
then `main`.

#### Migration from `git-submodule-*.sh`

The old names, including all symlink aliases, were removed with no shims.

| Old script                                                | New command                |
| --------------------------------------------------------- | -------------------------- |
| `git-submodule-pull.sh`, `git-submodule-update.sh`        | `git-submodule.sh pull`    |
| `git-submodule-checkout-default.sh`, `-switch-default.sh` | `git-submodule.sh pull -S` |
| `git-submodule-track.sh`, `git-submodule-set-branch.sh`   | `git-submodule.sh track`   |
| `git-submodule-sync.sh`, `git-submodule-commit-push.sh`   | `git-submodule.sh push`    |
| `git-submodule-doctor.sh`, `-detect-and-fix.sh`           | `git-submodule.sh fix`     |
| `git-submodule-reset.sh`, `git-submodule-clean-all.sh`    | `git-submodule.sh reset`   |
| `git-submodule-bootstrap.sh`, `-install-lib.sh`           | `git-submodule.sh install` |
| `git-submodule-pre-commit.sh`                             | `git-submodule.sh hooks`   |
| `git-submodule-fork-init.sh`, `-upstream-install.sh`      | `git-submodule.sh add`     |
| `git-submodule-rm.sh`                                     | `git-submodule.sh rm`      |

### `hashdeep-audit.sh`

Audits a directory against a hashdeep file.

### `hashdeep-create.sh`

Creates a hashdeep file for a set of files or directories.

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

### `install-android-tools.sh`

Installs Android Studio and platform tools.

### `install-android.sh`

Installs Android Studio.

### `install-ansible.sh`

Installs Ansible.

### `install-asdf.sh`

Installs asdf for managing multiple runtime versions.

### `install-auth0.sh`

Installs the Auth0 CLI.

### `install-aws-config.sh`

Configures AWS credentials and settings.

### `install-aws-local.sh`

Installs tools for local AWS development.

### `install-bash-completion.sh`

Installs bash completion.

### `install-bazel.sh`

Installs the Bazel build tool.

### `install-bcm43228.sh`

Installs the BCM43228 Wi-Fi driver.

### `install-benchmark.sh`

Installs benchmarking tools.

### `install-chezmoi.sh`

Installs chezmoi for dotfile management.

### `install-choco.ps1`

(Windows) Installs the Chocolatey package manager.

### `install-comfyui.sh`

Installs ComfyUI and its models.

### `install-conda.sh`

Installs Miniconda or Anaconda.

### `install-cssh.sh`

Installs ClusterSSH.

### `install-deluge.sh`

Installs the Deluge BitTorrent client.

### `install-dev-repos.sh`

Installs standard helper development repositories.

### `install-divvy.sh`

Installs Divvy, a window manager for macOS.

### `install-docker-alternative.sh`

Installs Docker alternatives like Podman, Lima, and Colima.

### `install-docker-for-mac.sh`

Installs Docker for Mac.

### `install-docker.sh`

Installs Docker, Docker Machine, and Docker Compose. On macOS it uses the
`docker-desktop` Homebrew cask only (no dmg fallback).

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

### `install-flocker.sh`

Installs the Flocker Docker volume manager.

### `install-fonts.sh`

Installs various fonts.

### `install-gazebo.sh`

Installs Gazebo and OpenDroneMap. ### `install-gitter.sh`

Installs the Gitter instant messaging tool.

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

### `install-iterm2.sh`

Installs iTerm2, dynamic profiles, and shell integrations.

### `install-java.sh`

Installs Java SDK with support for jenv or asdf.

### `install-jenv.sh`

Installs jenv for managing Java environments.

### `install-jupyter.sh`

Installs JupyterLab and many useful extensions. ### `install-lint.sh`

Installs a suite of linters for various programming languages.

### `install-mac-wireless.sh`

A utility for managing wireless networks on macOS.

### `install-machines.sh`

(Deprecated) Installs and configures accounts for testing and deployment
machines.

### `install-menumeters.sh`

Installs MenuMeters for system monitoring on macOS.

### `install-minikube.sh`

Installs Minikube for running a local Kubernetes cluster.

### `install-ml.sh`

Pulls various Docker images for machine learning frameworks.

### `install-models.sh`

Installs and manages AI models for Ollama.

### `install-mongodb.sh`

Installs the MongoDB Community Edition.

### `install-node.sh`

Installs Node.js and related tools.

### `install-nvidia-docker.sh`

Installs nvidia-docker to enable GPU support in Docker containers.

### `install-nvidia.sh`

Installs the proprietary NVIDIA graphics drivers.

### `install-nvim.sh`

Installs Neovim and its configurations.

### `install-nvm.sh`

Installs Node Version Manager (nvm). ### `install-packages.sh`

A generic script to install packages.

### `install-pia.sh`

Installs the Private Internet Access VPN client. On macOS it uses the
`private-internet-access` Homebrew cask only (no dmg fallback).

### `install-post-macos-upgrade.sh`

A script to run after a major macOS upgrade to fix Homebrew.

### `install-qgc.sh`

Installs QGroundControl.

### `install-quicktile.sh`

Installs `quicktile`, a tiling window manager for XFCE.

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

### `install-samba.sh`

Installs and configures Samba.

### `install-scoop.ps1`

(Windows) Installs the Scoop package manager.

### `install-shiftit.sh`

Installs ShiftIt, a window manager for macOS.

### `install-sound.sh`

Installs SystemEQ, a free open-source system-wide parametric EQ (replaces SoundSource); adds BlackHole on macOS before 14.4.

### `install-sphinx.sh`

Installs Sphinx and its extensions. ### `install-ssh-keys.sh`

Installs SSH keys from an encrypted source.

### `install-ssh.ps1`

(Windows) Installs and configures OpenSSH.

### `install-ssh.sh`

Installs OpenSSH and the SSH server.

### `install-sshfs.sh`

Installs `sshfs` for mounting remote filesystems over SSH.

### `install-ssmtp.sh`

Installs and configures `ssmtp` for sending email.

### `install-stylelint.sh`

Installs `stylelint` for linting CSS and PostCSS.

### `install-sublime.sh`

Installs Sublime Text and recommended packages.

### `install-tailscale.sh`

Installs Tailscale, a zero-config VPN.

### `install-tensorflow.sh`

Installs TensorFlow.

### `install-thefuck.sh`

Installs `thefuck`, a command-line error correcting tool.

### `install-tlp.sh`

Installs TLP for laptop power management.

### `install-travis.sh`

Installs the Travis CI command-line tool.

### `install-typescript.sh`

Installs TypeScript.

### `install-ufw.sh`

Installs and configures UFW (Uncomplicated Firewall).

### `install-vagrant.sh`

Installs Vagrant and VirtualBox.

### `install-veracrypt.sh`

Installs the VeraCrypt disk encryption software. Deprecated: use 1Password
instead. Kept as opt-in legacy.

### `install-vpn.sh`

Installs NordVPN, NordLocker and NordPass (default). Proton apps are deprecated and only installed with `-p`.

### `install-vscode.sh`

Installs Visual Studio Code and a list of extensions.

### `install-yubikey.sh`

Installs the YubiKey Manager and Authenticator applications.

### `install-zfs-quotas.sh`

Configures ZFS quotas for users and datasets.

### `install-zotero.sh`

Installs the Zotero reference manager.

### `migrate-python-pin.sh`

Moves a repo to the Python 3.13-only standard (`r-cto-dev195-tool-versions`):
`.tool-versions`, `setup-python` with `python-version-file`, no Python matrix,
no `lfs: true`, and `python3.13` in `.pre-commit-config.yaml`. Dry run by
default; `-y` applies. See [docs/migrate-python-pin.md](docs/migrate-python-pin.md).

### `remove-homebrew-ci.sh`

Takes Homebrew out of a repo's GitHub Actions workflows: drops `setup-homebrew`, replaces `brew install hadolint` with a pinned, sha256-verified release download and `brew install shellcheck` with a plain `shellcheck --version`. Dry run by default; `-y` applies. See [docs/remove-homebrew-ci.md](docs/remove-homebrew-ci.md).

### `bump-submodule-pointers.sh`

Moves drifted submodule pointers in an umbrella repo (such as `tne-ai/src`) to each submodule's `origin/main`. Walks the chain depth first (leaf, parent, umbrella), so a change in `rich` also bumps `user` and `src`. Prints the commit log it would bump. Dry run by default; `-y` pushes one `chore/bump-submodule-pointers-*` branch from a temporary worktree and opens one PR with no AI attribution. It never merges: use `cto-dev11-merge-pr.sh`. Nested-repo PRs must merge before the umbrella PR. See [docs/bump-submodule-pointers.md](docs/bump-submodule-pointers.md).

### `pin-tool-versions-ci.sh`

Pins shellcheck, bats and markdownlint-cli in `.tool-versions` and replaces their apt/npm installs in GitHub Actions workflows with one SHA-pinned `jdx/mise-action` step, so CI and laptops run the same versions. Tools mixed with other packages are warned about and left alone; macOS workflows are skipped. Dry run by default; `-y` applies. Overlaps with `remove-homebrew-ci.sh` on the "Install hadolint and shellcheck" step: run that one first. See [docs/pin-tool-versions-ci.md](docs/pin-tool-versions-ci.md).

### `sync-model.sh`

Consolidated model-sync entry point — replaces the old `litellm-sync.sh`,
`sync-lms.sh`, `sync-lls.sh`, and `install-lmstudio-model.sh`. In one pass it:

- **Cloud sync:** queries live provider APIs (OpenAI-compatible, Anthropic-compatible,
  Gemini, and any provider in `api-keys.yaml` with `discover_all: true`),
  resolves each provider's model tiers (pattern match → LLM judge → versioned
  default), and upserts the results into `~/.config/litellm/config.yaml`.
- **Local sync:** registers already-downloaded LM Studio (`lms/*`) and
  llama-server (`lls/*`) models into the same config, with a size-ordered
  fallback chain, and (unless `-n` is passed) downloads new local model
  weights using a tiered catalog gated by `lms load --estimate-only` hardware
  fit checks.

Called automatically by `start-ai.sh` (with `-n`, so it only refreshes model
names — no downloads — on every stack start) and by `install-ai.sh` (without
`-n`, so first-time install also pulls local model weights). It's also
sourced indirectly by `install-litellm.sh`, which reads the
`model-cache.env` file `sync-model.sh` writes on every run so its own
hardcoded model-name fallbacks stay fresh.

Key flags:

- `-L` — local-only: skip cloud sync, run only the LM Studio/llama-server sync.
- `-n` — no-download: register already-downloaded local models only (weights are
  downloaded by default).
- `-l` — list mode: print available/configured models without changing config.
- `-f` — force: bypass the 7-day cloud-provider cache.
- `-0` through `-5` — include local model tiers by size (xsmall..mega); `-a`
  toggles automatic tier selection by system memory (on by default).

```bash
# Refresh cloud + local model names only, no local downloads (what start-ai.sh runs)
./sync-model.sh -n

# Local-only: sync/register LM Studio + llama-server models, download weights for
# whatever tiers fit this machine's memory
./sync-model.sh -L

# See what would be synced without changing litellm's config.yaml
./sync-model.sh -l
```

## Claude Code GitHub Actions Integration

This repository is integrated with Claude Code, an AI assistant that can help with GitHub issues and pull requests. Claude can respond to mentions, review code, and implement changes directly in your repository.

### How to Use Claude Actions

#### 1. @claude Mentions

You can mention `@claude` in:

- Issue comments
- Pull request comments
- Issue body when creating a new issue
- Pull request review comments

Example:

```text
@claude Can you help me fix the installation script for Docker?
```

#### 2. Automatic Pull Request Reviews

Claude automatically reviews pull requests when they are opened or updated. The review focuses on:

- Code quality and best practices
- Potential bugs or security issues
- Suggestions for improvements
- Consistency with the existing codebase

#### 3. Automatic Issue Triage

When new issues are created, Claude can help triage them by:

- Analyzing the issue description
- Suggesting labels or priorities
- Providing initial responses or clarifications
- Identifying related issues or documentation

#### 4. Security Review Triggers

Claude provides enhanced security reviews for:

- Shell scripts (`.sh` files)
- Files containing secrets or credentials
- `.env` files and environment configurations
- Any files with potential security implications

#### 5. Assigning claude-code[bot] to Issues

You can assign the `claude-code[bot]` user to issues to have Claude work on them. This is useful for:

- Bug fixes
- Documentation updates
- Code refactoring
- Feature implementations

To assign Claude to an issue:

1. Open the issue
2. Click on "Assignees" in the sidebar
3. Search for and select "claude-code[bot]"

### Quick Reference Table

| Trigger                 | Action                         | Example                                  |
| ----------------------- | ------------------------------ | ---------------------------------------- |
| `@claude` in issue/PR   | Claude responds to the mention | `@claude Can you explain this function?` |
| New PR opened           | Automatic code review          | Claude reviews changes automatically     |
| New issue created       | Automatic triage               | Claude analyzes and may suggest labels   |
| Shell script modified   | Security review                | Enhanced review for `.sh` files          |
| `.env` file changed     | Security alert                 | Claude checks for exposed secrets        |
| Assign claude-code[bot] | Claude works on issue          | Assign bot to implement changes          |

### Workflow Configuration

The Claude Actions are configured through GitHub Actions workflows in `.github/workflows/`:

- `claude.yml` - Main workflow for @claude mentions and assignments

These workflows use the official `anthropics/claude-code-action` and require an `ANTHROPIC_API_KEY` secret to be configured in your repository settings.

## Services start only via `compass.sh`

No tne service is registered with launchd or `brew services` at login. `compass.sh`
exports `TNE_SERVICES=1` and starts mlflow, litellm, postgres, redis and friends on
demand (`brew services run`, which does not enable login auto-start). The tne-plugins
SessionStart hooks only start services when `TNE_SERVICES=1` is set.
