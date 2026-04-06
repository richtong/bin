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
