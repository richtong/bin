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
