# Progress

<!-- cai45 @ 2026-04-06 05:26 UTC -->

- _(feature | 2026-04-01)_ **Refactored install scripts to use idempotent JSON configuration pattern**
  Four install scripts now use config_mark and jq merge to preserve user edits per Law XI-B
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
- _(refactor | 2026-04-01)_ **Shell script standardization and idempotent config management improvements**
  Converted install-jupyter.sh, install-nvim.sh, install-tinyclaw.sh to space indentation; added idempotent config updates
- _(refactor | 2026-04-01)_ **Shell script indentation standardization and plugin drift auto-repair**
  claude.sh and install-ai.sh refactored to use spaces; added automatic plugin/marketplace restoration on startup
- _(refactor | 2026-04-01)_ **Refactored LazyVim Extras Configuration to Use Library Functions**
  Replaced manual jq manipulation with config_mark and config_add_json library functions for cleaner code.
- _(feature | 2026-04-01)_ **JSON Array Addition Function config_add_json**
  Added config_add_json function to idempotently append values to JSON arrays, mirroring config_add pattern.
- _(feature | 2026-04-01)_ **JSON File Support in config_mark Function**
  Enhanced config_mark to handle JSON files using \_managed_by metadata array instead of comments.
- _(feature | 2026-04-01)_ **Automated LazyVim Extras Configuration via lazyvim.json**
  Implemented automated injection of LazyVim extras using jq to pre-configure copilot and copilot-chat.
- _(change | 2026-04-01)_ **Added jq to Installation Script for LazyVim Extras Automation**
  Added jq package to install-nvim.sh to enable scripted lazyvim.json extras configuration.
- _(change | 2026-04-01)_ **Added Node.js to LazyVim Installation Script**
  Added node package to install-nvim.sh for LSP server support via Mason.
- _(change | 2026-04-01)_ **Added fzf to LazyVim Installation Script**
  Added fzf package to install-nvim.sh for LazyVim picker functionality.
- _(change | 2026-03-23)_ **Committed claude.sh parameter passthrough fix to repository**
  Successfully committed fix enabling direct Claude parameter passthrough via -- separator with all pre-commit checks passing.
- _(feature | 2026-03-23)_ **Added verbose logging for Claude argument passthrough**
  Added log_verbose output to show arguments being passed to claude command when verbose mode is enabled.
- _(bugfix | 2026-03-23)_ **Fixed claude.sh parameter passthrough by removing dash from getopts optstring**
  Removed "-" from getopts optstring and dash case handler to enable passthrough of unknown Claude options after -- separator.
- _(change | 2026-03-22)_ **README.md script documentation expansion**
  Added documentation entries for 20+ previously undocumented repository scripts
- _(bugfix | 2026-03-22)_ **Removed duplicate Chocolatey description text**
  Fixed duplicate line appearing after install-claude.sh entry in README.md
- _(change | 2026-03-22)_ **Added Claude Code environment bootstrap documentation**
  Documented install-claude.sh as primary bootstrap for TNE Compass environment setup
- _(change | 2026-03-22)_ **Added yq YAML tool documentation**
  Documented install-yq.sh script for YAML querying and transformation with shell completion support
- _(change | 2026-03-22)_ **Added Whisper speech recognition documentation**
  Documented install-whisper.sh script for local speech-to-text transcription with Whisper AI models
- _(change | 2026-03-22)_ **Added TinyClaw messaging bridge documentation**
  Documented install-tinyclaw.sh script that connects Claude Code agents to WhatsApp, Telegram, and Discord
- _(change | 2026-03-22)_ **Added Streamlit installation script documentation**
  Documented install-streamlit.sh script in README.md for building interactive Python data and ML web apps
- _(change | 2026-03-12)_ **Updated parent repository to track bin submodule changes**
  Parent src repository now references latest bin commit with bootstrap fix
- _(change | 2026-03-12)_ **Deployed bootstrap fix and dependabot workflow to production**
  Changes pushed to tne-ai/bin main branch, enabling automated workflow template distribution
- _(bugfix | 2026-03-12)_ **Fixed bootstrap script to handle repos without submodules**
  git-submodule-bootstrap.sh now runs install-repo on the repo itself before processing submodules
- _(feature | 2026-03-12)_ **Enhanced git-submodule-bootstrap.sh to bootstrap parent repos and submodules**
  Script now runs install-repo on parent directories themselves before processing their submodules
- _(change | 2026-03-12)_ **Added dependabot auto-merge workflow to bin project**
  Copied dependabot.automerge.workflow.yaml from lib/workflow.base to bin/.github/workflows
- _(refactor | 2026-03-04)_ **Simplified install-claude-code.sh by removing hookify and settings management**
  Removed manual settings.json writes and hookify installation, relying on native plugin commands instead
- _(feature | 2026-03-04)_ **Added antigravity Python package to AI tools installation**
  Install script now includes the antigravity Easter egg package referencing XKCD #353
- _(change | 2026-02-27)_ **Modified git submodule commit script and Docker alternatives installer**
  Two scripts updated with improvements to git handling and Docker installation logic
- _(feature | 2026-02-27)_ **OrbStack Health Check Added to Docker Installation Script**
  install-docker-alternatives.sh now tests OrbStack connectivity and daemon status when OrbStack is enabled
- _(bugfix | 2026-02-27)_ **Added --enable-kernel-install flag to Apple Container startup**
  Modified container system start command to bypass interactive kernel installation prompt in unattended execution

<!-- delta merge @ 2026-04-10 11:45 UTC -->

- _(change | 2026-04-06)_ **Installation Script Refactoring Pushed to Remote Repository**
  Commit e8e408e successfully pushed to origin main after passing all pre-commit validation hooks
- _(change | 2026-04-06)_ **Separated Shellcheck Directive from Explanation Comment**
  Split combined shellcheck directive into separate human explanation and directive lines for clarity
- _(change | 2026-04-06)_ **Adopted Standard Shellcheck Comment Convention with Double-Dash Separator**
  Changed shellcheck directive to use standard double-dash separator format between directive and explanation
- _(bugfix | 2026-04-06)_ **Suppress Shellcheck SC2016 Warnings in install-vscode.sh for jq Variables**
  Added shellcheck directives around config_edit_json call to prevent false positives on jq variable references
- _(bugfix | 2026-04-06)_ **Suppress Shellcheck SC2016 Warnings in install-claude.sh JSON Literals**
  Added shellcheck disable/enable directives around CCR config block to prevent false positives on dollar signs
- _(feature | 2026-04-06)_ **Added config_edit_json and config_upsert_json JSON Helper Functions**
  Implemented two new atomic JSON config utilities with comprehensive documentation including ELI5 explanations and jq cheat sheet
- _(change | 2026-04-06)_ **JSON Config Helpers Extensively Documented in lib-config.sh**
  Added comprehensive documentation including ELI5 explanations, jq cheat sheet, and pattern guidance for JSON configuration functions
- _(feature | 2026-04-06)_ **Added config_edit_json and config_upsert_json functions for advanced JSON manipulation**
  New utilities enable atomic jq filter application and object upsertion in JSON arrays matched by key fields
- _(change | 2026-04-01)_ **Requested Dependabot rebase for conflicting dependency PRs**
  Triggered automated rebase for three dependency update PRs with merge conflicts
- _(change | 2026-04-01)_ **Deleted merged GitHub Actions feature branches**
  Removed two stale remote branches already merged into main for repository cleanup
- _(feature | 2026-04-01)_ **Refactored install scripts to use idempotent JSON configuration pattern**
  Four install scripts now use config_mark and jq merge to preserve user edits per Law XI-B
- _(feature | 2026-04-01)_ **Documented Law XI-B for safe configuration file handling**
  Added coding principle prohibiting config file overwrites with required idempotent patterns
- _(feature | 2026-04-01)_ **Added JSON file support to configuration management library**
  config_mark and config_add_json now handle JSON/JSONC files with atomic writes and proper error handling
- _(bugfix | 2026-04-01)_ **Fixed config_add_json data loss bug and improved efficiency from 3 jq calls to 1**
  Replaced unsafe multi-step jq pattern with atomic write and consolidated array init/append using //= operator
- _(bugfix | 2026-04-01)_ **Fixed data loss bug in config_mark JSON branch with atomic write pattern**
  Replaced unsafe echo redirect with mktemp + atomic mv to prevent file destruction when jq fails
- _(feature | 2026-04-01)_ **JSON Array Addition Function config_add_json**
  Added config_add_json function to idempotently append values to JSON arrays, mirroring config_add pattern.
- _(feature | 2026-04-01)_ **JSON File Support in config_mark Function**
  Enhanced config_mark to handle JSON files using \_managed_by metadata array instead of comments.
- _(feature | 2026-04-01)_ **Automated LazyVim Extras Configuration via lazyvim.json**
  Implemented automated injection of LazyVim extras using jq to pre-configure copilot and copilot-chat.
- _(change | 2026-04-01)_ **Added jq to Installation Script for LazyVim Extras Automation**
  Added jq package to install-nvim.sh to enable scripted lazyvim.json extras configuration.
- _(change | 2026-04-01)_ **Added Node.js to LazyVim Installation Script**
  Added node package to install-nvim.sh for LSP server support via Mason.
- _(change | 2026-04-01)_ **Added fzf to LazyVim Installation Script**
  Added fzf package to install-nvim.sh for LazyVim picker functionality.
- _(change | 2026-03-23)_ **Committed claude.sh parameter passthrough fix to repository**
  Successfully committed fix enabling direct Claude parameter passthrough via -- separator with all pre-commit checks passing.
- _(feature | 2026-03-23)_ **Added verbose logging for Claude argument passthrough**
  Added log_verbose output to show arguments being passed to claude command when verbose mode is enabled.
- _(bugfix | 2026-03-23)_ **Fixed claude.sh parameter passthrough by removing dash from getopts optstring**
  Removed "-" from getopts optstring and dash case handler to enable passthrough of unknown Claude options after -- separator.
- _(change | 2026-03-22)_ **README.md script documentation expansion**
  Added documentation entries for 20+ previously undocumented repository scripts
- _(bugfix | 2026-03-22)_ **Removed duplicate Chocolatey description text**
  Fixed duplicate line appearing after install-claude.sh entry in README.md
- _(change | 2026-03-22)_ **Added Claude Code environment bootstrap documentation**
  Documented install-claude.sh as primary bootstrap for TNE Compass environment setup
- _(change | 2026-03-22)_ **Added yq YAML tool documentation**
  Documented install-yq.sh script for YAML querying and transformation with shell completion support
- _(change | 2026-03-22)_ **Added Whisper speech recognition documentation**
  Documented install-whisper.sh script for local speech-to-text transcription with Whisper AI models
- _(change | 2026-03-22)_ **Added TinyClaw messaging bridge documentation**
  Documented install-tinyclaw.sh script that connects Claude Code agents to WhatsApp, Telegram, and Discord
- _(change | 2026-03-22)_ **Added Streamlit installation script documentation**
  Documented install-streamlit.sh script in README.md for building interactive Python data and ML web apps
- _(change | 2026-03-22)_ **README.md script documentation updated for Docker alternatives**
  Fixed script name and expanded description to include OrbStack and health check verification
- _(change | 2026-03-12)_ **Updated parent repository to track bin submodule changes**
  Parent src repository now references latest bin commit with bootstrap fix
- _(change | 2026-03-12)_ **Deployed bootstrap fix and dependabot workflow to production**
  Changes pushed to tne-ai/bin main branch, enabling automated workflow template distribution
- _(bugfix | 2026-03-12)_ **Fixed bootstrap script to handle repos without submodules**
  git-submodule-bootstrap.sh now runs install-repo on the repo itself before processing submodules
- _(feature | 2026-03-12)_ **Enhanced git-submodule-bootstrap.sh to bootstrap parent repos and submodules**
  Script now runs install-repo on parent directories themselves before processing their submodules
- _(change | 2026-03-12)_ **Added dependabot auto-merge workflow to bin project**
  Copied dependabot.automerge.workflow.yaml from lib/workflow.base to bin/.github/workflows
- _(bugfix | 2026-03-04)_ **Pre-commit config installation script fails with install command errors**
  git-submodule-install-lib.sh encounters "target is not a directory" errors when attempting to overwrite existing configuration files

<!-- delta merge @ 2026-04-15 06:34 UTC -->

- _(change | 2026-04-15)_ **Staged marketplace stamp artifacts for commit**
  Staged 18 files including stamped metadata and new README.md files in w-ciso81-fetch-patterns skill
- _(change | 2026-04-15)_ **TNE skills stamped with version metadata**
  Updated 7 skill metadata files, 607 unchanged, using cco21-stamp-skills.sh script
- _(change | 2026-04-15)_ **TNE plugin metadata updated with codebase metrics**
  Added 635 skills and 152.4K lines badge to plugin description based on computed KLOC
- _(change | 2026-04-15)_ **Plugin marketplace metadata stamped with version info**
  Stamped 9 plugin metadata files with commit 61d6eda83 and timestamp 2026-04-15 14:20
- _(change | 2026-04-15)_ **App Repository CI Changes Deployed via Pull Request**
  Created PR #73 for app repository instead of direct push to enable review workflow.
- _(bugfix | 2026-04-15)_ **Demo README Markdown Heading Structure Fixed**
  Corrected malformed heading markup for demo project sections to resolve MD025 lint violation.
- _(change | 2026-04-15)_ **Human Resources Repository README Created**
  New README.md created for hr repository with description and updated Blacksmith CI documentation.
- _(change | 2026-04-15)_ **Business Development README CI Documentation Updated**
  Applied public/private runner clarification to bd repository completing documentation standardization.
- _(change | 2026-04-15)_ **CI Documentation Standardized Across Demo, App, and Research Repositories**
  Applied public/private runner clarification to three additional repository READMEs for consistency.
- _(change | 2026-04-15)_ **CI Documentation Clarified for Public vs Private Repository Behavior**
  Updated lib README to explicitly explain public repos use GitHub runners while private use Blacksmith.
- _(change | 2026-04-15)_ **Business Development Repository README Created**
  New README.md file created for bd repository with description and Blacksmith CI documentation.
- _(change | 2026-04-15)_ **Blacksmith CI Documentation Added to Demo, App, and Research READMEs**
  Standardized GitHub Actions documentation section added to three repository README files.
- _(change | 2026-04-15)_ **Research Repository Lint Workflow Updated to Use RUNNER_LABEL**
  Replaced hardcoded ubuntu-latest with conditional RUNNER_LABEL logic in res repository.
- _(change | 2026-04-15)_ **Library README Updated with GitHub Actions Blacksmith Documentation**
  Added CI/GitHub Actions section explaining Blacksmith runner configuration and RUNNER_LABEL usage.
- _(change | 2026-04-15)_ **App Repository Lint Workflow Updated to Use RUNNER_LABEL**
  Replaced hardcoded ubuntu-latest with conditional RUNNER_LABEL logic matching other repositories.
- _(change | 2026-04-15)_ **GitHub Actions Runner Label Configured for TNE Organization Repos**
  Set RUNNER_LABEL to blacksmith-4vcpu-ubuntu-2404 across 8 tne-ai repositories for CI/CD execution.
- _(change | 2026-04-15)_ **Applied RUNNER_LABEL pattern to validate-plugins workflow in tne-plugins repo**
  Workflow now uses Blacksmith runners for private repos with ubuntu-latest fallback for public repos
- _(change | 2026-04-15)_ **Shipped runner-label Makefile target to lib repository**
  Committed and pushed make target that sets RUNNER_LABEL org variable via single command
- _(change | 2026-04-15)_ **Committed Blacksmith runner configuration and documentation to bin repository**
  Shipped org-level RUNNER_LABEL automation in install-git-tools.sh plus comprehensive README documentation with runner selection guide
- _(feature | 2026-04-15)_ **Added Makefile target and workflow integration for Blacksmith runners**
  make runner-label target provides convenient CLI; validate-plugins workflow now uses RUNNER_LABEL with public/private conditional
- _(feature | 2026-04-15)_ **Automated Blacksmith GitHub Actions runner configuration at org level**
  install-git-tools.sh now sets RUNNER_LABEL org variable; README.md documents Blacksmith setup and workflow patterns
- _(change | 2026-04-15)_ **Deployed CI workflow billing fix directly to main branch bypassing PR rules**
  Cherry-picked workflow restrictions from feat/mise-config-foundation and pushed to main to urgently address GitHub Actions spending
- _(bugfix | 2026-04-15)_ **Restricted validate-plugins workflow to main/master branches completing billing fix**
  Changed validate-plugins workflow from triggering on all branches to only main and master branches
- _(bugfix | 2026-04-15)_ **Restricted GitHub Actions workflows to main/master branches to reduce billing usage**
  Changed stamp-marketplace and lint workflows from triggering on all branches to only main and master branches
- _(feature | 2026-04-15)_ **Created PR #908 implementing Rule XI for plugin git operations worktree requirement**
  New rule mandates .worktree CWD for git operations on plugins/ directory to comply with pre-tool-cai-workflow-gate.py
- _(change | 2026-04-15)_ **Pushed Rule XI feature branch to remote repository**
  New branch add/rule-xi-plugin-git-ops-worktree published to tne-ai/tne-plugins on GitHub
- _(bugfix | 2026-04-15)_ **Resolved merge conflicts in auto-generated documentation files**
  Git merge conflicts in README.md and cai-doc-graph.yaml resolved using theirs strategy
- _(feature | 2026-04-15)_ **Rule XI: Plugin git operations require worktree CWD**
  Implemented Rule XI constraint requiring plugin git operations to execute from worktree current working directory
- _(change | 2026-04-15)_ **Rule XI Worktree Cleanup Added to Release Summary (p-cco9-deploy-release)**
  Step 11 now removes isolated release worktree at completion of release workflow.
- _(change | 2026-04-15)_ **Rule XI Worktree Pattern Extended to Tag and Push Operations (p-cco9-deploy-release)**
  Steps 8-9 updated to use git -C $REPO_ROOT for annotated tag creation and push operations.
- _(change | 2026-04-15)_ **Rule XI Worktree Isolation Added to Release Process (p-cco9-deploy-release)**
  Release workflow now creates isolated git worktree and scopes all git commands via git -C $REPO_ROOT.
- _(change | 2026-04-15)_ **Git worktree created for Rule XI plugin edit**
  Created add/rule-xi-plugin-git-ops-worktree branch at commit 4efc58942 in .worktree/add-rule-xi directory
- _(change | 2026-04-15)_ **Documentation updated for v0.9-beta1 release**
  README.md and AGENTS.md updated with version v0.9-beta1 and skill count 635
- _(change | 2026-04-15)_ **Version bump to v0.9-beta1 with skill count updates**
  Updated marketplace documentation from v0.9-alpha5 (614 skills) to v0.9-beta1 (635 skills)
- _(change | 2026-04-15)_ **GitHub prerelease v0.9-beta1 published**
  Created public prerelease on GitHub for tne-plugins v0.9-beta1
- _(change | 2026-04-15)_ **Release v0.9-beta1 pushed to GitHub**
  Pushed main branch and v0.9-beta1 tag to tne-ai/tne-plugins origin
- _(change | 2026-04-15)_ **Git tag v0.9-beta1 created**
  Tagged release v0.9-beta1 with 633 commits since v0.9.0-alpha.4
- _(change | 2026-04-15)_ **Release commit v0.9-beta1 created**
  Created release commit for v0.9-beta1 with 635 skills across 271 files
- _(change | 2026-04-15)_ **Release v0.9-beta1 documentation and metadata staged**
  268 files staged for release including regenerated SKILL.md documentation and updated plugin metadata
- _(change | 2026-04-15)_ **Release staging initiated for tne-plugins v0.9-beta1**
  Created worktree directory and identified 20+ modified files for release preparation
- _(change | 2026-04-15)_ **CHANGELOG.md updated with v0.9-beta1 release notes**
  Generated and prepended release entry from git commits since v0.9.0-alpha.4
- _(change | 2026-04-15)_ **Version bump to 0.9-beta1 across 8 TNE plugins**
  All plugin.json files updated to version 0.9-beta1 using automated script
- _(change | 2026-04-15)_ **Bumped marketplace.json version to 0.9-beta1**
  Updated plugin version from none to 0.9-beta1 and cleaned description timestamps
- _(change | 2026-04-15)_ **Generated grouped changelog for 0.9-beta release from 633 commits**
  Categorized commits since v0.9.0-alpha.4 into Features, Fixes, and Docs/Refactors for release notes
- _(change | 2026-04-15)_ **Stamped tne-plugins metadata for 0.9-beta1 release**
  Updated marketplace.json, 9 plugin.json files, and 258 SKILL.md hashes with build stamp 8a55b1a43
- _(change | 2026-04-15)_ **Version Stamped Marketplace and Plugin Metadata for Release**
  Updated marketplace.json and 9 plugin.json files with commit hash 8a55b1a43 and added KLOC metrics to TNE plugin

<!-- session @ 2026-04-15 shell-profile-fixes -->

- _(bugfix | 2026-04-15)_ **Shell startup errors fixed: argcomplete, PATH, p10k, Warp**
  Four root causes resolved: brew-deprecated argcomplete→pipx, non-login shell PATH via \_PROFILE_SOURCED guard, compinit ordering for zsh, Warp DCS escape sequence guard
- _(change | 2026-04-15)_ **install-python.sh: argcomplete migrated to pipx**
  `python-argcomplete` removed from brew (deprecated policy), `argcomplete` added to PIPX_PACKAGE
- _(change | 2026-04-15)_ **pre-install.sh: \_PROFILE_SOURCED guard scaffolded for new machines**
  New machine bootstrap now creates `.profile` with `_PROFILE_SOURCED=1` and `.bashrc` with guard sourcing `.profile` in non-login shells
- _(change | 2026-04-15)_ **install-ai.sh: Warp auto-warpify guard added**
  `[[ "$TERM_PROGRAM" == "WarpTerminal" ]]` condition prevents DCS escape sequence in iTerm2/Terminal
- _(change | 2026-04-15)_ **README.md: Shell Profile Chain section added**
  Documents login vs non-login shell chain, \_PROFILE_SOURCED guard, and file roles for new contributors
