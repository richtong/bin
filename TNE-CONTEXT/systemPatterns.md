# System Patterns

## Install Script Architecture

`bin/` contains shell scripts for setting up TNE developer environments idempotently.

- **Config helpers** (`lib-config.sh`): `config_upsert_json` and `config_edit_json` — all install scripts use these for JSON config merges rather than heredoc overwrites. Existing user keys always win.
- **install-claude.sh**: upserts CCR providers/transformers by name/path; merges router defaults via `config_edit_json`
- **install-karabiner-elements.sh**: upserts keyboard profiles by name into `.profiles[]`
- **install-vscode.sh**: merges settings with `jq '$defaults * .'` — user keys win
- **install-git-tools.sh**: sets `RUNNER_LABEL` org variable via `gh variable set --org tne-ai`; graceful fallback with log_warning if user lacks org admin

## GitHub Actions: Blacksmith Runner Pattern

Workflow `runs-on` conditional for public/private repo awareness:

```yaml
runs-on: ${{ github.event.repository.visibility == 'public' && 'ubuntu-latest' || vars.RUNNER_LABEL || 'ubuntu-latest' }}
```

- Public repos → free `ubuntu-latest` (no minutes consumed)
- Private repos → `vars.RUNNER_LABEL` (Blacksmith 4vCPU, 2x faster, 3000 min/month free)
- Fallback → `ubuntu-latest` if `RUNNER_LABEL` not set

`RUNNER_LABEL` is an **org-level** GitHub Actions variable, set by `install-git-tools.sh` or manually via `make runner-label`.

See `~/ws/git/src/sys/tne-plugins/README.md` for CAI Workflow Gate, Milieu, and r-\* ETHOS+SKILL split architecture.

## CCR Provider Update Pattern

`install-claude.sh` upserts CCR providers into `~/.claude-code-router/config.json` via `config_upsert_json` keyed on `.name`. Transformer patterns by provider type:

| Provider         | Transformer  | Notes                        |
| ---------------- | ------------ | ---------------------------- |
| Kimi (Moonshot)  | `cleancache` | Strips cache-control headers |
| GLM (z.ai)       | `Anthropic`  | Maps to Anthropic API format |
| Qwen (DashScope) | `dashscope`  | Alibaba Cloud format         |
| MiniMax          | none         | Standard OpenAI-compatible   |
| OpenRouter       | `openrouter` | Adds `HTTP-Referer` header   |

Router slot assignments: `think`/`longContext` → highest-quality (kimi-k2.5), `default`/`webSearch` → best coding (glm-5.1), `background` → cheapest acceptable (glm-4.7-flash).

## Workspace Layout

Runtime state is separated from git-backed content under `~/ws/`:

| Directory        | Purpose                                         |
| ---------------- | ----------------------------------------------- |
| `~/ws/db/`       | Runtime databases (mlflow.db, temporal)         |
| `~/ws/log/`      | Sidecar logs (litellm, mlflow, ktap)            |
| `~/ws/tapestry/` | Git-backed authored knowledge (tne-ai/tapestry) |
| `~/ws/git/src/`  | Source code repositories                        |

Makefile uses `TNE_LOG_DIR`, `TNE_DB_DIR`, `TNE_DATA` env vars. Governed by `r-cto-ops92-workspace-layout` + `d-cto79-workspace-schema`.

## LMStudio ↔ LiteLLM Model Naming

LMStudio models registered in litellm use `lms/vendor/model` naming (e.g. `lms/lmstudio-community/qwen2.5-7b`). This mirrors `lms ls` directory output and is collision-safe with cloud model names. `make lms-sync` auto-registers all installed LMStudio models and creates a size-ordered fallback chain. Governed by `r-cdo98-ai-stack-ethos` Principle XI.

## Sidecar Process Lifecycle

Python ASGI/WSGI servers (LiteLLM, MLflow, ktap) require `setsid` double-fork pattern — `nohup` alone is insufficient. LiteLLM is now managed as a persistent proxy (stop hook removed); it survives across Claude Code sessions. **Do not run `prisma db push` while LiteLLM is running** — it interferes with the shared PostgreSQL database and kills the service.

## Plugin Edit Guard: ~/.claude/ Write Protection

`pre_tool_cai_plugin_edit_guard.py` (tne-plugins hook) blocks any Edit or Write tool call to paths under `~/.claude/`. This covers the plugin cache (`~/.claude/plugins/cache/`) and marketplace clones. Blocked operations show an error directing to the source repo (`~/ws/git/src/sys/tne-plugins`). Shipped in PRs #1843/#1844 (2026-05-11). See also: `d-cai-plugin-source*` skills for RBAC context.

## Pre-commit Hygiene: Auto-managed Files

Auto-managed local state files (session caches, navigator state) must be in `.gitignore` before first commit. If tracked, pre-commit stashes them before hooks run — with enough accumulated stashes, the stash pop corrupts working tree state and breaks tests. Pattern: add to `.gitignore` + `git rm --cached` immediately.

<!-- migrated from native memory @ 2026-04-18 18:09 UTC — Plugin cache sync method -->

Do NOT use `rsync -a --delete` to sync the tne plugin cache. The `--delete` flag removes files from the cache that may not be in source, which can be destructive.

**Why:** User explicitly rejected rsync --delete when asked to reload the plugin.

**How to apply:** When asked to reload or sync the tne plugin, use the `cai sync tne plugin` command or equivalent safe sync method. Never use `rsync --delete` on the plugin cache.

<!-- delta merge @ 2026-04-25 11:14 UTC -->

- _(discovery | 2026-04-19)_ **PR #1044 Contains Single Commit Adding tune-skill-models GEPA Orchestrator**
  Feature branch has one commit implementing p-cto7 tune-skill-models GEPA orchestrator ahead of main
- _(discovery | 2026-04-19)_ **PR #1044 Has Merge Conflicts**
  Pull request 1044 in tne-plugins repository is blocked by merge conflicts with main branch
- _(discovery | 2026-04-19)_ **p-cto7-tune-skill-models exists in design docs but not yet implemented in skill tree**
  Design artifacts for GEPA skill tuning orchestrator completed but corresponding skill plugin not found in tne-plugins directory
- _(discovery | 2026-04-18)_ **Git index lock blocks stamp commit in tne-plugins submodule**
  Stamp commit with TNE_CAI_PLUGIN_EDIT exemption failed due to existing index.lock file in submodule.
- _(discovery | 2026-04-18)_ **Git write-tree failure in pre-commit hooks blocks stamp commits**
  Pre-commit hook execution fails at write-tree stage causing repeated commit failures
- _(discovery | 2026-04-18)_ **Stamp commit failed despite "done" message due to pre-commit stash conflict**
  Pre-commit hook auto-fixes conflicted with stashed changes causing silent commit failure
- _(discovery | 2026-04-18)_ **Marketplace stamp script missing, fallback to manual git metadata extraction**
  Script scripts/cto-dev21-stamp-marketplace.sh does not exist; extracted git metadata manually for marketplace stamping.
- _(discovery | 2026-04-18)_ **Marketplace metadata located at repository root, not plugin level**
  marketplace.json exists at .claude-plugin/marketplace.json but not in plugins/tne/.claude-plugin/ directory.
- _(discovery | 2026-04-18)_ **Untracked files blocking git rebase in create-d-cto-skill-tuning worktree**
  Two untracked README.md files in p-cai-fleet8-fix-graph skill directory prevent checkout/rebase operations.
- _(discovery | 2026-04-18)_ **Four files with unresolved merge conflicts**
  Complete conflict list includes root README.md, cai-doc-graph.yaml, plugin.json, and plugins/tne/README.md
- _(discovery | 2026-04-18)_ **Rebase conflicts identified in plugin.json and README.md**
  Merge conflicts detected in plugins/tne/.claude-plugin/plugin.json and plugins/tne/README.md during rebase onto main
- _(discovery | 2026-04-18)_ **PR #1017 blocked by merge conflicts**
  GitHub reports DIRTY merge state preventing auto-merge from completing
- _(discovery | 2026-04-18)_ **PR #1012 regressed from MERGEABLE to CONFLICTING after CI passed**
  Main branch advanced during CI execution causing new merge conflicts despite all checks passing
- _(discovery | 2026-04-18)_ **Knowledge-currency terminology for best-practices caching pattern**
  System uses "knowledge-currency" to describe per-domain cached records of current best practices with TTL expiration
- _(discovery | 2026-04-18)_ **CCR Configuration and Directory Structure**
  Discovered CCR has 7 providers, no profiles directory, dated backups, and empty CUSTOM_ROUTER_PATH field.
- _(discovery | 2026-04-18)_ **CCR Router supports seven routing categories with custom router path option**
  Full Router section reveals default, background, think, longContext, webSearch, image categories plus CUSTOM_ROUTER_PATH extension.
- _(discovery | 2026-04-18)_ **CCR Router current configuration uses single routing profile**
  Router section defines default, background, think, and longContext routes all pointing to single model.
- _(discovery | 2026-04-18)_ **CAI Arena and CCR infrastructure located in existing skills**
  No dedicated arena skill exists; arena references found in p-cto5-rank-ccr-models and related skills.
- _(discovery | 2026-04-18)_ **Pre-commit hooks roll back auto-fixes when stashed changes conflict**
  Hook system detected conflict between stashed changes and auto-fixes, restored original from patch cache.
- _(discovery | 2026-04-18)_ **Pre-commit hooks auto-generate documentation and block commits when files modified**
  Commit failed because generate-readme hook modified files, requiring review and re-commit after auto-generation.
- _(discovery | 2026-04-18)_ **Git commit failed due to unmerged files in marketplace.json and plugin.json**
  Stamp commit blocked by unresolved merge conflicts in two auto-generated plugin metadata files.
- _(discovery | 2026-04-18)_ **r-cai204 commit lost after git reset to origin/main**
  Feature commit 2ef09d617 created locally but reset away, files remain in plugin cache only.
- _(discovery | 2026-04-18)_ **Pre-commit Hook Successfully Generated Documentation and Graph Files**
  Staging new skill automatically updated README.md, cai-doc-graph.yaml, and plugins/tne/README.md via hook
- _(discovery | 2026-04-18)_ **Marketplace.json Updates via Pre-commit Hook Not Manual Command**
  Build stamp runs automatically via pre-commit hook calling cco17-generate-inventory.py with uv run
- _(discovery | 2026-04-18)_ **Build Stamp Tooling Missing in tne-plugins Repository**
  Commands to update marketplace.json fail; python engine module and make stamp target not available
- _(discovery | 2026-04-18)_ **R-CAI202 trigger vocabulary constitution governs skill invocation routing**
  Navigator injects trigger phrase mappings at session start via r-cai198-fleet-routing enabling natural-language skill invocation without explicit slugs
- _(discovery | 2026-04-18)_ **R-CAI skill series structure and numbering pattern**
  R-CAI skills numbered 190-203 exist with two structural patterns: simple single-file and multi-file with constitution
- _(discovery | 2026-04-17)_ **Confirmed main branch with CCR models feature for non-Anthropic providers**
  Feature ranks top-5 non-Anthropic CCR providers with approval checkpoints, stash conflicts on TNE context file
- _(discovery | 2026-04-17)_ **Pulled main branch with merged CCR models skill and test infrastructure**
  Main branch now includes p-cto5-rank-ccr-models skill with BATS tests, fixtures, and scenarios
- _(discovery | 2026-04-17)_ **Confirmed PR #945 merged with commit 12c0f8c5b at 17:00:58Z**
  CCR rank models feature merged to main with specific merge commit SHA captured
- _(discovery | 2026-04-17)_ **Autostash conflicts found in TNE context summary and local config files**
  Two unmerged files require manual resolution after successful rebase completion
- _(discovery | 2026-04-17)_ **Git rebase conflicts block CCR rank models feature integration**
  Rebase onto main encountered conflicts in README.md, plugin config, and doc graph files
- _(discovery | 2026-04-17)_ **Pre-commit uses markdownlint-cli2 v0.21.0 while npx defaults to v0.22.0**
  Version mismatch between local tooling and pre-commit hooks can cause formatting drift

<!-- migrated from native memory @ 2026-05-10 07:13 UTC — No standalone stamp after cto-dev11 merge -->

Do not run a standalone `cto-dev21-build-stamp` commit after `cto-dev11` squash-merges. The pre-commit hook stamps automatically during the merge commit, so a separate stamp step creates a redundant extra commit.

**Why:** User corrected this explicitly — stamp-as-separate-commit is the old pattern; the pre-commit hook now handles it.

**How to apply:** After `gh pr merge --squash --delete-branch` succeeds in cto-dev11, skip the standalone cto-dev21 call. Only use cto-dev21 standalone when the pre-commit hook genuinely did not run (e.g. GitHub UI merge with no local hooks).

<!-- delta merge @ 2026-05-10 13:08 UTC -->

- _(discovery | 2026-05-10)_ **GitHub Dependabot flagged 16 vulnerabilities on tne-plugins default branch**
  Security scan found 4 high, 11 moderate, and 1 low severity vulnerabilities during push
- _(discovery | 2026-05-10)_ **Local main branch diverged from origin after PR merge**
  Fast-forward pull failed because local main is 8 commits ahead of origin/main with diverging history
- _(discovery | 2026-05-10)_ **Git rebase conflict on tne-plugins repository**
  Pull rebase failed on commit 70625453c with merge conflicts requiring manual resolution
- _(discovery | 2026-05-10)_ **API credential management via 1Password and LiteLLM proxy**
  Environment variables reference 1Password secrets with LiteLLM acting as authentication proxy for API requests

<!-- delta merge @ 2026-05-10 19:17 UTC -->

- _(discovery | 2026-05-10)_ **Skill extends mechanism lacks recursive recall capability**
  Skills cannot progressively refine through extends due to missing embedded recursive recall
- _(discovery | 2026-05-10)_ **MLflow and ktap confirmed as ASGI servers requiring double-fork pattern like LiteLLM**
  MLflow uses uvicorn by default in 2026, ktap uses FastAPI with uvicorn - both need setsid double-fork not simple nohup
- _(discovery | 2026-05-10)_ **Skills support hierarchy through ethos `extends` relationship**
  Ethos schema defines `extends` edge type for skill specialization and inheritance
- _(discovery | 2026-05-10)_ **Session start hook uses nohup for LiteLLM and MLflow without double-fork pattern**
  session_start_cio_services.sh launches Python ASGI/WSGI servers with nohup only, missing setsid double-fork required for stability
- _(discovery | 2026-05-10)_ **Zinit OMZP snippets completely replace Oh My Zsh native plugins array**
  Research confirmed zinit snippet mechanism eliminates need for plugins=() array; using both causes redundant duplication
- _(discovery | 2026-05-10)_ **git plugin loaded twice in .zshrc via different mechanisms**
  OMZ native plugins=(git) and zinit OMZP::git both active, causing duplicate initialization
- _(discovery | 2026-05-10)_ **Hook rename refactoring passed all pre-commit checks**
  Pre-commit validation confirmed renamed hooks comply with fleet checks and quality gates
- _(discovery | 2026-05-10)_ **Hook naming governed by r-cai-fleet98 not r-cto-dev93**
  r-cai-fleet98-hook-ownership mandates kebab-case for hook descriptions but r-cto-dev93 lacks explicit file extension naming rules
- _(discovery | 2026-05-10)_ **LiteLLM cleanly shuts down after handling single health check request**
  Server initializes 31 models and MLflow callbacks, handles one 401 health check, then immediately executes clean shutdown sequence
- _(discovery | 2026-05-10)_ **LiteLLM Makefile implementation details and successful startup confirmed**
  LiteLLM started on port 4000 via start_server macro with PostgreSQL backend and Prisma migrations
- _(discovery | 2026-05-10)_ **LiteLLM service completely stopped - no processes on ports 4000 or 9748**
  Previous LiteLLM instance on port 9748 (PID 57656) no longer running; system ready for fresh start
- _(discovery | 2026-05-10)_ **PR 1824 blocked despite passing CI checks**
  PR 1824 in tne-plugins repo shows BLOCKED merge state but all CI checks pass
- _(discovery | 2026-05-10)_ **No general kebab-case vs snake_case convention documented**
  Hook naming ethos mandates kebab-case but no general file naming case convention exists in code ethoses
- _(discovery | 2026-05-10)_ **GitHub Actions Claude review workflows failing due to missing OIDC permissions**
  Claude Code Review and Security Analysis actions fail because workflows lack id-token: write permission
- _(discovery | 2026-05-10)_ **Root cause of 1Password prompts during Claude Code startup**
  oh-my-zsh 1password plugin runs `op completion zsh` during shell initialization, triggered by Claude Code hooks
- _(discovery | 2026-05-10)_ **Fresh LiteLLM instance on port 4000 still fails after clearing stale processes**
  New LiteLLM process starts with PID 165 but port 4000 remains unreachable after 8 seconds
- _(discovery | 2026-05-10)_ **LiteLLM already running on port 9748 causes port 4000 startup to fail**
  Existing LiteLLM instance on port 9748 prevents new instance from starting on port 4000
- _(discovery | 2026-05-10)_ **Claude Code hooks configuration empty despite 1Password prompts**
  Investigation revealed no hooks configured in settings files while 1Password access requests occur at startup
- _(discovery | 2026-05-10)_ **gitstatus binary present in macOS cache directory**
  Powerlevel10k's gitstatus daemon binary exists at standard macOS location
- _(discovery | 2026-05-10)_ **LiteLLM proxy repeatedly starts then immediately shuts down**
  LiteLLM on port 4000 completes startup but terminates within seconds for unknown reason
- _(discovery | 2026-05-10)_ **LiteLLM service confirmed not running on port 4000**
  Netcat port check shows port 4000 is down, indicating LiteLLM proxy is stopped
- _(discovery | 2026-05-10)_ **ai-open Makefile target already exists in include.ai.mk**
  make ai-open opens LiteLLM, MLflow, Temporal, and CCR consoles in Chrome for any running service
- _(discovery | 2026-05-10)_ **make ai-open dry-run confirms proper target expansion**
  Target expands to four conditional Chrome launches with netcat port checks for LiteLLM, MLflow, Temporal, CCR
- _(discovery | 2026-05-10)_ **Shared AI Makefile defines open_server and port_ready helper functions**
  include.ai.mk provides reusable open_server function to launch service UIs in Chrome with port validation
- _(discovery | 2026-05-10)_ **Bin directory uses modular Makefile system with shared includes**
  Project at /Users/rich/ws/git/src/bin uses Makefile v0.9 with org-specific includes from shared lib directory
- _(discovery | 2026-05-10)_ **LiteLLM proxy running on port 4000 with authentication required**
  LiteLLM service is up and responding but requires API key; no ai-open console script exists
- _(discovery | 2026-05-10)_ **claude-mem bun worker inherits environment variables triggering 1Password prompts**
  Child processes including claude-mem bun worker inherit ANTHROPIC_API_KEY causing op:// reference resolution and 1Password authentication prompts
- _(discovery | 2026-05-10)_ **nohup env pattern successfully keeps LiteLLM alive and serving on port 4000**
  Process 20400 survives and port 4000 accepts connections after 20 seconds using nohup with env for inline variables
- _(discovery | 2026-05-10)_ **LiteLLM process survives 15 seconds with orphan pattern but port never binds**
  Process 11840 confirmed alive for 15 seconds but port 4000 remains unresponsive suggesting bind failure not immediate shutdown
- _(discovery | 2026-05-10)_ **LiteLLM port 4001 fully operational in foreground confirming orphan pattern as root cause**
  Process 963 serving on port 4001 with successful connection tests proving detachment mechanism causes shutdown not application
- _(discovery | 2026-05-10)_ **LiteLLM remains stable in foreground mode without shutdown signals**
  Foreground LiteLLM on port 4001 runs for 15+ seconds with no errors, exceptions, budget warnings, or shutdown messages
- _(discovery | 2026-05-10)_ **LiteLLM survives in foreground but fails when orphaned in background**
  Process runs successfully for 12+ seconds in foreground mode but shuts down within seconds when detached with orphan pattern
- _(discovery | 2026-05-10)_ **LiteLLM shuts down immediately after startup despite stdin redirect**
  Process survives orphaning but receives shutdown signal moments after binding to port despite stdin redirected to /dev/null
- _(discovery | 2026-05-10)_ **LiteLLM port 4000 down despite successful startup in logs**
  Port check 60 seconds after startup shows LiteLLM unavailable despite log showing Uvicorn running successfully
- _(discovery | 2026-05-10)_ **LiteLLM startup time exceeds 5-second port readiness timeout**
  LiteLLM successfully starts but takes 6+ seconds due to Prisma migrations, causing false negative in port check
- _(discovery | 2026-05-10)_ **AI local stack startup reveals LiteLLM port check failure**
  Make ai-local successfully starts all sidecars except LiteLLM which fails port readiness check after 5s
- _(discovery | 2026-05-10)_ **LiteLLM configured for mixed-auth with Claude Code Max plan OAuth pass-through**
  Config enables subscription model routing while preserving OAuth tokens and adding observability layer
- _(discovery | 2026-05-10)_ **LiteLLM process 50551 shuts down immediately after successful startup without error**
  Server completes initialization and prints ready message but terminates with no requests logged
- _(discovery | 2026-05-10)_ **Shell command parsing error in LiteLLM startup due to start_server macro invocation**
  Auth command not found error occurs between server shutdown and restart attempts
- _(discovery | 2026-05-10)_ **LiteLLM proxy starts successfully but shuts down after 401 authentication errors**
  Server completes migrations and starts on port 4000 but immediately gets auth failures
- _(discovery | 2026-05-10)_ **Multi-tier AI development environment with cost-optimized routing strategies**
  Build system provides four AI entry points with different cost and authentication models
- _(discovery | 2026-05-10)_ **LiteLLM virtual key pass-through enables OAuth token routing without API key exposure**
  Mixed-auth mode routes Claude Code OAuth through LiteLLM proxy using master key validation pattern
- _(discovery | 2026-05-10)_ **AI development environment build system structure discovered**
  Makefile includes modular AI tooling from lib/include.ai.mk with server orchestration targets
- _(discovery | 2026-05-10)_ **Zsh configuration uses Oh My Zsh with Powerlevel10k and robbyrussell theme**
  User's .zshrc has instant prompt enabled and robbyrussell theme configured
- _(discovery | 2026-05-10)_ **Makefile ethos standards for include.ai.mk**
  Discovered r-cto-dev98-makefile ethos governing Makefile conventions including SHELL declaration, variable defaults, target naming, and composition patterns
- _(discovery | 2026-05-10)_ **PostgreSQL readiness timeout in make ai-local**
  PostgreSQL container failed to become ready within 30-second timeout during local AI stack initialization

<!-- delta merge @ 2026-05-10 21:12 UTC -->

- _(discovery | 2026-05-10)_ **w-cai-ethos4-watch-rules Maintains Ethos Index Synchronization**
  Daily watchdog detects r-\* file changes via mtime and rebuilds d-cpo75-ethos-index.yaml in pre-commit or on-demand modes
- _(discovery | 2026-05-10)_ **Existing Ethos Watchdog Infrastructure Found**
  w-cai-ethos4-watch-rules already monitors ethos rules; new dream-reorg watchdog needs differentiation and available slot
- _(discovery | 2026-05-10)_ **Ethos Pyramid Structure and Tier System Documented**
  Four-tier governance pyramid with injection rules, token budgets, and depth controls for 138 total ethos rules
- _(discovery | 2026-05-10)_ **Complete sidecar lifecycle classification with brew-managed and self-managing patterns**
  Ethos maps all sidecars to lifecycle patterns and forbids wrapping brew services in start_server macros
- _(discovery | 2026-05-10)_ **Server lifecycle ethos documents process detachment patterns**
  r-cto-dev108-os-process defines start_server_py macro using SETSID and explicitly forbids nohup/disown combinations
- _(discovery | 2026-05-10)_ **Skill extends mechanism lacks recursive recall capability**
  Skills cannot progressively refine through extends due to missing embedded recursive recall
- _(discovery | 2026-05-10)_ **MLflow and ktap confirmed as ASGI servers requiring double-fork pattern like LiteLLM**
  MLflow uses uvicorn by default in 2026, ktap uses FastAPI with uvicorn - both need setsid double-fork not simple nohup
- _(discovery | 2026-05-10)_ **Skills support hierarchy through ethos `extends` relationship**
  Ethos schema defines `extends` edge type for skill specialization and inheritance
- _(discovery | 2026-05-10)_ **Session start hook uses nohup for LiteLLM and MLflow without double-fork pattern**
  session_start_cio_services.sh launches Python ASGI/WSGI servers with nohup only, missing setsid double-fork required for stability
- _(discovery | 2026-05-10)_ **Zinit OMZP snippets completely replace Oh My Zsh native plugins array**
  Research confirmed zinit snippet mechanism eliminates need for plugins=() array; using both causes redundant duplication
- _(discovery | 2026-05-10)_ **git plugin loaded twice in .zshrc via different mechanisms**
  OMZ native plugins=(git) and zinit OMZP::git both active, causing duplicate initialization
- _(discovery | 2026-05-10)_ **Hook rename refactoring passed all pre-commit checks**
  Pre-commit validation confirmed renamed hooks comply with fleet checks and quality gates
- _(discovery | 2026-05-10)_ **Hook naming governed by r-cai-fleet98 not r-cto-dev93**
  r-cai-fleet98-hook-ownership mandates kebab-case for hook descriptions but r-cto-dev93 lacks explicit file extension naming rules
- _(discovery | 2026-05-10)_ **LiteLLM cleanly shuts down after handling single health check request**
  Server initializes 31 models and MLflow callbacks, handles one 401 health check, then immediately executes clean shutdown sequence
- _(discovery | 2026-05-10)_ **LiteLLM Makefile implementation details and successful startup confirmed**
  LiteLLM started on port 4000 via start_server macro with PostgreSQL backend and Prisma migrations
- _(discovery | 2026-05-10)_ **LiteLLM service completely stopped - no processes on ports 4000 or 9748**
  Previous LiteLLM instance on port 9748 (PID 57656) no longer running; system ready for fresh start
- _(discovery | 2026-05-10)_ **PR 1824 blocked despite passing CI checks**
  PR 1824 in tne-plugins repo shows BLOCKED merge state but all CI checks pass
- _(discovery | 2026-05-10)_ **No general kebab-case vs snake_case convention documented**
  Hook naming ethos mandates kebab-case but no general file naming case convention exists in code ethoses
- _(discovery | 2026-05-10)_ **GitHub Actions Claude review workflows failing due to missing OIDC permissions**
  Claude Code Review and Security Analysis actions fail because workflows lack id-token: write permission
- _(discovery | 2026-05-10)_ **Root cause of 1Password prompts during Claude Code startup**
  oh-my-zsh 1password plugin runs `op completion zsh` during shell initialization, triggered by Claude Code hooks
- _(discovery | 2026-05-10)_ **Fresh LiteLLM instance on port 4000 still fails after clearing stale processes**
  New LiteLLM process starts with PID 165 but port 4000 remains unreachable after 8 seconds
- _(discovery | 2026-05-10)_ **LiteLLM already running on port 9748 causes port 4000 startup to fail**
  Existing LiteLLM instance on port 9748 prevents new instance from starting on port 4000
- _(discovery | 2026-05-10)_ **Claude Code hooks configuration empty despite 1Password prompts**
  Investigation revealed no hooks configured in settings files while 1Password access requests occur at startup
- _(discovery | 2026-05-10)_ **gitstatus binary present in macOS cache directory**
  Powerlevel10k's gitstatus daemon binary exists at standard macOS location
- _(discovery | 2026-05-10)_ **LiteLLM proxy repeatedly starts then immediately shuts down**
  LiteLLM on port 4000 completes startup but terminates within seconds for unknown reason
- _(discovery | 2026-05-10)_ **LiteLLM service confirmed not running on port 4000**
  Netcat port check shows port 4000 is down, indicating LiteLLM proxy is stopped
- _(discovery | 2026-05-10)_ **ai-open Makefile target already exists in include.ai.mk**
  make ai-open opens LiteLLM, MLflow, Temporal, and CCR consoles in Chrome for any running service
- _(discovery | 2026-05-10)_ **make ai-open dry-run confirms proper target expansion**
  Target expands to four conditional Chrome launches with netcat port checks for LiteLLM, MLflow, Temporal, CCR
- _(discovery | 2026-05-10)_ **Shared AI Makefile defines open_server and port_ready helper functions**
  include.ai.mk provides reusable open_server function to launch service UIs in Chrome with port validation
- _(discovery | 2026-05-10)_ **Bin directory uses modular Makefile system with shared includes**
  Project at /Users/rich/ws/git/src/bin uses Makefile v0.9 with org-specific includes from shared lib directory
- _(discovery | 2026-05-10)_ **LiteLLM proxy running on port 4000 with authentication required**
  LiteLLM service is up and responding but requires API key; no ai-open console script exists
- _(discovery | 2026-05-10)_ **claude-mem bun worker inherits environment variables triggering 1Password prompts**
  Child processes including claude-mem bun worker inherit ANTHROPIC_API_KEY causing op:// reference resolution and 1Password authentication prompts
- _(discovery | 2026-05-10)_ **nohup env pattern successfully keeps LiteLLM alive and serving on port 4000**
  Process 20400 survives and port 4000 accepts connections after 20 seconds using nohup with env for inline variables
- _(discovery | 2026-05-10)_ **LiteLLM process survives 15 seconds with orphan pattern but port never binds**
  Process 11840 confirmed alive for 15 seconds but port 4000 remains unresponsive suggesting bind failure not immediate shutdown
- _(discovery | 2026-05-10)_ **LiteLLM port 4001 fully operational in foreground confirming orphan pattern as root cause**
  Process 963 serving on port 4001 with successful connection tests proving detachment mechanism causes shutdown not application
- _(discovery | 2026-05-10)_ **LiteLLM remains stable in foreground mode without shutdown signals**
  Foreground LiteLLM on port 4001 runs for 15+ seconds with no errors, exceptions, budget warnings, or shutdown messages
- _(discovery | 2026-05-10)_ **LiteLLM survives in foreground but fails when orphaned in background**
  Process runs successfully for 12+ seconds in foreground mode but shuts down within seconds when detached with orphan pattern
- _(discovery | 2026-05-10)_ **LiteLLM shuts down immediately after startup despite stdin redirect**
  Process survives orphaning but receives shutdown signal moments after binding to port despite stdin redirected to /dev/null
- _(discovery | 2026-05-10)_ **LiteLLM port 4000 down despite successful startup in logs**
  Port check 60 seconds after startup shows LiteLLM unavailable despite log showing Uvicorn running successfully
- _(discovery | 2026-05-10)_ **LiteLLM startup time exceeds 5-second port readiness timeout**
  LiteLLM successfully starts but takes 6+ seconds due to Prisma migrations, causing false negative in port check
- _(discovery | 2026-05-10)_ **AI local stack startup reveals LiteLLM port check failure**
  Make ai-local successfully starts all sidecars except LiteLLM which fails port readiness check after 5s
- _(discovery | 2026-05-10)_ **LiteLLM configured for mixed-auth with Claude Code Max plan OAuth pass-through**
  Config enables subscription model routing while preserving OAuth tokens and adding observability layer
- _(discovery | 2026-05-10)_ **LiteLLM process 50551 shuts down immediately after successful startup without error**
  Server completes initialization and prints ready message but terminates with no requests logged
- _(discovery | 2026-05-10)_ **Shell command parsing error in LiteLLM startup due to start_server macro invocation**
  Auth command not found error occurs between server shutdown and restart attempts
- _(discovery | 2026-05-10)_ **LiteLLM proxy starts successfully but shuts down after 401 authentication errors**
  Server completes migrations and starts on port 4000 but immediately gets auth failures
- _(discovery | 2026-05-10)_ **Multi-tier AI development environment with cost-optimized routing strategies**
  Build system provides four AI entry points with different cost and authentication models
- _(discovery | 2026-05-10)_ **LiteLLM virtual key pass-through enables OAuth token routing without API key exposure**
  Mixed-auth mode routes Claude Code OAuth through LiteLLM proxy using master key validation pattern
- _(discovery | 2026-05-10)_ **AI development environment build system structure discovered**
  Makefile includes modular AI tooling from lib/include.ai.mk with server orchestration targets
- _(discovery | 2026-05-10)_ **Zsh configuration uses Oh My Zsh with Powerlevel10k and robbyrussell theme**
  User's .zshrc has instant prompt enabled and robbyrussell theme configured
- _(discovery | 2026-05-10)_ **Makefile ethos standards for include.ai.mk**
  Discovered r-cto-dev98-makefile ethos governing Makefile conventions including SHELL declaration, variable defaults, target naming, and composition patterns

<!-- delta merge @ 2026-05-10 21:25 UTC -->

- _(discovery | 2026-05-10)_ **Current ~/ws/ workspace layout surveyed before reorganization**
  Workspace has cache/, data/, and git/ directories with tne-data, temporal, and presents subdirectories under data/.

<!-- delta merge @ 2026-05-11 17:10 UTC -->

- _(discovery | 2026-05-10)_ **LiteLLM still failing in make ai-local target**
  make ai-local command continues to fail with litellm component issue despite previous fixes
- _(discovery | 2026-05-10)_ **LiteLLM port binding conflict with orphaned processes**
  LiteLLM process 95318 bound to wrong port 35578 while orphaned process 20422 holds port 4000
- _(discovery | 2026-05-10)_ **PR #34 CI failures due to GitHub Actions runner starvation**
  CI checks failed because jobs waited 24 hours for a runner, not due to test failures
- _(discovery | 2026-05-10)_ **LiteLLM startup logic not found in install-ai.sh or main Makefile**
  install-ai.sh handles configuration only; actual setsid backgrounding command located elsewhere in included makefiles
- _(discovery | 2026-05-10)_ **Configuration inconsistencies found in include.ai.mk**
  WS_DIR has typo (wsn not ws), TEMPORAL_DB uses legacy path, MLFLOW_DIR reference needs update
- _(discovery | 2026-05-10)_ **Pre-migration workspace state confirmed**
  Database and log directories do not exist; mlflow.db confirmed in legacy location ~/ws/git/src/bin/

<!-- delta merge @ 2026-05-12 10:12 UTC -->

- _(discovery | 2026-05-11)_ **Confirmed cto-dev21-stamp-skills.sh does not exist in repository**
  Only four cto-dev21 stamp scripts exist; per-skill hash stamping script never created
- _(discovery | 2026-05-11)_ **Per-skill hash stamping script missing or not executable**
  cto-dev21-stamp-skills.sh not found or lacks execute permissions during version stamp workflow
- _(discovery | 2026-05-11)_ **PR #1842 was already merged before explicit merge command**
  Pull request for Principle XI ethos update had auto-merged or been merged externally
- _(discovery | 2026-05-11)_ **install-ai.sh creates generic lms-local fallback only**
  Script generates single lmstudio entry pointing to openai/local, not per-model lms-\* registrations
- _(discovery | 2026-05-11)_ **LMStudio and litellm use different model naming conventions**
  lms ls includes vendor prefixes while litellm config uses lms- prefix without vendor path
- _(discovery | 2026-05-11)_ **LiteLLM requires OPENAI_API_KEY for LMStudio endpoints**
  LiteLLM's LMStudio integration fails without OPENAI_API_KEY environment variable configuration
- _(discovery | 2026-05-11)_ **LiteLLM data transmission to LMS investigation initiated**
  User suspects LiteLLM is not sending data to LMS monitoring system
- _(discovery | 2026-05-11)_ **start_server_double_fork uses setsid and inline environment variables for process isolation**
  Macro spawns isolated background processes via setsid with double-fork, passing environment variables inline before command, not via shell export inheritance
- _(discovery | 2026-05-11)_ **LiteLLM server starts without LM_STUDIO_API_TOKEN environment variable**
  litellm target spawns server with only ANTHROPIC_API_KEY and DATABASE_URL, missing LM_STUDIO_API_TOKEN needed for LM Studio communication
- _(discovery | 2026-05-11)_ **ai-local Make target orchestrates sidecar services without visible token export**
  ai-local target depends on postgres, redis, mlflow, litellm, temporal, ccr, and lms-server but no LM_STUDIO_API_TOKEN export found in target definition
- _(discovery | 2026-05-11)_ **LiteLLM mixed-auth architecture routes Claude models to Anthropic cloud**
  Configuration intentionally sends Claude models to cloud using Max plan OAuth while local models use LM Studio
- _(discovery | 2026-05-11)_ **LiteLLM routing requests to cloud services**
  LiteLLM is processing requests but routing traffic to cloud endpoints instead of local infrastructure
- _(discovery | 2026-05-11)_ **LiteLLM observability and provider configuration in install-ai.sh**
  LiteLLM routes to MLflow for observability and includes LM Studio at localhost:1234/v1
- _(discovery | 2026-05-11)_ **LiteLLM proxy routes to local LM Studio models**
  LiteLLM proxy config includes 12 lms-\* models routing to localhost:1234 LM Studio instance
- _(discovery | 2026-05-11)_ **TNE plugin installed in marketplace subdirectory**
  TNE plugin located in marketplaces/tne-plugins/ rather than plugins/tne/
- _(discovery | 2026-05-11)_ **Claude Code documentation URL structure and /plugin command verification attempt**
  Three redirects traced documentation from docs.anthropic.com to code.claude.com; overview page fetched but specific /plugin commands not yet found
- _(discovery | 2026-05-11)_ **Claude Code plugin commit pinning design rationale and development workflow**
  Subagent research revealed plugin SHA pinning ensures reproducibility; no auto-update exists; worktrees enable local development
- _(discovery | 2026-05-11)_ **Researched Claude Code plugin management documentation**
  Fetched documentation on plugin caching, commit pinning, and auto-update mechanisms
- _(discovery | 2026-05-11)_ **LiteLLM launched by claude-mem observer system not Claude Code hooks**
  Latest op run litellm process cwd is claude-mem/observer-sessions indicating supervisor manages litellm lifecycle with periodic restarts
- _(discovery | 2026-05-11)_ **Multiple litellm instances running concurrently with port 4000 contention**
  Five separate op run litellm processes active with launchd parent competing for port 4000 causing startup delays and instability
- _(discovery | 2026-05-11)_ **SessionStart hook monitors litellm but does not launch it; Stop hook kills port 4000**
  session-start-cai-dispatcher marks litellm as externally managed with no auto-start, while stop-cai-litellm sends SIGTERM to port 4000 listener on session end
- _(discovery | 2026-05-11)_ **LiteLLM lifecycle managed by TNE plugin session hooks**
  Claude Code SessionStart hook launches litellm via op run and Stop hook terminates it when session ends
- _(discovery | 2026-05-11)_ **LITELLM_MASTER_KEY requires login shell via op inject but Makefile uses non-login bash**
  install-ai.sh configures secrets via op inject in login shells but Makefile litellm target uses non-interactive bash losing secret injection
- _(discovery | 2026-05-11)_ **LiteLLM shutdown was clean but lacked LITELLM_MASTER_KEY configuration**
  Log shows orderly Uvicorn shutdown sequence and critical warning that LITELLM_MASTER_KEY was not set at startup
- _(discovery | 2026-05-11)_ **LiteLLM process died when op run parent exited**
  Both op run and litellm processes terminated, confirming litellm lifecycle is bound to op run parent process
- _(discovery | 2026-05-11)_ **LiteLLM launched via Makefile double-fork daemonization pattern**
  Makefile litellm target uses start_server_double_fork macro to launch litellm as background daemon with database and API key configuration
- _(discovery | 2026-05-11)_ **LiteLLM runs as launchd service with 1Password secret injection**
  op run litellm process is launched directly by launchd as system service, not via Makefile or shell session
- _(discovery | 2026-05-11)_ **LiteLLM cold start binds to temporary port before moving to target port**
  LiteLLM process initially listens on port 30950 during startup, then transitions to port 4000 after approximately 21 seconds
- _(discovery | 2026-05-11)_ **Makefile ai-run target routes all API calls through LiteLLM proxy**
  Make target configures environment variables to redirect Anthropic and OpenAI SDK calls to local LiteLLM proxy with master key authentication
- _(discovery | 2026-05-11)_ **Python litellm child process running but not binding to port 4000**
  Process exists as child of op run wrapper but fails to open network socket, port remains closed
- _(discovery | 2026-05-11)_ **op run litellm processes spawned from Claude Code sessions, not system automation**
  Process environment reveals AI_AGENT=claude-code and CLAUDE_MEM variables, indicating harness-spawned processes later orphaned
- _(discovery | 2026-05-11)_ **Multiple orphaned op run litellm processes found, source of launch remains unidentified**
  Two separate op run wrapper processes discovered running simultaneously, but no configuration files reference litellm startup
- _(discovery | 2026-05-11)_ **LiteLLM is being launched through 1Password CLI wrapper "op run" with launchd parent**
  Process snapshot reveals op run wrapper managing litellm execution, orphaned to launchd as parent process
- _(discovery | 2026-05-11)_ **SIGTERM source not from Claude Code hooks, launchd, or crontab**
  Investigation ruled out common automation sources, signal must originate from different process or system mechanism
- _(discovery | 2026-05-11)_ **LiteLLM is terminated by external SIGTERM signal, not internal failure**
  Signal trap confirmed process receives SIGTERM from external source, exits with code 143
- _(discovery | 2026-05-11)_ **LiteLLM logs show no error before spontaneous shutdown, only MASTER_KEY warning**
  Service logs successful startup and immediate shutdown with no failure messages or exceptions between them
- _(discovery | 2026-05-11)_ **LiteLLM spontaneously shuts down after 10-15 seconds without external trigger**
  Service consistently dies on its own after brief operation period, unrelated to prisma operations
- _(discovery | 2026-05-11)_ **LiteLLM sometimes survives prisma db push when given sufficient initialization time**
  Service survived prisma database operations after 8 second stabilization period, showing timing-dependent behavior
- _(discovery | 2026-05-11)_ **LiteLLM runs stably with empty ANTHROPIC_API_KEY, ruling out auth as shutdown cause**
  Service survived 12 seconds with empty API key, confirming prisma database interference is the actual issue
- _(discovery | 2026-05-11)_ **prisma db push kills running LiteLLM by interfering with shared PostgreSQL database**
  Running prisma db push against litellm database while service is running causes immediate shutdown
- _(discovery | 2026-05-11)_ **LiteLLM shuts down gracefully after first health check during make litellm**
  Service starts successfully, responds to one readiness check, then immediately initiates graceful shutdown
- _(discovery | 2026-05-11)_ **LiteLLM repeatedly crashes after startup due to Prisma schema errors**
  Log analysis shows 33 startups vs 32 shutdowns with Prisma field errors causing immediate crashes
- _(discovery | 2026-05-11)_ **Database schema already in sync despite Prisma client errors**
  Manual prisma db push revealed database has correct schema, client regeneration likely fixed the errors
- _(discovery | 2026-05-11)_ **LiteLLM Prisma client out of sync with database schema**
  Database has required columns but generated Prisma client cannot find them
- _(discovery | 2026-05-11)_ **LiteLLM experiencing restart cycles due to Prisma schema field error**
  LiteLLM repeatedly crashes with field not found error despite field existing in schema
- _(discovery | 2026-05-11)_ **LiteLLM process count query initiated**
  User investigating number of running LiteLLM instances in the system
- _(discovery | 2026-05-11)_ **LiteLLM multi-process architecture discovered through process inspection**
  LiteLLM spawns multiple worker processes (3 by default) via uvicorn/gunicorn fork model

<!-- delta merge @ 2026-05-16 19:07 UTC -->

- _(discovery | 2026-05-13)_ **TNE-CONTEXT concurrent-safe write script documented but not implemented**
  p-cai-mem2 skill specifies scripts/cai-umb-write.py for multi-session safety but script is absent
- _(discovery | 2026-05-13)_ **p-cai-mem2 concurrent-safe UMB write script absent from repository**
  Skill documents concurrent-safe write protocol but implementation falls back to direct Edit/Write tools
- _(discovery | 2026-05-12)_ **Submodule manages worktrees in parent's .git/modules directory**
  All worktree registrations stored in parent repository modules path, with checkout paths in submodule .worktree folder
- _(discovery | 2026-05-12)_ **tne-plugins repository is a git submodule**
  Repository .git is a file pointing to parent's modules directory, not a standalone git directory
- _(discovery | 2026-05-12)_ **No rc1 branch exists for orphaned bump-v0.9-rc1 directory**
  Directory contains only plugins subdirectory with no git linkage and no corresponding branch in repository
- _(discovery | 2026-05-12)_ **bump-v0.9-rc1 directory has no .git file and is not a git repository**
  Directory lacks .git file required for worktree operation; multiple other worktrees are properly registered
- _(discovery | 2026-05-12)_ **bump-v0.9-rc1 directory is not a registered git worktree**
  Directory in .worktree/bump-v0.9-rc1 exists but git worktree list shows no registration for it
- _(discovery | 2026-05-12)_ **Worktree can read git objects but index is missing file entries**
  Git show command successfully reads plugin.json from worktree but git ls-files shows no entries
- _(discovery | 2026-05-12)_ **Worktree index missing files despite being at same commit as main repository**
  Both worktree and main repo at commit c6f8fd05e but worktree git index excludes tracked plugin.json
- _(discovery | 2026-05-12)_ **Worktree git state doesn't recognize tracked plugin.json**
  Git checkout from worktree fails with pathspec error despite file being tracked at repository HEAD
- _(discovery | 2026-05-12)_ **Worktree missing tracked .claude-plugin files**
  Worktree .claude-plugin directory is empty despite plugin.json and README.md being git-tracked at HEAD
- _(discovery | 2026-05-12)_ **Current plugin version is v0.9-beta10+2572**
  TNE plugin.json shows version v0.9-beta10+2572 with 1107 skills and 239.6K total lines.
- _(discovery | 2026-05-12)_ **Marketplace generator extracts version from plugin descriptions**
  Version tags like v0.9-rc1 must be present in plugin.json descriptions; the stamper preserves them.
- _(discovery | 2026-05-12)_ **Version stamping infrastructure uses multiple scripts**
  Plugin version tracking spans marketplace generation, skill stamping, and README generation scripts.
- _(discovery | 2026-05-12)_ **Version number discrepancy between plugin.json and git tags**
  plugin.json contains v0.9-beta10+2568 while latest git tag shows v0.9-beta6
- _(discovery | 2026-05-12)_ **Repository state investigation for version reversion issue**
  Local tne-plugins main branch confirmed synchronized with origin/main at commit a379bab79
- _(discovery | 2026-05-12)_ **tne-plugins at v0.9.0-alpha.4 with recent ProcessWorkflow serialization fix**
  Current plugin cache based on commit 3aa9b33e6, recent fix serializes parallel step reviews
- _(discovery | 2026-05-12)_ **p-cai-mem2 skill updated with concurrent-safe write protocol**
  Skill now documents umb-write.py for multi-session file-lock safety, but script is absent from repo

<!-- delta merge @ 2026-05-21 02:45 UTC -->

- _(discovery | 2026-05-19)_ **llama.cpp b9200 router mode auto-loading behavior**
  Router discovers models from flat directory, auto-loads on request, returns content in reasoning_content field
- _(discovery | 2026-05-13)_ **TNE-CONTEXT concurrent-safe write script documented but not implemented**
  p-cai-mem2 skill specifies scripts/cai-umb-write.py for multi-session safety but script is absent
- _(discovery | 2026-05-13)_ **p-cai-mem2 concurrent-safe UMB write script absent from repository**
  Skill documents concurrent-safe write protocol but implementation falls back to direct Edit/Write tools
- _(discovery | 2026-05-12)_ **Submodule manages worktrees in parent's .git/modules directory**
  All worktree registrations stored in parent repository modules path, with checkout paths in submodule .worktree folder
- _(discovery | 2026-05-12)_ **tne-plugins repository is a git submodule**
  Repository .git is a file pointing to parent's modules directory, not a standalone git directory
- _(discovery | 2026-05-12)_ **No rc1 branch exists for orphaned bump-v0.9-rc1 directory**
  Directory contains only plugins subdirectory with no git linkage and no corresponding branch in repository
- _(discovery | 2026-05-12)_ **bump-v0.9-rc1 directory has no .git file and is not a git repository**
  Directory lacks .git file required for worktree operation; multiple other worktrees are properly registered
- _(discovery | 2026-05-12)_ **bump-v0.9-rc1 directory is not a registered git worktree**
  Directory in .worktree/bump-v0.9-rc1 exists but git worktree list shows no registration for it
- _(discovery | 2026-05-12)_ **Worktree can read git objects but index is missing file entries**
  Git show command successfully reads plugin.json from worktree but git ls-files shows no entries
- _(discovery | 2026-05-12)_ **Worktree index missing files despite being at same commit as main repository**
  Both worktree and main repo at commit c6f8fd05e but worktree git index excludes tracked plugin.json
- _(discovery | 2026-05-12)_ **Worktree git state doesn't recognize tracked plugin.json**
  Git checkout from worktree fails with pathspec error despite file being tracked at repository HEAD
- _(discovery | 2026-05-12)_ **Worktree missing tracked .claude-plugin files**
  Worktree .claude-plugin directory is empty despite plugin.json and README.md being git-tracked at HEAD
- _(discovery | 2026-05-12)_ **Current plugin version is v0.9-beta10+2572**
  TNE plugin.json shows version v0.9-beta10+2572 with 1107 skills and 239.6K total lines.
- _(discovery | 2026-05-12)_ **Marketplace generator extracts version from plugin descriptions**
  Version tags like v0.9-rc1 must be present in plugin.json descriptions; the stamper preserves them.
- _(discovery | 2026-05-12)_ **Version stamping infrastructure uses multiple scripts**
  Plugin version tracking spans marketplace generation, skill stamping, and README generation scripts.
- _(discovery | 2026-05-12)_ **Version number discrepancy between plugin.json and git tags**
  plugin.json contains v0.9-beta10+2568 while latest git tag shows v0.9-beta6
- _(discovery | 2026-05-12)_ **Repository state investigation for version reversion issue**
  Local tne-plugins main branch confirmed synchronized with origin/main at commit a379bab79
- _(discovery | 2026-05-12)_ **tne-plugins at v0.9.0-alpha.4 with recent ProcessWorkflow serialization fix**
  Current plugin cache based on commit 3aa9b33e6, recent fix serializes parallel step reviews
- _(discovery | 2026-05-12)_ **p-cai-mem2 skill updated with concurrent-safe write protocol**
  Skill now documents umb-write.py for multi-session file-lock safety, but script is absent from repo
- _(discovery | 2026-05-11)_ **Confirmed cto-dev21-stamp-skills.sh does not exist in repository**
  Only four cto-dev21 stamp scripts exist; per-skill hash stamping script never created
- _(discovery | 2026-05-11)_ **Per-skill hash stamping script missing or not executable**
  cto-dev21-stamp-skills.sh not found or lacks execute permissions during version stamp workflow
- _(discovery | 2026-05-11)_ **PR #1842 was already merged before explicit merge command**
  Pull request for Principle XI ethos update had auto-merged or been merged externally
- _(discovery | 2026-05-11)_ **install-ai.sh creates generic lms-local fallback only**
  Script generates single lmstudio entry pointing to openai/local, not per-model lms-\* registrations
- _(discovery | 2026-05-11)_ **LMStudio and litellm use different model naming conventions**
  lms ls includes vendor prefixes while litellm config uses lms- prefix without vendor path
- _(discovery | 2026-05-11)_ **LiteLLM requires OPENAI_API_KEY for LMStudio endpoints**
  LiteLLM's LMStudio integration fails without OPENAI_API_KEY environment variable configuration
- _(discovery | 2026-05-11)_ **LiteLLM data transmission to LMS investigation initiated**
  User suspects LiteLLM is not sending data to LMS monitoring system
- _(discovery | 2026-05-11)_ **start_server_double_fork uses setsid and inline environment variables for process isolation**
  Macro spawns isolated background processes via setsid with double-fork, passing environment variables inline before command, not via shell export inheritance
- _(discovery | 2026-05-11)_ **LiteLLM server starts without LM_STUDIO_API_TOKEN environment variable**
  litellm target spawns server with only ANTHROPIC_API_KEY and DATABASE_URL, missing LM_STUDIO_API_TOKEN needed for LM Studio communication
- _(discovery | 2026-05-11)_ **ai-local Make target orchestrates sidecar services without visible token export**
  ai-local target depends on postgres, redis, mlflow, litellm, temporal, ccr, and lms-server but no LM_STUDIO_API_TOKEN export found in target definition
- _(discovery | 2026-05-11)_ **LiteLLM mixed-auth architecture routes Claude models to Anthropic cloud**
  Configuration intentionally sends Claude models to cloud using Max plan OAuth while local models use LM Studio
- _(discovery | 2026-05-11)_ **LiteLLM routing requests to cloud services**
  LiteLLM is processing requests but routing traffic to cloud endpoints instead of local infrastructure
- _(discovery | 2026-05-11)_ **LiteLLM observability and provider configuration in install-ai.sh**
  LiteLLM routes to MLflow for observability and includes LM Studio at localhost:1234/v1
- _(discovery | 2026-05-11)_ **LiteLLM proxy routes to local LM Studio models**
  LiteLLM proxy config includes 12 lms-\* models routing to localhost:1234 LM Studio instance
- _(discovery | 2026-05-11)_ **TNE plugin installed in marketplace subdirectory**
  TNE plugin located in marketplaces/tne-plugins/ rather than plugins/tne/
- _(discovery | 2026-05-11)_ **Claude Code documentation URL structure and /plugin command verification attempt**
  Three redirects traced documentation from docs.anthropic.com to code.claude.com; overview page fetched but specific /plugin commands not yet found
- _(discovery | 2026-05-11)_ **Claude Code plugin commit pinning design rationale and development workflow**
  Subagent research revealed plugin SHA pinning ensures reproducibility; no auto-update exists; worktrees enable local development
- _(discovery | 2026-05-11)_ **Researched Claude Code plugin management documentation**
  Fetched documentation on plugin caching, commit pinning, and auto-update mechanisms
- _(discovery | 2026-05-11)_ **LiteLLM launched by claude-mem observer system not Claude Code hooks**
  Latest op run litellm process cwd is claude-mem/observer-sessions indicating supervisor manages litellm lifecycle with periodic restarts
- _(discovery | 2026-05-11)_ **Multiple litellm instances running concurrently with port 4000 contention**
  Five separate op run litellm processes active with launchd parent competing for port 4000 causing startup delays and instability
- _(discovery | 2026-05-11)_ **SessionStart hook monitors litellm but does not launch it; Stop hook kills port 4000**
  session-start-cai-dispatcher marks litellm as externally managed with no auto-start, while stop-cai-litellm sends SIGTERM to port 4000 listener on session end
- _(discovery | 2026-05-11)_ **LiteLLM lifecycle managed by TNE plugin session hooks**
  Claude Code SessionStart hook launches litellm via op run and Stop hook terminates it when session ends
- _(discovery | 2026-05-11)_ **LITELLM_MASTER_KEY requires login shell via op inject but Makefile uses non-login bash**
  install-ai.sh configures secrets via op inject in login shells but Makefile litellm target uses non-interactive bash losing secret injection
- _(discovery | 2026-05-11)_ **LiteLLM shutdown was clean but lacked LITELLM_MASTER_KEY configuration**
  Log shows orderly Uvicorn shutdown sequence and critical warning that LITELLM_MASTER_KEY was not set at startup
- _(discovery | 2026-05-11)_ **LiteLLM process died when op run parent exited**
  Both op run and litellm processes terminated, confirming litellm lifecycle is bound to op run parent process
- _(discovery | 2026-05-11)_ **LiteLLM launched via Makefile double-fork daemonization pattern**
  Makefile litellm target uses start_server_double_fork macro to launch litellm as background daemon with database and API key configuration
- _(discovery | 2026-05-11)_ **LiteLLM runs as launchd service with 1Password secret injection**
  op run litellm process is launched directly by launchd as system service, not via Makefile or shell session
- _(discovery | 2026-05-11)_ **LiteLLM cold start binds to temporary port before moving to target port**
  LiteLLM process initially listens on port 30950 during startup, then transitions to port 4000 after approximately 21 seconds
- _(discovery | 2026-05-11)_ **Makefile ai-run target routes all API calls through LiteLLM proxy**
  Make target configures environment variables to redirect Anthropic and OpenAI SDK calls to local LiteLLM proxy with master key authentication
- _(discovery | 2026-05-11)_ **Python litellm child process running but not binding to port 4000**
  Process exists as child of op run wrapper but fails to open network socket, port remains closed
- _(discovery | 2026-05-11)_ **op run litellm processes spawned from Claude Code sessions, not system automation**
  Process environment reveals AI_AGENT=claude-code and CLAUDE_MEM variables, indicating harness-spawned processes later orphaned
- _(discovery | 2026-05-11)_ **Multiple orphaned op run litellm processes found, source of launch remains unidentified**
  Two separate op run wrapper processes discovered running simultaneously, but no configuration files reference litellm startup
- _(discovery | 2026-05-11)_ **LiteLLM is being launched through 1Password CLI wrapper "op run" with launchd parent**
  Process snapshot reveals op run wrapper managing litellm execution, orphaned to launchd as parent process
- _(discovery | 2026-05-11)_ **SIGTERM source not from Claude Code hooks, launchd, or crontab**
  Investigation ruled out common automation sources, signal must originate from different process or system mechanism
- _(discovery | 2026-05-11)_ **LiteLLM is terminated by external SIGTERM signal, not internal failure**
  Signal trap confirmed process receives SIGTERM from external source, exits with code 143
- _(discovery | 2026-05-11)_ **LiteLLM logs show no error before spontaneous shutdown, only MASTER_KEY warning**
  Service logs successful startup and immediate shutdown with no failure messages or exceptions between them
- _(discovery | 2026-05-11)_ **LiteLLM spontaneously shuts down after 10-15 seconds without external trigger**
  Service consistently dies on its own after brief operation period, unrelated to prisma operations
- _(discovery | 2026-05-11)_ **LiteLLM sometimes survives prisma db push when given sufficient initialization time**
  Service survived prisma database operations after 8 second stabilization period, showing timing-dependent behavior
- _(discovery | 2026-05-11)_ **LiteLLM runs stably with empty ANTHROPIC_API_KEY, ruling out auth as shutdown cause**
  Service survived 12 seconds with empty API key, confirming prisma database interference is the actual issue
- _(discovery | 2026-05-11)_ **prisma db push kills running LiteLLM by interfering with shared PostgreSQL database**
  Running prisma db push against litellm database while service is running causes immediate shutdown
- _(discovery | 2026-05-11)_ **LiteLLM shuts down gracefully after first health check during make litellm**
  Service starts successfully, responds to one readiness check, then immediately initiates graceful shutdown
- _(discovery | 2026-05-11)_ **LiteLLM repeatedly crashes after startup due to Prisma schema errors**
  Log analysis shows 33 startups vs 32 shutdowns with Prisma field errors causing immediate crashes
- _(discovery | 2026-05-11)_ **Database schema already in sync despite Prisma client errors**
  Manual prisma db push revealed database has correct schema, client regeneration likely fixed the errors
- _(discovery | 2026-05-11)_ **LiteLLM Prisma client out of sync with database schema**
  Database has required columns but generated Prisma client cannot find them
- _(discovery | 2026-05-11)_ **LiteLLM experiencing restart cycles due to Prisma schema field error**
  LiteLLM repeatedly crashes with field not found error despite field existing in schema
- _(discovery | 2026-05-11)_ **LiteLLM process count query initiated**
  User investigating number of running LiteLLM instances in the system
- _(discovery | 2026-05-11)_ **LiteLLM multi-process architecture discovered through process inspection**
  LiteLLM spawns multiple worker processes (3 by default) via uvicorn/gunicorn fork model
- _(discovery | 2026-05-10)_ **LiteLLM still failing in make ai-local target**
  make ai-local command continues to fail with litellm component issue despite previous fixes
- _(discovery | 2026-05-10)_ **LiteLLM port binding conflict with orphaned processes**
  LiteLLM process 95318 bound to wrong port 35578 while orphaned process 20422 holds port 4000

<!-- delta merge @ 2026-05-21 07:39 UTC -->

- _(discovery | 2026-05-21)_ **LiteLLM proxy mixed-auth configuration for Claude Code Max plan**
  Configuration implements billing segregation between flat-rate Claude models and PAYG models with observability and caching.
- _(discovery | 2026-05-21)_ **LiteLLM configuration file locations**
  Discovered multiple LiteLLM config.yaml locations across user config, chezmoi, and project directories
- _(discovery | 2026-05-21)_ **Located llama-server and litellm configuration in installation scripts**
  AI infrastructure references found in install-ai.sh, install-1password.sh, and MLflow trace artifacts
- _(discovery | 2026-05-21)_ **Extracted llama-server cache and capacity configuration parameters**
  Documented llama-server CLI parameters for prompt caching, KV cache management, and memory limits from official manual
- _(discovery | 2026-05-21)_ **Researched liteLLM caching and proxy configuration**
  Investigated liteLLM's Redis-based caching system and proxy pass-through parameters for llama.cpp integration
- _(discovery | 2026-05-21)_ **llama.cpp cache configuration parameters research findings**
  Researched llama.cpp cache parameters for prompt caching configuration with litellm integration
- _(discovery | 2026-05-21)_ **llama-server slot-based KV cache reuse mechanism details**
  Slots manage independent KV caches with automatic similarity matching via -sps parameter and manual control via id_slot
- _(discovery | 2026-05-21)_ **llama.cpp KV cache persistence mechanisms for llama-server**
  llama-server uses slot-save-path and cache_prompt API parameter for persistent KV caching, not prompt-cache flags
- _(discovery | 2026-05-21)_ **llama.cpp advanced memory and caching optimizations**
  Research revealed KV cache data types, mmap/mlock memory management, prompt caching, micro-batching, and Flash Attention features.
- _(discovery | 2026-05-21)_ **llama.cpp server command-line flags for performance tuning**
  Research identified critical flags for GPU offloading, threading, parallel requests, and continuous batching configuration.

<!-- delta merge @ 2026-06-01 17:57 UTC -->

- _(discovery | 2026-06-01)_ **Mac 100% CPU Root Cause: AVG Daemon Spin Loop After Restart**
  com.avg.daemon restarted without ~/ws exclusion, causing 203% CPU spin; exclusion lost during daemon lifecycle.
- _(discovery | 2026-06-01)_ **Gap Identified: No End-to-End Department Creation Orchestrator**
  p-cai-fleet6 scaffolds stubs only; no skill covers full scaffold→fill→PR→sync workflow in one invocation.
- _(discovery | 2026-06-01)_ **No end-to-end department creation orchestrator exists in TNE fleet**
  p-cai-fleet6-create-department only scaffolds empty stubs without domain logic, docs, or deltaprop
- _(discovery | 2026-06-01)_ **AVG daemon CPU usage resolved after restart and settling period**
  AVG daemon CPU dropped from 203% to 0% approximately 50 seconds after restart
- _(discovery | 2026-06-01)_ **AVG Antivirus exclusion script found and active**
  avg-exclude.sh manages AVG path exclusions; workspace already excluded but AVG daemon consuming 203% CPU
- _(discovery | 2026-06-01)_ **Mac 100% CPU caused by Spotlight, iTerm2, AVG, and multiple Claude sessions**
  Diagnosed CPU overload with corespotlightd at 139%, iTerm2 at 107%, AVG at 53%, and 6 concurrent Claude sessions
- _(discovery | 2026-06-01)_ **include.avg.mk is orphaned—no active references in codebase**
  AVG antivirus exclusion Makefile include exists but is not included by any Makefile or script
- _(discovery | 2026-06-01)_ **TNE-CONTEXT directory lookup does not use shell find commands**
  Investigation ruled out filesystem traversal commands as cause of 100% CPU utilization in hooks
- _(discovery | 2026-06-01)_ **TNE plugin scripts use scoped find commands not broad home directory scans**
  Found safe find usage with maxdepth limits in specific subdirectories; no source found for expensive unscoped scan
- _(discovery | 2026-06-01)_ **Expensive find /Users/rich TNE-CONTEXT process completed and terminated**
  PID 90852 consuming 25.6% CPU no longer running; only Apple Find My services remain
- _(discovery | 2026-06-01)_ **TNE plugin hooks use Python path walking not shell find command**
  Ruled out TNE plugin hooks as source of expensive find /Users/rich scan consuming 25.6% CPU
- _(discovery | 2026-05-31)_ **ccr-code routing shim discovered for alternative model access**
  ccr-code is a bash wrapper that proxies Claude Code through claude-code-router to alternative models
- _(discovery | 2026-05-31)_ **minimax-m2.7 model not accessible**
  Model selection error indicates minimax-m2.7 does not exist or is not accessible in current environment
- _(discovery | 2026-05-31)_ **minimax-m2.7 model unavailable in Claude Code**
  Model selection error indicates minimax-m2.7 does not exist or user lacks access
- _(discovery | 2026-05-31)_ **minimax model not found in configuration files**
  Search for minimax references in JSON configuration files returned no results
- _(discovery | 2026-05-28)_ **MLflow creating mlruns directory in wrong location**
  MLflow creates mlruns directory locally instead of directing to $WS_DIR workspace directory
- _(discovery | 2026-05-25)_ **LiteLLM proxy rejects kimi-k2.6 special tokens with no fallback**
  kimi-k2.6 model group triggers disallowed token error and has no configured fallback group
- _(discovery | 2026-05-25)_ **cliproxyapi port configuration mismatch between include.ai.mk and litellm config**
  include.ai.mk expects cliproxyapi on port 8317, but litellm config.yaml configures Gemini models to use port 8080
- _(discovery | 2026-05-25)_ **LiteLLM UI serves Next.js application via /ui redirect**
  LiteLLM proxy on port 4000 redirects /ui to /ui/ and serves a React Next.js dashboard application
- _(discovery | 2026-05-25)_ **PR 2110 branch already merged into main via different path**
  Rebase skipped commit 1e1178c70 because changes already exist in origin/main
- _(discovery | 2026-05-25)_ **MLflow tracking logs to local mlruns instead of workspace directory**
  MLflow creates local mlruns directory despite $WS_DIR configuration expectation
- _(discovery | 2026-05-25)_ **MLflow creating mlruns in wrong directory**
  MLflow defaults to creating mlruns locally instead of respecting $WS_DIR configuration
- _(discovery | 2026-05-25)_ **LiteLLM does not read mlflow_tracking_uri from config**
  The litellm_settings.mlflow_tracking_uri YAML config key is not referenced in LiteLLM source code
- _(discovery | 2026-05-25)_ **LiteLLM MLflow integration silently swallows exceptions**
  All MLflow logging errors are caught and logged only at debug level preventing failure visibility
- _(discovery | 2026-05-25)_ **LiteLLM sidecar PostgreSQL connection failures**
  LiteLLM proxy repeatedly fails to connect to PostgreSQL with FATAL terminating connection errors
- _(discovery | 2026-05-25)_ **MLflow storage location differs between server and direct-write modes**
  Server mode writes to $WS_DIR/db, callback direct-write mode writes to $WS_DIR/mlruns
- _(discovery | 2026-05-25)_ **MLflow server can be started via make targets but is optional**
  make mlflow target starts server with proper backend-store-uri but LiteLLM callback works without it
- _(discovery | 2026-05-25)_ **MLflow traces writing to CWD instead of centralized location**
  LiteLLM mlflow callback writes traces to ./mlruns when MLFLOW_TRACKING_URI unset
- _(discovery | 2026-05-25)_ **Makefile ai target location traced to include.ai.mk**
  Main Makefile delegates ai targets to included fragment file include.ai.mk

<!-- delta merge @ 2026-06-01 18:48 UTC -->

- _(discovery | 2026-06-01)_ **sys-optimize.sh PR #42 already merged to main**
  Investigation revealed PR #42 merged at 2026-06-01T06:36:46Z; local main already up to date with commit b7513b4

<!-- delta merge @ 2026-06-01 23:51 UTC -->

- _(discovery | 2026-06-01)_ **TNE Fleet Department Architecture and Bootstrap Process**
  p-cai-fleet6-create-department scaffolds seven standard slots for new CXO roles following r-cai-fleet111 department structure
- _(discovery | 2026-06-01)_ **CIO Skills for Host Management and Performance Issues**
  TNE fleet includes cio32-administer-machine and cio28-analyze-system-performance for managing host resources and diagnosing performance problems
- _(discovery | 2026-06-01)_ **Right-click Open method no longer works in macOS Tahoe**
  Manual Gatekeeper override via right-click Open disabled in Tahoe requiring command-line fixes
- _(discovery | 2026-06-01)_ **macOS Tahoe "app is damaged" error fix using xattr -cr**
  Command sudo xattr -cr resolves damaged app error distinct from quarantine blocking
- _(discovery | 2026-06-01)_ **macOS Tahoe Gatekeeper quarantine bypass methods**
  Identified working workarounds for Gatekeeper restrictions in macOS Tahoe 26

<!-- delta merge @ 2026-06-10 03:56 UTC -->

- _(discovery | 2026-06-05)_ **Mise configuration hierarchy confirmed with empty global config**
  Global config.toml empty while project .tool-versions in ~/ws/git/src/ defines six runtime versions
- _(discovery | 2026-06-05)_ **Mise warning sourced from global config file**
  Found ~/.config/mise/config.toml specifying multiple tool versions including go, java, node 24, python 3.11-3.13, rust, and uv
- _(discovery | 2026-06-05)_ **No mise config files found in current directory**
  Search in /Users/rich/ws/git/src/bin returned no .tool-versions, .mise.toml, or mise.toml files

<!-- delta merge @ 2026-07-24 00:20 UTC -->

- _(discovery | 2026-07-14)_ **Duplicate Worktrees for iOS App Removal**
  Two parallel worktrees contain overlapping work on iOS app removal with slightly different script naming.
- _(discovery | 2026-07-14)_ **iOS App Management Scripts Validated**
  Scripts for purging iPhone/iPad apps on Apple Silicon Macs and disabling auto-install work correctly in dry-run mode.
- _(discovery | 2026-07-14)_ **Plugin editing requires worktree isolation per r-cai-arch96**
  Ethos rule r-cai-arch96-worktree-discipline mandates all plugin source mutations execute inside git worktrees
- _(discovery | 2026-07-14)_ **superfan.app removal investigation started**
  Created worktree feat/cio-ios-app-removal to remove iOS app; p-cio-host-mac3-ops scripts directory is empty
- _(discovery | 2026-07-13)_ **p-cio-host-mac3-ops scripts directory empty despite documented operations**
  SKILL.md documents five operations with script paths but scripts/ contains only .gitkeep placeholder
- _(discovery | 2026-07-13)_ **r-cto-dev153 rule already exists preventing simple sequential numbering**
  Multiple r-cto-dev153-\* rules exist requiring next automation-preference rule to use r-cto-dev170 or find gap
- _(discovery | 2026-07-13)_ **Agent spawn context isolation confirmed across multiple instances**
  Spawned agents consistently lose their creation prompt context and require spec resends
- _(discovery | 2026-07-13)_ **Agent spawn lost context and working directory specification**
  Spawned agent couldn't access its own prompt spec or work in the specified repository
- _(discovery | 2026-07-13)_ **allowAutomaticAppDownloads MDM key exists only for iOS/watchOS, not macOS**
  Apple's MDM schema confirms no restriction keys exist for iOS app toggles on Mac
- _(discovery | 2026-07-13)_ **No defaults or MDM keys exist for iOS app toggles on macOS**
  Web search confirmed no programmatic access to disable iPhone/iPad app settings on Mac
- _(discovery | 2026-07-13)_ **122 auto-installed iOS apps identified on Mac**
  Mac has 122 iOS/iPadOS apps auto-synced from App Store across devices setting
- _(discovery | 2026-07-10)_ **Unit test failure: litellm-start.sh incorrectly injects disabled keys**
  Test 14 failed because litellm-start.sh injects API keys that should be disabled or excluded
- _(discovery | 2026-07-10)_ **AI stack unit tests validate check-ai.sh script behavior**
  Test suite confirms check-ai.sh validates binaries, configs, and handles flags correctly with 18 total tests
- _(discovery | 2026-07-10)_ **litellm-start.sh test coverage verified in ai-stack.bats**
  Test suite validates API key injection, disabled key exclusion, and configuration correctness for litellm startup
- _(discovery | 2026-07-10)_ **Testing litellm.sh startup and p-cto integration**
  User initiated testing of litellm.sh service start script and p-cto merge functionality
- _(discovery | 2026-07-10)_ **litellm-start.sh missing exec command after staged changes**
  Staged changes removed the final exec litellm command line from litellm-start.sh

<!-- delta merge @ 2026-10-13 07:35 UTC -->

- _(discovery | 2026-10-06)_ **Remote branch deletion also timed out after 120 seconds**
  Dedicated git push --delete for 5 superseded branches backgrounded as task b6kyet34n without result
- _(discovery | 2026-10-06)_ **Remote branches for 5 superseded worktrees still exist on origin**
  Background task deleted local branches but remote deletion failed or was skipped
- _(discovery | 2026-10-06)_ **Worktree cleanup command timed out after 2 minutes with unknown outcome**
  5 superseded worktree removal operation backgrounded and exceeded 120s timeout without visible result
- _(discovery | 2026-10-06)_ **shared-skill-plugin-system: 8-week-old Claude-to-Hermes adapter awaiting merge**
  Clean feature branch adds sync-claude-plugin-to-hermes.sh converter script in parent repo worktree
- _(discovery | 2026-10-06)_ **Worktree cleanup command timed out after 2 minutes with unknown outcome**
  5 superseded worktree removal operation backgrounded and exceeded 120s timeout without visible result
- _(discovery | 2026-10-06)_ **shared-skill-plugin-system: 8-week-old Claude-to-Hermes adapter awaiting merge**
  Clean feature branch adds sync-claude-plugin-to-hermes.sh converter script in parent repo worktree
- _(discovery | 2026-10-06)_ **5 closed-PR worktrees contain stale changes against deleted/renamed files**
  CLOSED PR branches work on files no longer in main after single-stack-entrypoint merge
- _(discovery | 2026-10-06)_ **GitHub Dependabot reports 15 vulnerabilities on default branch**
  Repository has 8 high, 6 moderate, and 1 low severity vulnerabilities requiring attention
- _(discovery | 2026-10-06)_ **Repository state survey shows 40+ local branches and 16 worktrees**
  Post-merge survey revealed extensive branch and worktree accumulation requiring cleanup
- _(discovery | 2026-10-06)_ **All CI checks pass on PR #261, security check completes in 6 seconds**
  Security check passed quickly, proving conditional analysis logic works; PR ready to merge without admin override
- _(discovery | 2026-10-06)_ **Security check now posts status on PR #261 (proof the fix works)**
  PR without shell/credential file changes now shows security check as pending, confirming the required status check gap is closed
- _(discovery | 2026-10-06)_ **Branch protection misconfiguration blocks safe dependency updates**
  Required security check only triggers on shell scripts but blocks all PRs including pure Python dependency updates

- _(discovery | 2026-10-06)_ **Remote branch deletion also timed out after 120 seconds**
  Dedicated git push --delete for 5 superseded branches backgrounded as task b6kyet34n without result
- _(discovery | 2026-10-06)_ **Remote branches for 5 superseded worktrees still exist on origin**
  Background task deleted local branches but remote deletion failed or was skipped

<!-- delta merge @ 2026-12-22 02:18 UTC -->

- _(discovery | 2026-12-22)_ **Fleet naming and visibility rules for ports-adapters and s-gws manifest**
  Read the r-cai-arch-ports-adapters, r-cai-arch125-visibility-callability rules and the s-gws service manifest to confirm skill naming and location conventions.
- _(discovery | 2026-12-21)_ **Skill rules use s-<system>, s-{dept}-endp\*, and s-{dept}-{clse}{nn}-{slug} naming; no s-{scope} pattern exists**
  Grep across r-cai-arch skills found no literal s-{scope}, s-{dept}, or s-{role} template in SKILL.md files, only s-{dept}-endp\* and s-{dept}-{clse4}{nn}-{slug}.
- _(discovery | 2026-12-21)_ **r-cto-dev205 fixture scoring: classifier and drift-check pass, patch-review fails on ACCEPT/REJECT outcome labels**
  Scored three r-cto-dev205-claude-permissions fixtures by running the SKILL.md rule against each task via claude -p; two passed fully, one missed two expected tokens.
- _(discovery | 2026-12-21)_ **git fetch origin main failing with SSH agent signing refusal**
  Fetch from tne-plugins origin failed because the SSH agent refused to sign the ED25519 key, while gh auth itself is valid.
- _(discovery | 2026-12-21)_ **PR #6585 merged after rebase-race retry loop**
  Auto-merge-queued PR 6585 was retried through a rebase race and merged at 20:25:35Z; retry loop behavior is expected.
- _(discovery | 2026-12-21)_ **PR 6584 merged after one lease-protected rebase push of drop-prepush-autofix branch**
  The bounded rebase-and-wait loop finished on attempt 1 with the branch pushed at 03fbfa9b78, and gh confirms the PR is MERGED.
- _(discovery | 2026-12-21)_ **Patch-review fixture expects R4 (bare -f on -C variant) to be accepted, contradicting new no-bare-force policy**
  The patch-review eval fixture still marks the git -C feat/\* -f allow rule as ACCEPT, which conflicts with the rule banning bare -f.
- _(discovery | 2026-12-21)_ **Bare -f permission rules still present in install.sh and three test fixtures after SKILL edits**
  Patched SKILL.semcomp.md to match SKILL.md, but git grep shows bare feat/\* -f allow rules remain in install.sh and tests.
- _(discovery | 2026-12-21)_ **Pre-push autofix hook missing from cai-run4 worktree promotion; permission rule drift check proposed**
  Creating edit/r-dev205-no-force worktree warned that cai-run4-pre-push-autofix.sh is absent, and the rule documents five permission-scoping requirements.
- _(discovery | 2026-12-21)_ **Force-push is soft_deny in classifier; TNE rule requires pre-authorizing it in install-claude.sh**
  The r-cto-dev205 skill documents why cto merge flows block git push --force and the canonical allow-list fix.
- _(discovery | 2026-12-21)_ **PRs 6584 and 6585 both BLOCKED after force pushes**
  Merge state check shows both PRs open and blocked; PR 6584 has squash auto-merge enabled, PR 6585 does not.
- _(discovery | 2026-12-21)_ **Force-with-lease push to PR 6585 branch succeeded**
  Force-pushed the fix-ethos7-fixtures branch with --force-with-lease, moving the remote tip from a26c6236c8 to 5bd6263fb9.
- _(discovery | 2026-12-21)_ **PR #6587 auto-merge enabled but blocked: BEHIND main, one require-tool-merge run failed before a later run passed**
  Status check shows PR OPEN with auto-merge armed, required checks mostly green, and a duplicate require-tool-merge check with mixed results.
- _(discovery | 2026-12-21)_ **Force-with-lease push to PR 6584 branch succeeded after rebase**
  Force-pushed the drop-prepush-autofix branch with --force-with-lease, overwriting the remote branch tip from 344b1c0922 to 248f054f60.
- _(discovery | 2026-12-21)_ **Ethos index rebuild script fails on missing yaml module**
  rebuild-ethos-index.py in the fleet111-drop-o-slot worktree could not run because the Python yaml module is not installed in the current interpreter.
- _(discovery | 2026-12-21)_ **fleet111 rule still has o-{role} in the slot table, Principle XI, and check C-DS**
  Grep of the drop-o-slot worktree shows the body of the fleet111 rule still carries the eight-slot framing and the conditional object-system material, so the file is not yet consistent.
- _(discovery | 2026-12-21)_ **o-{role} object-system slot is referenced across the fleet's SKILL.md files and compliance checks**
  Grep of the fleet111 rule and its dependents shows Principle XI and the conditional o-{role} slot are cited by several skills, so removing the slot has wider impact.
- _(discovery | 2026-12-21)_ **fleet111 dept-standard-slots rule defines eight reserved slots with o-{role} as conditional**
  Worktree created from origin/main; the SKILL.md rule governs reserved slot numbering and when the o-{role} object system slot is scaffolded.
- _(discovery | 2026-12-21)_ **SSH agent has no loaded identities; git fetch from origin falls back to HTTPS**
  Retrying the tne-plugins fetch showed the ssh-agent had no keys loaded, so the HTTPS remote URL was used to update origin/main.
- _(discovery | 2026-12-21)_ **SKILL.semcomp.md still carries the conditional o-{role} rule after the SKILL.md edit**
  Verification after editing p-cai-dept0-create-department SKILL.md found the semcomp companion file and fixtures still describe the conditional object slot.
- _(discovery | 2026-12-21)_ **Remaining o-{role} references in create-department skill still pending removal**
  After deleting the o-{role} template, grep shows the description, options table, file table, Step 5 validation, and step checklist still reference the conditional object-system slot.

<!-- delta merge @ 2026-12-22 22:02 UTC -->

- _(discovery | 2026-12-22)_ **p-cto-dev2-edit-and-pr execution spec documents bulk mode and rename operation**
  Skill execution doc describes BULK_MANIFEST batch processing, rename operation gates, and plugin-gate tiers for skill edits.
