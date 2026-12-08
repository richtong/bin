# AGENTS.md — Repo Structure and Conventions for AI Agents

This file documents the structure, conventions, and patterns of the `bin`
repository for AI agents (Claude Code, Roo Code, Compass) working in this
codebase.

## Repository Purpose

A collection of cross-platform shell scripts and utilities for installing,
configuring, and managing development environments on macOS and Linux (Ubuntu).
Scripts are primarily authored in Bash 4+ and follow a consistent internal
structure.

## Directory Layout

```text
bin/
├── install-*.sh          # Installation scripts (one tool or category per file)
├── git-submodule.sh      # Git submodule workflows (verbs: pull track push fix reset install hooks add rm)
├── secrets-*.sh          # Encrypted secrets management (Veracrypt + stow)
├── mount-*.sh            # Filesystem mount helpers (eCryptfs, NFS, SSHFS, DMG)
├── veracrypt-*.sh        # VeraCrypt volume lifecycle helpers
├── zfs-*.sh              # ZFS pool and snapshot management
├── docker-*.sh           # Docker machine and registry helpers
├── set-*.sh              # System configuration setters
├── remove-*.sh           # Uninstall / teardown scripts
├── run-*.sh              # Run wrappers for CLI tools (Whisper, Ubuntu, VNC, etc.)
├── create-*.sh           # Provisioning helpers (cloud, ML machines, SSL, etc.)
├── upgrade-*.sh          # Upgrade helpers (Python, Ubuntu release, package managers)
├── *.sh                  # Top-level utility scripts
├── *.py                  # Python utilities (checkaws, install-vim, yaml-to-json, sshd)
├── *.ps1                 # Windows (Chocolatey, Scoop, SSH, Vim)
├── ccr-code              # DEPRECATED: shim (no extension) for claude-squad + ccr (claude-squad disabled)
├── docs/                 # Supplementary documentation (MkDocs source)
├── .github/workflows/    # GitHub Actions (Claude Code review, triage, security)
├── TNE-CONTEXT/          # AI session memory (TNE Compass context files)
├── Makefile              # Build and repo-management targets
├── include.sh            # Shared shell library sourced by most scripts
└── lib-git.sh            # Git utility functions for submodule scripts
```

## Script Header Convention

Every script begins with a shebang and a vim modeline, followed by a short
description comment block:

```bash
#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## <one-line description>
## <optional second line>
##
## @author Rich Tong
## @returns 0 on success
```

- `##` comment lines are the canonical description (used by README.md).
- `#` (single hash) lines are used for inline code comments.
- The first non-modeline `##` line after the shebang is the authoritative
  summary for README.md entries.

## Shared Library (`include.sh`)

Almost every script sources `include.sh` (or `lib-git.sh` for submodule
scripts). Do not re-implement helpers it already provides:

- `package_install` — cross-platform brew/apt/yum installer
- `log_verbose`, `log_warning`, `log_error` — logging with verbosity flags
- `in_os`, `in_linux`, `in_mac` — platform guards
- Common flags: `-h` (help), `-d` (debug), `-v` (verbose), `-n` (dry run)

## Common Flag Pattern

All scripts accept a consistent flag set processed with `getopts`:

| Flag | Meaning                                  |
| ---- | ---------------------------------------- |
| `-h` | Show help and exit                       |
| `-d` | Toggle debug mode (`set -x`)             |
| `-v` | Toggle verbose output                    |
| `-n` | Dry run — print commands, do not execute |
| `-f` | Force — overwrite or hard-reset          |

Scripts that operate on remotes also accept `-l` (origin name) and `-p` (repo
path).

## Package Array Customization

Install scripts use the `+=` append operator on package arrays so callers can
inject additional packages before running the script:

```bash
# Prepend an extra brew package
PACKAGE=(my-tool) ./install-markdown.sh

# Prepend extra Python packages
PYTHON_PACKAGE=(my-py-lib) ./install-markdown.sh
```

The script's own packages are appended to whatever the caller sets, so both
sets are installed in a single pass.

## Naming Conventions

| Pattern                   | Meaning                                         |
| ------------------------- | ----------------------------------------------- |
| `install-<tool>.sh`       | Installs a single tool or category of tools     |
| `install-<tool>.v1.sh`    | Versioned variant (old; prefer unversioned)     |
| `git-submodule.sh <verb>` | Submodule workflow verb (see below)             |
| `secrets-<verb>.sh`       | Secrets lifecycle verb (create, mount, stow, …) |
| `veracrypt-<verb>.sh`     | VeraCrypt volume management                     |
| `zfs-<verb>.sh`           | ZFS dataset/snapshot management                 |
| `run-<tool>.sh`           | Thin wrapper to invoke an installed CLI tool    |
| `set-<thing>.sh`          | Configure or change system state                |
| `remove-<thing>.sh`       | Uninstall or tear down                          |
| `create-<thing>.sh`       | Provision a new resource (cloud VM, cert, etc.) |

## Git Submodule Workflows

All submodule workflows live in one script, `git-submodule.sh <verb>` (default
verb: `pull`). Verbs call each other through the same script:

```text
git-submodule.sh add      ← one-time fork + add
git-submodule.sh push     ← daily: fix, track, pull -R, rebase upstream, push, commit parent
  ├── fix                 ← step 0: auto-fix problems
  ├── track               ← step 1: configure .gitmodules branch tracking
  └── pull -R             ← step 2: init + sync + pull --rebase
git-submodule.sh install  ← distributes Makefiles and workflows (make install-repo)
git-submodule.sh hooks    ← standardize pre-commit hooks across org submodules
git-submodule.sh reset    ← DESTRUCTIVE hard reset + clean
git-submodule.sh rm       ← remove a submodule / change origin
```

The former `git-submodule-*.sh` scripts and their 8 symlink aliases were
removed (no shims). Old → new:

| Old                                                       | New                        |
| --------------------------------------------------------- | -------------------------- |
| `git-submodule-pull.sh`, `-update.sh`                     | `git-submodule.sh pull`    |
| `git-submodule-checkout-default.sh`, `-switch-default.sh` | `git-submodule.sh pull -S` |
| `git-submodule-track.sh`, `-set-branch.sh`                | `git-submodule.sh track`   |
| `git-submodule-sync.sh`, `-commit-push.sh`                | `git-submodule.sh push`    |
| `git-submodule-doctor.sh`, `-detect-and-fix.sh`           | `git-submodule.sh fix`     |
| `git-submodule-reset.sh`, `-clean-all.sh`                 | `git-submodule.sh reset`   |
| `git-submodule-bootstrap.sh`, `-install-lib.sh`           | `git-submodule.sh install` |
| `git-submodule-pre-commit.sh`                             | `git-submodule.sh hooks`   |
| `git-submodule-fork-init.sh`, `-upstream-install.sh`      | `git-submodule.sh add`     |
| `git-submodule-rm.sh`                                     | `git-submodule.sh rm`      |

## AI Tooling Scripts

These scripts are actively maintained for the TNE Compass / Claude Code
workflow:

| Script                | Purpose                                                                       |
| --------------------- | ----------------------------------------------------------------------------- |
| `install-claude.sh`   | Install Claude Code, plugins, MCP servers, and config                         |
| `claude.sh`           | Launch Claude Code with configurable backend providers                        |
| `claude-clean.sh`     | Kill orphaned Claude Code processes                                           |
| `ccr-code`            | DEPRECATED — shim for `claude-squad` → `ccr code` (squad disabled 2026-10-19) |
| `install-tinyclaw.sh` | Deploy TinyClaw (WhatsApp/Telegram/Discord bridge)                            |
| `install-openclaw.sh` | Install OpenClaw MCP bridge for local tool access                             |
| `install-exo.sh`      | Install `exo` distributed AI inference                                        |
| `install-comfyui.sh`  | Install ComfyUI image-generation UI + models                                  |
| `install-models.sh`   | Install Ollama AI models                                                      |
| `install-whisper.sh`  | Install Whisper CLI + speech models                                           |
| `run-whisper.sh`      | Run Whisper transcription                                                     |
| `qwen.sh`             | Run Qwen model via Ollama                                                     |

## GitHub Actions Workflows

Four Claude Code GitHub Actions workflows live in `.github/workflows/`:

| File                  | Trigger                       | Purpose                               |
| --------------------- | ----------------------------- | ------------------------------------- |
| `claude.yml`          | `@claude` comment on issue/PR | General-purpose Claude Code assistant |
| `claude-review.yml`   | PR opened/updated             | Automated PR code review              |
| `claude-security.yml` | Push / PR                     | Security-focused code scanning        |
| `claude-triage.yml`   | Issue opened                  | Automatic issue triage and labelling  |

These are distributed to all submodules by `git-submodule.sh install` via
`make install-repo`.

## TNE-CONTEXT

The `TNE-CONTEXT/` directory contains session memory files used by TNE Compass
(Claude Code with the TNE plugin). Key files:

| File                            | Contents                                    |
| ------------------------------- | ------------------------------------------- |
| `TNE-CONTEXT/productContext.md` | Project goals, scope, and feature decisions |
| `TNE-CONTEXT/activeContext.md`  | Current focus area and in-progress tasks    |
| `TNE-CONTEXT/progress.md`       | Completed tasks with timestamps             |
| `TNE-CONTEXT/decisionLog.md`    | Architecture decisions and rationale        |
| `TNE-CONTEXT/systemPatterns.md` | Recurring patterns and conventions          |
| `TNE-CONTEXT/devPrompts.md`     | Audit log of all AI session prompts         |
| `TNE-CONTEXT/cto/`              | CTO-role output files (design decisions)    |

Agents should read `TNE-CONTEXT/activeContext.md` and `progress.md` at session
start to understand current state. Write decisions to `decisionLog.md` and
completed work to `progress.md` immediately after each task.

## Adding a New Script

1. Copy the header block from an existing script.
2. Use `source "$(dirname "$0")/include.sh"` to get shared helpers.
3. Name the file following the patterns in the table above.
4. Add a `### \`script-name.sh\``entry to`README.md`in alphabetical order,
using the first`##` description line as the summary.
5. Run `make install-repo` (or `git-submodule.sh install`) to propagate any
   Makefile or workflow changes.

## Rule: Shell Config Fixes Must Mirror the Installer

**r-bin-config-sync**: Any change to a user config file (`.zshrc`, `.bashrc`,
`.gitconfig`, `~/.config/**`, etc.) that fixes a bug or tunes behaviour **must
also be reflected in the corresponding `install-*.sh` script** in this repo.

The purpose of `bin/` is to reproduce a correct environment on a naked machine.
If `.zshrc` diverges from what `install-zsh.sh` would generate, the next fresh
install will re-introduce the bug.

**Workflow for every config fix:**

1. Apply the fix to the live config file (e.g. `~/.zshrc`).
2. Find the `install-*.sh` that originally wrote that section (grep for the
   marker string or the config key).
3. Apply the equivalent fix there — either guard the generated snippet, change
   the variable, or add a `config_add` block with the corrected content.
4. Add a comment in `install-*.sh` referencing the bug (link to `BUGS.md` or
   a commit message) so future readers know why the guard exists.

**Example**: the `1password` omz plugin triggers biometric auth in non-interactive
login shells (see `~/ws/git/src/sys/tne-plugins/BUGS.md`). The live `.zshrc` fix
adds `[[ -o interactive ]]`; the matching change in `install-zsh.sh` removes
`1password` from `PLUGIN+=()` and appends a guarded `zinit snippet OMZP::1password`
via a separate `config_add`.

## Modifying Existing Scripts

Use **TNE Compass** (`/p-cto-eco1-add-feature`) to document the decision before
modifying a script. The rationale is captured in `TNE-CONTEXT/cto/` for audit.

## Pre-commit and Pre-push Hooks

The repo uses pre-commit for linting. Key hooks configured in
`.pre-commit-config.yaml`:

- `shellcheck` — shell script linting
- `markdownlint-cli2` — Markdown linting
- `prettier` — Markdown formatting
- `detect-secrets` — prevent credential commits

A **pre-push** hook auto-updates documentation with Claude before every push:
it runs Claude Code to refresh `README.md` and `AGENTS.md` from the current
script headers and repo structure, then amends the commit if files changed.

Run `pre-commit run --all-files` before pushing, or let `p-cco7-commit-push`
handle it automatically.
