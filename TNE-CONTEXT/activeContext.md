# Active Context

<!-- cai45 @ 2026-04-06 05:26 UTC -->

- _(change | 2026-04-01)_ **Requested Dependabot rebase for conflicting dependency PRs**
  Triggered automated rebase for three dependency update PRs with merge conflicts
- _(discovery | 2026-04-01)_ **Identified merge conflicts in open dependency update PRs**
  Three Dependabot PRs have conflicting merge status requiring manual resolution
- _(change | 2026-04-01)_ **Deleted merged GitHub Actions feature branches**
  Removed two stale remote branches already merged into main for repository cleanup
- _(feature | 2026-04-01)_ **Refactored install scripts to use idempotent JSON configuration pattern**
  Four install scripts now use config_mark and jq merge to preserve user edits per Law XI-B
- _(feature | 2026-04-01)_ **Documented Law XI-B for safe configuration file handling**
  Added coding principle prohibiting config file overwrites with required idempotent patterns
- _(feature | 2026-04-01)_ **Added JSON file support to configuration management library**
  config_mark and config_add_json now handle JSON/JSONC files with atomic writes and proper error handling
- _(refactor | 2026-04-01)_ **Standardized error handling in config_add_json function**
  Applied explicit if-then-else pattern to config_add_json, matching config_mark refactoring
- _(refactor | 2026-04-01)_ **Improved error handling in config_mark JSON processing**
  Converted shell && || chain to explicit if-then-else for better error handling clarity
- _(refactor | 2026-04-01)_ **Eliminated redundant workspace.path update on first run in install-tinyclaw.sh**
  Moved unconditional jq update into else block so it only runs when settings.json already exists
- _(bugfix | 2026-04-01)_ **Fixed config_add_json data loss bug and improved efficiency from 3 jq calls to 1**
  Replaced unsafe multi-step jq pattern with atomic write and consolidated array init/append using //= operator
- _(bugfix | 2026-04-01)_ **Fixed data loss bug in config_mark JSON branch with atomic write pattern**
  Replaced unsafe echo redirect with mktemp + atomic mv to prevent file destruction when jq fails
- _(discovery | 2026-04-01)_ **Efficiency review identifies redundant jq invocations and validates atomic write pattern**
  Agent found config_add_json uses 3 jq calls collapsible to 1 and install-tinyclaw.sh redundantly writes workspace.path on first run
- _(discovery | 2026-04-01)_ **Code quality review reveals safety issues in JSON config handling**
  Agent identified silent data loss when jq fails and leaky abstractions requiring callers to know file format
- _(discovery | 2026-04-01)_ **Code reuse analysis reveals inconsistent JSON config update patterns**
  Agent review identified three different atomic write patterns and mixed jq merge/property-set usage across install scripts
- _(refactor | 2026-04-01)_ **Shell script standardization and idempotent config management improvements**
  Converted install-jupyter.sh, install-nvim.sh, install-tinyclaw.sh to space indentation; added idempotent config updates
- _(refactor | 2026-04-01)_ **Shell script indentation standardization and plugin drift auto-repair**
  claude.sh and install-ai.sh refactored to use spaces; added automatic plugin/marketplace restoration on startup
- _(discovery | 2026-04-01)_ **Comprehensive JSON Manipulation Audit via Agent Analysis**
  Agent analyzed all bin scripts, identified 6 with JSON operations; 3 strong candidates for library refactoring.
- _(refactor | 2026-04-01)_ **Refactored LazyVim Extras Configuration to Use Library Functions**
  Replaced manual jq manipulation with config_mark and config_add_json library functions for cleaner code.

<!-- delta merge @ 2026-04-10 11:45 UTC -->

- _(refactor | 2026-04-06)_ **Committed Installation Scripts Refactoring to Use JSON Helper Functions**
  Three installation scripts converted from heredoc JSON overwrites to idempotent jq-based helpers with net reduction of 12 lines
- _(refactor | 2026-04-06)_ **Consolidated Shellcheck Directive with Inline Explanation**
  Combined shellcheck disable directive and explanation into single compact line before config_edit_json call
- _(refactor | 2026-04-06)_ **Simplified Shellcheck Comment to Inline Documentation in install-vscode.sh**
  Replaced shellcheck disable/enable directives with concise inline comment explaining jq variable reference
- _(refactor | 2026-04-06)_ **Refined Shellcheck Suppression Pattern to Per-Line Directives**
  Replaced block-level SC2016 suppression with granular per-line directives for each JSON config call containing dollar signs
- _(refactor | 2026-04-06)_ **Build Configuration Refactored in lib Repository**
  Moved logic from include.hugo.mk to lib-config.sh, simplifying Makefile includes with net reduction of 20 lines
- _(refactor | 2026-04-06)_ **Installation Scripts Simplified and TNE-CONTEXT Documentation Updated**
  Refactored three installation scripts and updated five TNE-CONTEXT documentation files with net reduction of 28 lines
- _(refactor | 2026-04-06)_ **Refactored install-vscode.sh to use config_edit_json with merge semantics**
  Replaced config_add with config_edit_json using jq merge pattern preserving existing user settings while adding defaults.
- _(refactor | 2026-04-06)_ **Refactored install-karabiner-elements.sh to use config_upsert_json**
  Replaced 31 lines of grep check and cat append with single config_upsert_json call, fixing JSON syntax error.
- _(refactor | 2026-04-01)_ **Standardized error handling in config_add_json function**
  Applied explicit if-then-else pattern to config_add_json, matching config_mark refactoring
- _(refactor | 2026-04-01)_ **Improved error handling in config_mark JSON processing**
  Converted shell && || chain to explicit if-then-else for better error handling clarity
- _(refactor | 2026-04-01)_ **Eliminated redundant workspace.path update on first run in install-tinyclaw.sh**
  Moved unconditional jq update into else block so it only runs when settings.json already exists
- _(refactor | 2026-04-01)_ **Shell script standardization and idempotent config management improvements**
  Converted install-jupyter.sh, install-nvim.sh, install-tinyclaw.sh to space indentation; added idempotent config updates
- _(refactor | 2026-04-01)_ **Shell script indentation standardization and plugin drift auto-repair**
  claude.sh and install-ai.sh refactored to use spaces; added automatic plugin/marketplace restoration on startup
- _(refactor | 2026-04-01)_ **Refactored LazyVim Extras Configuration to Use Library Functions**
  Replaced manual jq manipulation with config_mark and config_add_json library functions for cleaner code.

<!-- session @ 2026-04-15 shell-profile-fixes -->

- _(bugfix | 2026-04-15)_ **Fixed argcomplete missing in non-login shells**
  Migrated `python-argcomplete` from brew (deprecated formula) to `pipx install argcomplete`; `register-python-argcomplete` now lives in `~/.local/bin` via pipx bin dir
- _(bugfix | 2026-04-15)_ **Fixed `~/.local/bin` missing from PATH in non-login shells**
  Added `_PROFILE_SOURCED` guard to `.bashrc` so non-login shells (Claude Code, pipenv, subshells) source `.profile` exactly once, picking up `brew shellenv` and `~/.local/bin` PATH
- _(bugfix | 2026-04-15)_ **Fixed p10k instant prompt warning from argcomplete in zsh**
  Moved `register-python-argcomplete` eval to after `compinit` in `.zshrc`; `compdef` requires `compinit` to have run first
- _(bugfix | 2026-04-15)_ **Fixed Warp DCS escape sequence firing in non-Warp terminals**
  Added `TERM_PROGRAM=WarpTerminal` guard to Warp auto-warpify line in `install-ai.sh`; previously fired in iTerm2/Terminal whenever Warp.app was installed, causing p10k instant prompt warning
- _(change | 2026-04-15)_ **Updated install-python.sh: argcomplete via pipx**
  Removed `python-argcomplete` from brew PACKAGE array (deprecated), added `argcomplete` to PIPX_PACKAGE with explanatory comments
- _(change | 2026-04-15)_ **Documented shell profile chain in pre-install.sh and README.md**
  Added extensive comments in `pre-install.sh` explaining login vs non-login shell chain and `_PROFILE_SOURCED` guard; added "Shell Profile Chain" section to README.md
- _(change | 2026-04-15)_ **Committed and pushed all shell profile fixes**
  bin: fa8d1aa fix(warp) TERM_PROGRAM guard, lib: 7d63f72 docs(lib-config) rewrite, src: cb9bdd1 chore(submodules) update bin, dotfiles: 92f5f14 fix(zshrc) Warp TERM_PROGRAM guard
