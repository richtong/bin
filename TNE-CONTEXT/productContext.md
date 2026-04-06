# Product Context

<!-- cai45 @ 2026-04-06 05:26 UTC -->

- _(discovery | 2026-04-01)_ **LazyVim Extras Configuration via lazyvim.json**
  LazyVim extras can be enabled programmatically by editing lazyvim.json's extras array or via :LazyExtras command.
- _(discovery | 2026-04-01)_ **Deprecated LazyVim AI Extras Identified**
  ai.codeium, supermaven-nvim, and avante.nvim extras are broken or unmaintained; use Sidekick, claudecode, or CopilotChat instead.
- _(discovery | 2026-04-01)_ **AI Coding Plugins for LazyVim Research**
  Identified top AI coding plugins: CodeCompanion, Sidekick, Avante.nvim, Claude Code, and Blink.cmp with Codeium.
- _(discovery | 2026-04-01)_ **Existing Neovim Installation Script Analysis**
  install-nvim.sh automates Neovim and LazyVim setup with all required dependencies.
- _(discovery | 2026-04-01)_ **LazyVim Installation Prerequisites**
  LazyVim requires Neovim 0.9.0+, LuaJIT, Git 2.19+, Nerd Font, ripgrep, and fzf.
- _(change | 2026-03-22)_ **Added Claude Code environment bootstrap documentation**
  Documented install-claude.sh as primary bootstrap for TNE Compass environment setup
- _(discovery | 2026-03-12)_ **workflow.base is a directory containing multiple workflow templates**
  Template directory holds dependabot.automerge.workflow.yaml and lint.workflow.yaml for distribution to projects
- _(discovery | 2026-03-04)_ **Inventory of pre-commit configuration files across repository structure**
  Found 38 pre-commit config files across app, marketing, resources, system, and user directories requiring template updates
- _(discovery | 2026-03-04)_ **Markdownlint-cli2 configuration structure examined**
  Markdownlint-cli2 hook uses DavidAnson repo v0.17.2 with pinned Node version 22.12.0
- _(discovery | 2026-03-04)_ **Standard .pre-commit-config.yaml files identified across 40 repositories**
  40 active pre-commit configuration files found spanning app, sys, mktg, res, lib, user, and bin directories
- _(discovery | 2026-03-04)_ **Pre-commit configuration files located across ~/.src directory**
  Found 10 pre-commit yaml files distributed across lib and sys subdirectories
- _(discovery | 2026-03-04)_ **Identified rbubley/mirrors-prettier as active pre-commit hook for prettier v3.8.1**
  Original pre-commit/mirrors-prettier is archived; rbubley fork tracks stable releases with latest v3.8.1
- _(discovery | 2026-03-04)_ **Markdown linting configured with markdownlint-cli2 in pre-commit hooks**
  Pre-commit configuration uses markdownlint-cli2 v0.17.2 with Node.js 22.12.0 for markdown validation
- _(discovery | 2026-03-04)_ **Pre-commit tooling installation across development environments**
  Install scripts configure pre-commit in zsh environment and git-tools setup
- _(discovery | 2026-02-27)_ **git-submodule-commit-push.sh uses add_all_safe which already stages untracked files**
  Script already implements git add -A to stage all changes including untracked files with orphan gitlink protection
- _(discovery | 2026-02-27)_ **OrbStack CLI Command Structure Explored**
  orbctl and orb are interchangeable commands for managing OrbStack and Linux machines
- _(discovery | 2026-02-27)_ **OrbStack Status Check Commands Tested**
  Verified orbctl status, docker info, and orb list commands for OrbStack health verification
- _(discovery | 2026-02-27)_ **OrbStack Installation Section Located in Docker Alternatives Script**
  Script installs OrbStack via Homebrew cask with automatic Docker CLI compatibility on macOS
- _(discovery | 2026-02-27)_ **Git submodule utility scripts located in bin directory**
  Multiple git submodule management scripts found including git-submodule-commit-push.sh which handles commit and push operations
- _(discovery | 2026-02-27)_ **Repository contains collection of utility shell scripts and tools**
  Directory /Users/rich/ws/git/src/bin holds 30+ administrative and development automation scripts
- _(discovery | 2026-02-27)_ **Git submodule foreach confirms no submodules exist in repository**
  Detailed status check shows only one modified file and zero submodule directories to iterate over
- _(discovery | 2026-02-27)_ **Repository previously had submodules that were removed**
  Recent commit history shows submodules were archived and removed, explaining absence of .gitmodules file
- _(discovery | 2026-02-27)_ **Container system start supports --enable-kernel-install flag**
  Apple Container CLI provides --enable-kernel-install option to bypass interactive kernel installation prompt
