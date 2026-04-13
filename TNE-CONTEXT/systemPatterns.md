# System Patterns

<!-- cai45 @ 2026-04-06 05:26 UTC -->

- _(refactor | 2026-04-01)_ **Standardized error handling in config_add_json function**
  Applied explicit if-then-else pattern to config_add_json, matching config_mark refactoring
- _(refactor | 2026-04-01)_ **Improved error handling in config_mark JSON processing**
  Converted shell && || chain to explicit if-then-else for better error handling clarity
- _(discovery | 2026-04-01)_ **Code reuse analysis reveals inconsistent JSON config update patterns**
  Agent review identified three different atomic write patterns and mixed jq merge/property-set usage across install scripts
- _(refactor | 2026-04-01)_ **Shell script standardization and idempotent config management improvements**
  Converted install-jupyter.sh, install-nvim.sh, install-tinyclaw.sh to space indentation; added idempotent config updates
- _(refactor | 2026-04-01)_ **Shell script indentation standardization and plugin drift auto-repair**
  claude.sh and install-ai.sh refactored to use spaces; added automatic plugin/marketplace restoration on startup
- _(feature | 2026-04-01)_ **JSON Array Addition Function config_add_json**
  Added config_add_json function to idempotently append values to JSON arrays, mirroring config_add pattern.
- _(feature | 2026-04-01)_ **JSON File Support in config_mark Function**
  Enhanced config_mark to handle JSON files using \_managed_by metadata array instead of comments.
- _(discovery | 2026-03-12)_ **git-submodule-bootstrap.sh orchestrates template distribution to all submodules**
  Script runs make install-repo and install-pre-commit across all git submodules to distribute workflow files
- _(discovery | 2026-03-12)_ **install-repo target uses template/file mapping for workflow distribution**
  Makefile template system maps workflow.base to .github/workflows using rsync with conditional updates
- _(discovery | 2026-03-12)_ **include.mk contains workflow file distribution automation**
  Makefile logic automatically copies workflow.full.gha.yaml to .github/workflows directories in projects
- _(discovery | 2026-03-12)_ **git-submodule-bootstrap.sh handles .github/workflows setup**
  Identified bin script that manages .github/workflows directory during submodule bootstrapping
- _(discovery | 2026-03-04)_ **Pre-commit configuration propagation mechanism found in include.mk**
  Install-repo target copies pre-commit-config.full.yaml from lib to .pre-commit-config.yaml across repositories
- _(discovery | 2026-03-04)_ **Makefile includes lib automation via include.mk and include.tne.mk files**
  App-mike Makefile includes $(INCLUDE_DIRS)/include.mk and include.tne.mk from lib directory for shared targets
- _(discovery | 2026-03-04)_ **Make targets included from lib automation via Makefile comments**
  Four app Makefiles reference install-repo and install-pre-commit targets via lib automation includes
- _(discovery | 2026-03-04)_ **Three Makefile variants discovered in lib directory**
  Lib directory contains Makefile, Makefile.base, and Makefile.lite defining repository configuration targets
- _(discovery | 2026-03-04)_ **Makefile-based automation system for submodule configuration propagation**
  Script orchestrates make install-repo and install-pre-commit across git submodules with force and dry-run capabilities
- _(discovery | 2026-03-04)_ **Makefile-based pre-commit installation system discovered**
  Git-submodule-install-lib.sh orchestrates make install-repo and install-pre-commit targets to propagate configurations across submodules
- _(discovery | 2026-03-04)_ **Pre-commit management script identified in bin directory**
  Git-submodule-install-lib.sh script found containing pre-commit configuration automation logic

<!-- delta merge @ 2026-04-10 11:45 UTC -->

- _(discovery | 2026-04-06)_ **install-vscode.sh Uses config_edit_json for Settings Merge Pattern**
  VS Code settings configured with jq merge operator preserving user overrides across VSCodium, Code, and Compass
- _(discovery | 2026-04-06)_ **install-claude.sh Uses New JSON Helper Functions for CCR Configuration**
  Claude Code Router config managed with config_edit_json and config_upsert_json enabling idempotent provider and router setup
- _(discovery | 2026-04-06)_ **JSON write operations cataloged across three installation scripts**
  Agent identified all JSON write locations and recommended appropriate lib-config.sh functions for each case.
- _(discovery | 2026-04-06)_ **JSON syntax error found in install-karabiner-elements.sh**
  Missing comma in JSON configuration between right_command and f1 properties causes invalid JSON structure.
- _(discovery | 2026-04-06)_ **install-claude.sh Step 5 writes CCR config as monolithic heredoc with FORCE-based overwrite**
  Current implementation uses printf + cat heredoc for entire 70-line JSON config with all-or-nothing replacement logic
- _(discovery | 2026-04-06)_ **install-nvim.sh uses config_add_json for LazyVim extras configuration**
  Script demonstrates idiomatic pattern: config_mark followed by loop calling config_add_json for array population
- _(discovery | 2026-04-06)_ **17 install scripts reference JSON files for configuration management**
  Scripts including install-claude.sh, install-nvim.sh, and install-ai.sh work with JSON configs
- _(discovery | 2026-04-06)_ **No install scripts use direct shell commands for JSON file generation**
  Grep across 100+ install scripts found zero instances of cat/echo/printf redirected to .json files
- _(discovery | 2026-04-06)_ **config_add_json implementation uses idempotent array append with atomic writes**
  Function uses jq with index check and temp file pattern for safe idempotent JSON array updates
- _(discovery | 2026-04-06)_ **Configuration file management utility functions in lib-config.sh**
  lib-config.sh provides layered utilities config_sudo, config_touch, and config_add_json for safe config file operations
- _(discovery | 2026-04-06)_ **Claude Code Router multi-provider configuration in install-claude.sh Step 5**
  Step 5 creates dashscope transformer plugin and writes CCR config with 6 providers and context-based routing
- _(discovery | 2026-04-06)_ **lib-config.sh provides config_add_json for idempotent JSON array updates**
  config_add_json mirrors config_mark/config_add pattern but for JSON files with array manipulation
- _(discovery | 2026-04-06)_ **install-claude.sh uses two different JSON config strategies**
  CCR config uses wholesale write with skip logic; settings.json uses proper jq merge
- _(discovery | 2026-04-01)_ **Identified merge conflicts in open dependency update PRs**
  Three Dependabot PRs have conflicting merge status requiring manual resolution
- _(discovery | 2026-04-01)_ **Efficiency review identifies redundant jq invocations and validates atomic write pattern**
  Agent found config_add_json uses 3 jq calls collapsible to 1 and install-tinyclaw.sh redundantly writes workspace.path on first run
- _(discovery | 2026-04-01)_ **Code quality review reveals safety issues in JSON config handling**
  Agent identified silent data loss when jq fails and leaky abstractions requiring callers to know file format
- _(discovery | 2026-04-01)_ **Code reuse analysis reveals inconsistent JSON config update patterns**
  Agent review identified three different atomic write patterns and mixed jq merge/property-set usage across install scripts
- _(discovery | 2026-04-01)_ **Comprehensive JSON Manipulation Audit via Agent Analysis**
  Agent analyzed all bin scripts, identified 6 with JSON operations; 3 strong candidates for library refactoring.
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
- _(discovery | 2026-03-22)_ **Verified end of README.md install script documentation**
  Confirmed final script entries in README.md complete at line 881
- _(discovery | 2026-03-22)_ **Identified duplicate text in README.md**
  Found duplicate Chocolatey package manager description after install-claude.sh entry
- _(discovery | 2026-03-22)_ **Verified install-choco.ps1 documentation location**
  Confirmed install-choco.ps1 entry exists at line 454 in README.md
- _(discovery | 2026-03-22)_ **Located documentation insertion points for install scripts**
  Searched README.md for install-chezmoi, install-cms, install-claude, and install-comfy script references
- _(discovery | 2026-03-12)_ **git-submodule-bootstrap.sh orchestrates template distribution to all submodules**
  Script runs make install-repo and install-pre-commit across all git submodules to distribute workflow files
- _(discovery | 2026-03-12)_ **workflow.base is a directory containing multiple workflow templates**
  Template directory holds dependabot.automerge.workflow.yaml and lint.workflow.yaml for distribution to projects
- _(discovery | 2026-03-12)_ **install-repo target uses template/file mapping for workflow distribution**
  Makefile template system maps workflow.base to .github/workflows using rsync with conditional updates
- _(discovery | 2026-03-12)_ **include.mk contains workflow file distribution automation**
  Makefile logic automatically copies workflow.full.gha.yaml to .github/workflows directories in projects
- _(discovery | 2026-03-12)_ **git-submodule-bootstrap.sh handles .github/workflows setup**
  Identified bin script that manages .github/workflows directory during submodule bootstrapping
- _(discovery | 2026-03-04)_ **Inventory of pre-commit configuration files across repository structure**
  Found 38 pre-commit config files across app, marketing, resources, system, and user directories requiring template updates
- _(discovery | 2026-03-04)_ **Pre-commit config propagation verification shows incomplete update**
  Search for prettier mirror update reveals only bin directory received configuration change while submodules remain unchanged
- _(discovery | 2026-03-04)_ **Pre-commit configuration propagation mechanism found in include.mk**
  Install-repo target copies pre-commit-config.full.yaml from lib to .pre-commit-config.yaml across repositories
- _(discovery | 2026-03-04)_ **Makefile includes lib automation via include.mk and include.tne.mk files**
  App-mike Makefile includes $(INCLUDE_DIRS)/include.mk and include.tne.mk from lib directory for shared targets
- _(discovery | 2026-03-04)_ **Make targets included from lib automation via Makefile comments**
  Four app Makefiles reference install-repo and install-pre-commit targets via lib automation includes
- _(discovery | 2026-03-04)_ **Pre-commit installation targets absent across entire workspace**
  Install-repo and install-pre-commit targets not found in any Makefile throughout /Users/rich/ws/git/src
- _(discovery | 2026-03-04)_ **Main lib Makefile also lacks pre-commit installation targets**
  Install-repo and install-pre-commit targets not found in lib/Makefile either
- _(discovery | 2026-03-04)_ **Makefile.base does not contain pre-commit installation targets**
  Expected install-repo and install-pre-commit targets not found in Makefile.base template
- _(discovery | 2026-03-04)_ **Three Makefile variants discovered in lib directory**
  Lib directory contains Makefile, Makefile.base, and Makefile.lite defining repository configuration targets
- _(discovery | 2026-03-04)_ **Makefile-based automation system for submodule configuration propagation**
  Script orchestrates make install-repo and install-pre-commit across git submodules with force and dry-run capabilities
- _(discovery | 2026-03-04)_ **Pre-commit tooling installation across development environments**
  Install scripts configure pre-commit in zsh environment and git-tools setup
- _(discovery | 2026-03-04)_ **Makefile-based pre-commit installation system discovered**
  Git-submodule-install-lib.sh orchestrates make install-repo and install-pre-commit targets to propagate configurations across submodules
- _(discovery | 2026-03-04)_ **Pre-commit management script identified in bin directory**
  Git-submodule-install-lib.sh script found containing pre-commit configuration automation logic
- _(discovery | 2026-03-04)_ **Configuration drift extends to Node versions and exclusion patterns**
  App-mary uses newest versions (markdownlint-cli2 v0.21.0, Node 22.13.0) plus custom exclusions for TNE-CONTEXT and .claude directories
- _(discovery | 2026-03-04)_ **Version drift detected across pre-commit configurations**
  App directory uses older hook versions than root: markdownlint-cli2 v0.15.0 vs v0.17.2, gitlint v0.18.0 vs v0.19.1
- _(discovery | 2026-03-04)_ **Markdownlint-cli2 configuration structure examined**
  Markdownlint-cli2 hook uses DavidAnson repo v0.17.2 with pinned Node version 22.12.0
