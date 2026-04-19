# Product Context

## Purpose

`bin` is the TNE developer environment bootstrap repository. It provides idempotent shell scripts for setting up a complete TNE development workstation from scratch.

## What It Is

A collection of `install-*.sh` scripts, each scoped to one tool or system:

| Script                           | Purpose                                                              |
| -------------------------------- | -------------------------------------------------------------------- |
| `install-claude.sh`              | Claude Code + Claude Code Router (CCR) multi-provider config         |
| `install-git-tools.sh`           | Git tooling, gh CLI extensions, Blacksmith RUNNER_LABEL org variable |
| `install-vscode.sh`              | VS Code settings merge (user keys win)                               |
| `install-karabiner-elements.sh`  | Keyboard profile upsert                                              |
| `install-ai.sh`                  | Comprehensive AI tooling stack                                       |
| `install-docker-alternatives.sh` | OrbStack and container system start                                  |
| `install-tne.sh`                 | TNE-specific setup (new — in progress)                               |
| `install-mise.sh`                | mise version manager                                                 |
| `install-markdown.sh`            | Markdown tooling                                                     |

## Design Goals

1. **Idempotent** — safe to re-run; existing user config keys always win
2. **Composable** — each script is self-contained; can run individually or as a sequence
3. **Documented** — README.md covers setup guides, decision tables, and workflow patterns for each major integration
4. **Org-aware** — installs that require org-admin rights (e.g., `RUNNER_LABEL`) fail gracefully with manual fallback instructions

## Users

TNE engineers setting up new machines or configuring new repositories. Scripts target macOS (Darwin) with bash 4+.

## Success Metrics

- New developer machine fully configured in one pass
- Re-runs do not overwrite user customizations
- All pre-commit hooks (shellcheck, shfmt, markdownlint-cli2, prettier, gitlint) pass on every commit
