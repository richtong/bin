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
  Stamp commit with TNE_CCO11_STAMP exemption failed due to existing index.lock file in submodule.
- _(discovery | 2026-04-18)_ **Git write-tree failure in pre-commit hooks blocks stamp commits**
  Pre-commit hook execution fails at write-tree stage causing repeated commit failures
- _(discovery | 2026-04-18)_ **Stamp commit failed despite "done" message due to pre-commit stash conflict**
  Pre-commit hook auto-fixes conflicted with stashed changes causing silent commit failure
- _(discovery | 2026-04-18)_ **Marketplace stamp script missing, fallback to manual git metadata extraction**
  Script scripts/cco21-stamp-marketplace.sh does not exist; extracted git metadata manually for marketplace stamping.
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
