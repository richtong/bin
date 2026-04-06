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
