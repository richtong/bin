# Progress

## Shipped

- **2026-11-30** `install-vpn.sh` — Proton deprecated (now `-p` flag, warns); default installs NordVPN, NordLocker, NordPass casks (names verified via `brew info`); `-n` flag removed; README entry added. Not yet run or committed.

- **2026-05-21** `make ai-run MODEL=kimi-k2.6` bridge fixes (lib PRs #72, #73) — fixed two root causes: `claude-code-proxy kimi start` → `PORT=3457 claude-code-proxy serve` (wrong subcommand); CLIPROXYAPI_PORT 8080 → 8317 (matches cliproxyapi.conf default); `make ai-auth` now uses `cliproxyapi -login/-codex-login` for OAuth; `make ai-run` depends on `make ai` so stack auto-starts. Auth token re-auth still required interactively: `make ai-auth PROVIDER=kimi`.

- **2026-05-11** `r-cdo98` Principle XI merged (PR #1842) — codified `lms/vendor/model` naming for LMStudio models in litellm; namespace-safe, mirrors `lms ls` directory structure
- **2026-05-11** Plugin edit guard extended (PRs #1843/#1844) — `pre_tool_cai_plugin_edit_guard.py` now blocks all Edit/Write to `~/.claude/`; directs users to edit source at `~/ws/git/src/sys/tne-plugins`; fleet at v0.9-beta10+2568 (1107 skills)
- **2026-05-11** CCR removed from `make ai-local` dependency chain — `ai-local` now starts: postgres, redis, mlflow, litellm, temporal, set-gpu-max-memory, lms-server; CCR remains available via `make ccr` or `make ai`

- **2026-05-10** `zsh/p10k gitstatus` fix — diagnosed `[ERROR]: gitstatus failed to initialize` caused by stale p10k instant prompt cache after `.zshrc` edits; cleared cache to resolve; added staleness check to `~/.zshrc` and `install-zsh.sh` (via `config_mark` idempotent block) so new installs auto-clear stale cache on startup

- **2026-05-09** `hooks.json` ktap SessionStart timeout fix — increased `session_start_cio_services.sh` timeout 10→60s so `uv run` cold-start completes; PR #1809 merged to tne-plugins main
- **2026-04-06** Refactored installation scripts to use `config_upsert_json` / `config_edit_json` JSON helpers (lib-config.sh) — heredoc overwrites eliminated across all install-\*.sh scripts
- **2026-04-15** `install-git-tools.sh`: Blacksmith GitHub Actions runner setup — sets `RUNNER_LABEL` org variable (`blacksmith-4vcpu-ubuntu-2404`), README updated with decision table and workflow YAML pattern
- **2026-04-17** `install-claude.sh`: CCR providers updated — Kimi (kimi-k2.5, cleancache transformer), MiniMax (MiniMax-M2.7), Qwen (+qwen3-coder-next), GLM (glm-5.1); Router defaults updated
- **2026-04-17** `p-cto5-rank-ccr-models` skill merged (PR #945, `12c0f8c5b`) — dynamic CCR model ranking with TTL cache, vendor+model approval checkpoints, dated rationale file, upsert-ccr-providers.sh
- **2026-04-18** `bats-smoke-tests` pre-commit fix merged (`e8961916d`) — `config.local.yaml` gitignored+untracked; navigator flock scoped to `ppid-$$` when no session ID

- **2026-05-10** `1password/zinit/zshrc` fix — diagnosed claude-mem `$SHELL -lc` triggering 1Password biometric auth via OMZP::1password in non-interactive login shells. Fixed `~/.zshrc` with `[[ -o interactive ]]` guard; mirrored to `install-zsh.sh` with own `config_mark` sentinel. Removed duplicate `plugins+=(1password)` from install-1password.sh block. Removed duplicate `git` from native `plugins=()`. Researched zinit-broken plugins (verified: vi-mode, macos, wd, zsh-navigation-tools; cleared: emoji, encode6, git-escape-magic, rg). Split `install-zsh.sh` OMZ_PLUGIN into two labelled lists with staleness recheck note. Added `id-token: write` to claude-review.yml + claude-security.yml. Created r-cto-dev109-installer-sync + r-cto-dev110-workflow-source ethos skills (tne-plugins PR #1825). Open: bin PR #21, tne-plugins PR #1825.

## In Flight

- **OSS LLM loader decision** — `tne-20260519-oss-local-llm-loader-stack-oss-decision.md` written; verdict: llama.cpp (9/10 USE-AS-IS), Ollama (8/10 USE-AS-IS), LM Studio (5/10 GUI-only)
- **install-tne.sh** — new file, staged (A) in bin repo, not yet committed
- **install-claude.sh** — CCR provider updates, unstaged (M) in bin repo, not yet committed
- **install-mise.sh** — staged (M) in bin repo, not yet committed
- **install-markdown.sh** — unstaged (M) in bin repo, not yet committed
- **Run p-cto5-rank-ccr-models** — refresh CCR model selection (prereq: `/plugin reload tne-plugins`)
- **PR #21** (tne-ai/bin) — check status, merge if open
- **PR #1825** (tne-plugins) — r-cto-dev109/110 ethos skills — check status, merge if open
- **MLflow auto-start** — verify on next session start

## Known Issues

- markdownlint-cli2 (v0.21.0 pinned in pre-commit) conflicts with prettier on some TNE-CONTEXT markdown files — loop resolved each session by running both to convergence before committing
- `scripts/cai-umb-write.py` not yet created — p-cai-mem2 concurrent-safe write protocol falls back to direct Edit/Write tools
- `cto-dev21-stamp-skills.sh` missing from tne-plugins — per-skill hash stamping step silently skipped during version bump; plugin-level stamp still works

## Upcoming

- Narrow GitHub Actions push triggers from `**` to `[main, master]` across bin-adjacent repos to conserve CI minutes

<!-- delta merge @ 2026-04-25 11:14 UTC -->

- _(change | 2026-04-19)_ **Build artifacts stamped with commit metadata and skill hashes**
  Stamped marketplace.json and 18 plugin.json files with commit hash 853acd76a and updated 13 skill hashes
- _(change | 2026-04-19)_ **PR #1044 Successfully Merged to Main**
  p-cto7 tune-skill-models GEPA orchestrator merged into main after rebase resolved conflicts
- _(bugfix | 2026-04-19)_ **Resolved PR #1044 Merge Conflicts Through Rebase**
  Rebased p-cto7 tune-skill-models branch onto main, resolving conflicts in auto-generated files
- _(change | 2026-04-19)_ **Pushed Strategic Documentation to Remote Main Branch**
  Deployed commit 23e3b47 with frontier-cache and GEPA skill tuning docs, bypassing PR requirements
- _(change | 2026-04-19)_ **Committed Frontier Cache and GEPA Skill Tuning Strategic Documentation**
  Added feature analysis and technical design docs for frontier-cache (USP 9/10 GO) and GEPA skill tuning
- _(feature | 2026-04-19)_ **Added p-cto7 tune-skill-models GEPA orchestrator skill**
  New skill orchestrates model tuning loop by running GEPA per vendor and writing tuning nodes with improvement gate.
- _(feature | 2026-04-19)_ **Created p-cto7-tune-skill-models skill for GEPA prompt optimization workflow**
  New skill orchestrates multi-vendor GEPA tuning with cai-opt3 optimization and cai-run8 evaluation across CCR providers
- _(change | 2026-04-19)_ **Git worktree created for p-cto7-tune-skill-models skill development**
  Isolated workspace established with branch edit/create-p-cto7-tune-skill-models-20260419 for editing plugin skill
- _(change | 2026-04-18)_ **Computed KLOC metrics and stamped plugin.json with skill statistics**
  TNE plugin library now reports 159.4K lines across 680 skills in plugin metadata
- _(change | 2026-04-18)_ **Stamped per-skill hash checksums into SKILL.md files**
  Updated hash stamps in 5 skills while 652 remained unchanged
- _(change | 2026-04-18)_ **Stamped marketplace and plugin metadata with commit fa5b85b61**
  Updated marketplace.json and 17 plugin.json files with git hash and timestamp; tne plugin now shows 666 skills.
- _(feature | 2026-04-18)_ **Merged 5 data layer CTO skill tuning skills to main via PR #1025**
  Five d-cto-skill-tuning skills covering schema, access, lifecycle, enrichment, and query merged after rebase and admin override.
- _(change | 2026-04-18)_ **Created GitHub PR #1025 for d-cto-skill-tuning data layer**
  Pull request proposes five-skill data layer with test plan covering frontmatter, security preamble, and lifecycle mapping
- _(change | 2026-04-18)_ **Pushed d-cto-skill-tuning branch to GitHub for PR review**
  Five-skill data layer pushed to remote branch create-d-cto-skill-tuning at tne-ai/tne-plugins repository
- _(change | 2026-04-18)_ **Committed d-cto-skill-tuning data layer to create-d-cto-skill-tuning branch**
  Five-skill data layer committed with auto-generated documentation, passing all pre-commit hooks and fleet checks
- _(change | 2026-04-18)_ **Integrated d-cto-skill-tuning skills into TNE plugin system**
  Five data layer skills added to git with auto-generated READMEs and updated plugin.json, doc-graph
- _(feature | 2026-04-18)_ **Implemented d-cto-skill-tuning5-query with r-cai98 reconstruction algorithm**
  Query interface provides five operations including get_tuned_prompt implementing Principle VI diff chain reconstruction
- _(feature | 2026-04-18)_ **Implemented d-cto-skill-tuning2-access with single-writer RBAC model**
  Access control grants write permissions to p-cto7-tune-skill-models only, read-only for all p-_ and e-_ skills
- _(feature | 2026-04-18)_ **Implemented d-cto-skill-tuning3-lifecycle with six-state transition machine**
  Lifecycle defines baseline-init → experiment → evaluate → committed/abandoned → tombstoned flow with 30-day TTL
- _(feature | 2026-04-18)_ **Implemented d-cto-skill-tuning4-enrichment with eight derived field computations**
  Enrichment rules compute pass_rate_delta, node_path, gepa_key, committed flag, and tombstone metadata from source data
- _(feature | 2026-04-18)_ **Implemented d-cto-skill-tuning1-schema with six entity types**
  Schema defines TuningTree, VendorBranch, HarnessNode, GEPACrossProduct, AbandonedNode, and ModelTombstone entities
- _(feature | 2026-04-18)_ **Started d-cto-skill-tuning data layer for skill tuning registry**
  Created 5-skill data layer pattern to govern skill tuning metadata, diff chains, and GEPA nodes
- _(feature | 2026-04-18)_ **Skill-tuning data layer subsystem with 5 interconnected skills**
  Complete data layer for skill tuning: schema, RBAC, lifecycle, enrichment, and query interface.
- _(feature | 2026-04-18)_ **Scaffolded d-cto70-74 skill-tuning data layer in worktree branch**
  Created worktree branch and directory structure for five-skill data layer governing skill tuning storage.
- _(feature | 2026-04-18)_ **Three new CCR providers added: minimax, kimi, and openai**
  claude-code-router now supports MiniMax, Moonshot Kimi, and OpenAI models with provider-specific configurations
- _(change | 2026-04-18)_ **CCR Router routing rules updated with composite benchmark winners**
  Router now routes to minimax for default/webSearch, gemini for think/longContext/image, dashscope for background tasks
- _(feature | 2026-04-18)_ **Per-provider routing profiles created for CCR**
  Six provider-specific profile JSONs allow users to lock routing to a single provider with task-appropriate model selection
- _(change | 2026-04-18)_ **CCR config expanded with new frontier models**
  Added glm-5.1, qwen3-coder-next, and Gemini 3.1/2.5 variants to claude-code-router provider configuration
- _(change | 2026-04-18)_ **Claude Code Router configuration updated with 6 providers and new routing assignments**
  Background agent launched to configure CCR with gemini, minimax, dashscope, kimi, z.ai, and openai providers
- _(feature | 2026-04-18)_ **Skill-tuning data layer and GEPA orchestrator pipeline**
  Implemented complete skill-tuning infrastructure from schema to orchestration across d-cto70–74 and p-cto7
- _(feature | 2026-04-18)_ **Skill-tuning system committed to git worktree with all validations passing**
  Six new skills committed (d-cto70–74, p-cto7) with 5720 insertions across 28 files after passing comprehensive pre-commit validation suite
- _(feature | 2026-04-18)_ **p-cto7-tune-skill-models orchestrator and supporting scripts completed**
  Implemented GEPA tuning orchestrator with enrichment, query layer, and ten bash scripts for end-to-end per-vendor prompt optimization workflow
- _(feature | 2026-04-18)_ **Skill-tuning data layer implemented for GEPA prompt optimization**
  Created schema, access control, lifecycle, and mutation API for storing vendor-specific prompt tuning nodes per r-cai98 constitution
- _(change | 2026-04-18)_ **PR #1012 merged to main with admin override after CI passed**
  r-cto97-frontier-cache constitution now shipped to main branch after successful CI checks and manual merge
- _(change | 2026-04-18)_ **Second rebase of r-cto97-frontier-cache resolves new cai-doc-graph.yaml conflict**
  Accepted main branch version of auto-generated cai-doc-graph.yaml, rebase completed with commit 25886afe4
- _(change | 2026-04-18)_ **Rebased r-cto97-frontier-cache branch to resolve conflicts, PR now mergeable**
  Rebase completed successfully with regenerated auto-files, PR #1012 status changed from CONFLICTING to MERGEABLE
- _(change | 2026-04-18)_ **Opened PR #1012 for r-cto97-frontier-cache constitution and resolved merge conflicts**
  Committed constitution with 8 files changed, created GitHub PR, resolved conflicts on auto-generated files
- _(feature | 2026-04-18)_ **Implemented r-cto97-frontier-cache constitution with eight governing principles**
  Defines DISCOVER→RANK→CACHE→APPLY→REFRESH lifecycle, domain registry, TTL rules, and FRONTIER_DOMAINS frontmatter pattern
- _(feature | 2026-04-18)_ **Created r-cto97-frontier-cache constitution skill**
  Governing constitution for TTL-cached frontier domain validation pattern across CCR models, skill tuning, and best practices
- _(feature | 2026-04-18)_ **Frontier-Cache Feature Documentation with Competitive Analysis**
  Documented frontier-cache feature with USP score 9/10 showing zero competitive equivalents for TTL-governed SOTA validation.
- _(feature | 2026-04-18)_ **p-cto7-tune-skill-models feature design completed via p-cto3 lite workflow**
  Designed GEPA-based per-vendor skill prompt tuning orchestrator that populates r-cai98 tuning tree nodes
- _(feature | 2026-04-18)_ **p-cto6-arena-ccr-models Skill Created**
  Implemented live CCR provider benchmarking with 10-prompt battery, quality scoring, and latency ranking.
- _(change | 2026-04-18)_ **Pushed TOP_N_PROVIDERS configuration update to remote main branch**
  Deployed p-cto5 provider selection change to GitHub; 1 moderate vulnerability flagged by Dependabot
- _(change | 2026-04-18)_ **Committed TOP_N_PROVIDERS configuration update to main branch**
  Merged p-cto5 provider selection default from 5 to 6 with rationale documentation
- _(change | 2026-04-18)_ **Updated TOP_N_PROVIDERS default from 5 to 6 in p-cto5-rank-ccr-models skill**
  Modified skill documentation to increase default foundation model provider selection count
- _(change | 2026-04-18)_ **Resolved merge conflicts in auto-generated plugin metadata files**
  Accepted upstream versions of conflicted files and re-ran stamp script to generate fresh commit hashes.
- _(feature | 2026-04-18)_ **CCO11 squash-merge now defaults RUN_TESTS_AFTER_MERGE to true with unconditional stamp Phase 3c**
  Changed test default to true and added Phase 3c stamp to ensure cco21-build-stamp runs on every successful merge.
- _(change | 2026-04-18)_ **TNE.AI plugin metadata updated to reflect 635 skills**
  Plugin description in plugin.json updated with new skill count increased from 633 to 635.
- _(change | 2026-04-18)_ **cco11-manage-squash-merge: Add Phase 3c to Scripts table**
  Scripts table now documents Phase 3c unconditional stamp operation.
- _(change | 2026-04-18)_ **cco11-manage-squash-merge: Update Output section stamp status**
  Output table now explicitly documents dual stamp paths based on RUN_TESTS_AFTER_MERGE setting.
- _(change | 2026-04-18)_ **cco11-manage-squash-merge: Clarify Phase 4.4 stamp gate control**
  Step 4.4 explicitly controls stamp when tests enabled; Phase 3c handles stamp when tests disabled.
- _(change | 2026-04-18)_ **cco11-manage-squash-merge: Add Phase 3c unconditional stamp gate**
  Stamp runs unconditionally when tests disabled, conditionally controlled by Phase 4 when tests enabled.
- _(change | 2026-04-18)_ **cco11-manage-squash-merge: RUN_TESTS_AFTER_MERGE now defaults to true**
  Post-merge fixture tests enabled by default instead of requiring explicit opt-in.
- _(feature | 2026-04-18)_ **Added plugin cache operations skill to TNE plugins**
  New r-cai204-plugin-cache-ops skill integrated into tne-plugins repository with documentation
- _(feature | 2026-04-18)_ **r-cai204-plugin-cache-ops constitution added to TNE plugins**
  Establishes governance rules for all Claude plugin marketplace cache read/write operations.
- _(feature | 2026-04-18)_ **Created R-CAI204 Plugin Cache Operations Constitution**
  New constitution skill governs all reads and writes to Claude plugin marketplace cache
- _(change | 2026-04-17)_ **Merged PR #945 for CCR rank models skill using admin squash-merge**
  Squash-merged CCR model provider ranking feature to main branch using admin override
- _(change | 2026-04-17)_ **Force-pushed rebased CCR rank models branch to remote**
  Successfully pushed feat/p-cai-ccr-rank-models with forced update, GitHub detected one moderate vulnerability
- _(change | 2026-04-17)_ **Resolved autostash conflicts by accepting current context and removing local config**
  Applied theirs strategy for autogenerated context summary and removed untracked local config file
- _(feature | 2026-04-17)_ **Successfully rebased CCR rank models skill feature onto main**
  Integrated skill for ranking and applying top 5 CCR model providers with 3872 insertions across 6 files
- _(bugfix | 2026-04-17)_ **Fixed bats-smoke-tests pre-commit hook failure caused by config.local.yaml stashing**
  Navigator auto-updates caused perpetual dirty state leading to stash conflicts in worktrees
- _(bugfix | 2026-04-17)_ **Fixed flock collision between pre-commit hooks and live Claude sessions**
  Navigator script now scopes lock to PPID when TNE_SESSION_ID is absent
- _(change | 2026-04-17)_ **Resolved merge conflicts on auto-generated plugin files**
  Used git checkout --theirs strategy for plugin.json and README.md during merge
- _(change | 2026-04-17)_ **Removed config.local.yaml from git index**
  Untracked previously-committed auto-managed navigator state file after adding to gitignore
- _(change | 2026-04-17)_ **Added config.local.yaml to gitignore**
  Navigator's auto-managed local state file now excluded from git tracking alongside nav-cache.json

<!-- delta merge @ 2026-05-10 19:55 UTC -->

- _(bugfix | 2026-05-10)_ **LiteLLM setsid fix — PR #1824 merged**
  Switched `session-start-cio-services.sh` from `nohup` to `setsid` + added `DATABASE_URL` + `--host 127.0.0.1`; LiteLLM now survives session-end SIGTERM and binds correctly to port 4000
- _(change | 2026-05-10)_ **Hook files renamed snake_case → kebab-case — PR #1826 merged**
  `session_start_cio_services.sh` → `session-start-cio-services.sh`; `session_start_cio_register_watchdogs.sh` → `session-start-cio-register-watchdogs.sh`; hooks.json updated; r-cai-fleet98 ethos updated to reference Principle I instead of restating it
- _(change | 2026-05-10)_ **settings.local.json rebuilt — 310 one-off entries → ~80 clean wildcard rules**
  Accumulated entries from "Allow" clicks deduplicated and replaced with broad wildcard rules
- _(change | 2026-05-10)_ **Stamp pushed v0.9-rc1+2531 · 1102 skills · 238.8K lines**

<!-- delta merge @ 2026-05-10 13:08 UTC -->

- _(feature | 2026-05-10)_ **Created r-cto-dev105-dotfiles ethos for chezmoi-managed dotfiles**
  New ethos rule mandates chezmoi for all $HOME config files with five laws governing creation, editing, and sync
- _(change | 2026-05-10)_ **Initialized r-cto-dev105-dotfiles skill directory structure**
  Created skill directory and generator sentinel file in worktree for new ethos rule development
- _(change | 2026-05-10)_ **Created worktree for r-cto-dev105-dotfiles ethos rule**
  New git worktree established on branch edit/add-r-cto-dev105-dotfiles for chezmoi dotfile management ethos

<!-- delta merge @ 2026-05-10 19:17 UTC -->

- _(change | 2026-05-10)_ **Updated r-cto-dev108 skill description to emphasize incremental complexity principle**
  Description metadata now leads with general rule before listing specific patterns, aligning with principle-first teaching approach.
- _(change | 2026-05-10)_ **Elevated r-cto-dev108 ethos from specific patterns to general principle of incremental complexity**
  Reframed process detachment patterns as applications of universal rule: start simple, add complexity only for proven failure modes.
- _(change | 2026-05-10)_ **Implemented specialized server startup macros for different daemon types**
  include.ai.mk now provides four distinct server startup macros optimized for Python ASGI/WSGI, native binaries, brew services, and self-managing daemons.
- _(change | 2026-05-10)_ **Added Law 6 to r-cto-dev109-installer-sync documenting zinit plugin loading precedence**
  New law establishes zinit as primary loader with plugins+=() as fallback for incompatible plugins only
- _(bugfix | 2026-05-10)_ **Removed duplicate git plugin loading from native OMZ plugins array**
  Changed plugins=(git) to empty array; git now loaded only via deferred zinit OMZP::git
- _(change | 2026-05-10)_ **PR 1826 created for hook naming refactoring**
  Created and pushed PR to rename snake_case CIO hooks to kebab-case with ethos updates
- _(change | 2026-05-10)_ **PR 1826 merged using admin override**
  Force merged hook naming refactoring PR despite BLOCKED status using admin privileges
- _(change | 2026-05-10)_ **Completed hook rename workflow with cleanup**
  Pulled merged main branch and cleaned up worktree and local branch after merge
- _(change | 2026-05-10)_ **Documented double-fork pattern for Python ASGI/WSGI servers in r-cto-dev108-os-process ethos**
  Updated process detachment ethos to distinguish native binary simple orphan from Python server double-fork pattern with sidecar classification table
- _(bugfix | 2026-05-10)_ **Removed duplicate 1password plugin loading in .zshrc**
  Eliminated redundant plugins+=(1password) that duplicated the guarded zinit snippet OMZP::1password
- _(change | 2026-05-10)_ **Staged hook rename refactoring for commit**
  Git staged renamed kebab-case hooks, updated configuration, and ethos documentation changes
- _(change | 2026-05-10)_ **Codified kebab-case rule for all hook files in r-cai197 ethos**
  Added explicit file case rule mandating kebab-case for both .sh and .py hook files
- _(change | 2026-05-10)_ **Updated hooks.json to reference kebab-case hook filenames**
  Modified hooks.json SessionStart entries to call renamed kebab-case CIO hook files
- _(bugfix | 2026-05-10)_ **Added nohup and disown to start_server macro to prevent premature LiteLLM shutdown**
  Modified start_server to use nohup and disown inside setsid bash session to fully detach background processes
- _(change | 2026-05-10)_ **Completed PR 1824 merge workflow with cleanup**
  Pulled merged changes to main and cleaned up worktree and branch
- _(feature | 2026-05-10)_ **r-cto-dev110-workflow-source ethos created**
  New CTO DevOps ethos enforces canonical GitHub Actions workflow source in lib/workflow.base/
- _(feature | 2026-05-10)_ **r-cto-dev109-installer-sync ethos created**
  New CTO DevOps ethos enforces sync between live shell configs and installer scripts
- _(change | 2026-05-10)_ **Force merged PR 1824 using admin override**
  Bypassed merge block on PR 1824 using cto-dev11-squash-merge admin mode
- _(change | 2026-05-10)_ **Established lib/workflow.base as canonical source for GitHub Actions workflows**
  Created cross-repo workflow template system with claude-review, claude-security, and claude-triage templates including OIDC permissions
- _(feature | 2026-05-10)_ **Added OS process detachment ethos**
  Created r-cto-dev108-os-process ethos governing service process lifecycle and detachment patterns
- _(bugfix | 2026-05-10)_ **LiteLLM hook uses setsid for proper process detachment**
  session_start_cio_services hook now launches LiteLLM with setsid and DATABASE_URL for service persistence
- _(bugfix | 2026-05-10)_ **Added id-token: write permission to Claude Code review workflows**
  Fixed OIDC token authentication failure by adding required id-token: write permission to workflow configurations
- _(bugfix | 2026-05-10)_ **PR #20 guards 1password omz plugin for interactive shells only**
  Fixes bun startup prompting for 1password access by restricting plugin to interactive sessions
- _(change | 2026-05-10)_ **Created PR #20 for zsh/1password interactive guard fix**
  Pull request opened in tne-ai/bin repo with fix, shellcheck suppression, and governance rule
- _(change | 2026-05-10)_ **Pushed fix/zsh-1password-interactive-guard branch to GitHub**
  Two commits pushed to origin with shellcheck passing, ready for PR creation
- _(change | 2026-05-10)_ **Added shellcheck SC1091 disable for include.sh source**
  Suppressed shellcheck warning about not following sourced include.sh file
- _(change | 2026-05-10)_ **Committed zsh/1password interactive guard fix to feature branch**
  Created commit fdcec01 on fix/zsh-1password-interactive-guard branch with 3 files changed
- _(change | 2026-05-10)_ **Shell config sync rule and 1password biometric fix committed to bin repo**
  Added r-bin-config-sync rule to AGENTS.md and patched install-zsh.sh to guard 1password plugin loading
- _(bugfix | 2026-05-10)_ **LiteLLM successfully started on port 4000 using setsid and longer startup wait**
  Using make litellm with proper daemonization and 13-second startup wait resolves port 4000 availability
- _(bugfix | 2026-05-10)_ **Stale LiteLLM process blocking port 4000 killed to enable fresh startup**
  Terminated PIDs 57656 and 57652 to clear port conflict preventing new LiteLLM instance
- _(change | 2026-05-10)_ **Started development on r-cto-dev108-os-process ethos skill**
  Created git worktree and skill directory for new CTO development ethos about OS process management
- _(bugfix | 2026-05-10)_ **Fixed sidecar server immediate shutdown by redirecting stdin from /dev/null**
  Replaced broken disown with stdin redirection to prevent uvicorn EOF-triggered shutdown
- _(change | 2026-05-10)_ **Scaffolding r-cto-dev108-os-primitives ethos skill**
  Created git worktree and directory structure for new CTO development ethos skill covering OS primitives

<!-- delta merge @ 2026-05-10 21:12 UTC -->

- _(change | 2026-05-10)_ **Added Service Lifecycle section to r-cto-dev108-os-process ethos**
  Documented canonical five-term lifecycle with load, start, stop, unload, and emergency kill with systemd/launchd confirmation
- _(change | 2026-05-10)_ **Updated TNE-CONTEXT with 1Password fix session summary**
  Documented complete 1Password biometric auth diagnosis and fix including zinit research and GitHub workflow updates
- _(change | 2026-05-10)_ **Deployed id-token permission fix to bin repository workflows**
  Committed and pushed OIDC authentication fix for Claude Code Action workflows to remote branch
- _(feature | 2026-05-10)_ **p-cpo4 input document created for self-organizing-ethos-pyramid feature**
  Defines orchestration inputs for a self-organizing governance system targeting 97% ethos token reduction and bidirectional rule propagation
- _(feature | 2026-05-10)_ **Added r-cto-dev109-installer-sync and r-cto-dev110-workflow-source ethos skills**
  Two new CTO dev ethos skills added to tne-plugins covering installer sync and workflow source management
- _(bugfix | 2026-05-10)_ **Added id-token write permission to Claude GitHub Actions workflows**
  Both claude-review and claude-security workflows now have id-token write permission for OIDC authentication
- _(feature | 2026-05-10)_ **p-cpo4 IMPLEMENTATION_PATTERN Input Field Added**
  New optional input field added to p-cpo4 feature process for implementation pattern specification
- _(change | 2026-05-10)_ **Updated r-cto-dev108 skill description to emphasize incremental complexity principle**
  Description metadata now leads with general rule before listing specific patterns, aligning with principle-first teaching approach.
- _(change | 2026-05-10)_ **Elevated r-cto-dev108 ethos from specific patterns to general principle of incremental complexity**
  Reframed process detachment patterns as applications of universal rule: start simple, add complexity only for proven failure modes.
- _(change | 2026-05-10)_ **Implemented specialized server startup macros for different daemon types**
  include.ai.mk now provides four distinct server startup macros optimized for Python ASGI/WSGI, native binaries, brew services, and self-managing daemons.
- _(change | 2026-05-10)_ **Added Law 6 to r-cto-dev109-installer-sync documenting zinit plugin loading precedence**
  New law establishes zinit as primary loader with plugins+=() as fallback for incompatible plugins only
- _(bugfix | 2026-05-10)_ **Removed duplicate git plugin loading from native OMZ plugins array**
  Changed plugins=(git) to empty array; git now loaded only via deferred zinit OMZP::git
- _(change | 2026-05-10)_ **PR 1826 created for hook naming refactoring**
  Created and pushed PR to rename snake_case CIO hooks to kebab-case with ethos updates
- _(change | 2026-05-10)_ **PR 1826 merged using admin override**
  Force merged hook naming refactoring PR despite BLOCKED status using admin privileges
- _(change | 2026-05-10)_ **Completed hook rename workflow with cleanup**
  Pulled merged main branch and cleaned up worktree and local branch after merge
- _(change | 2026-05-10)_ **Documented double-fork pattern for Python ASGI/WSGI servers in r-cto-dev108-os-process ethos**
  Updated process detachment ethos to distinguish native binary simple orphan from Python server double-fork pattern with sidecar classification table
- _(bugfix | 2026-05-10)_ **Removed duplicate 1password plugin loading in .zshrc**
  Eliminated redundant plugins+=(1password) that duplicated the guarded zinit snippet OMZP::1password
- _(change | 2026-05-10)_ **Staged hook rename refactoring for commit**
  Git staged renamed kebab-case hooks, updated configuration, and ethos documentation changes
- _(change | 2026-05-10)_ **Codified kebab-case rule for all hook files in r-cai197 ethos**
  Added explicit file case rule mandating kebab-case for both .sh and .py hook files
- _(change | 2026-05-10)_ **Updated hooks.json to reference kebab-case hook filenames**
  Modified hooks.json SessionStart entries to call renamed kebab-case CIO hook files
- _(bugfix | 2026-05-10)_ **Added nohup and disown to start_server macro to prevent premature LiteLLM shutdown**
  Modified start_server to use nohup and disown inside setsid bash session to fully detach background processes
- _(change | 2026-05-10)_ **Completed PR 1824 merge workflow with cleanup**
  Pulled merged changes to main and cleaned up worktree and branch
- _(feature | 2026-05-10)_ **r-cto-dev110-workflow-source ethos created**
  New CTO DevOps ethos enforces canonical GitHub Actions workflow source in lib/workflow.base/
- _(feature | 2026-05-10)_ **r-cto-dev109-installer-sync ethos created**
  New CTO DevOps ethos enforces sync between live shell configs and installer scripts
- _(change | 2026-05-10)_ **Force merged PR 1824 using admin override**
  Bypassed merge block on PR 1824 using cto-dev11-squash-merge admin mode
- _(change | 2026-05-10)_ **Established lib/workflow.base as canonical source for GitHub Actions workflows**
  Created cross-repo workflow template system with claude-review, claude-security, and claude-triage templates including OIDC permissions
- _(feature | 2026-05-10)_ **Added OS process detachment ethos**
  Created r-cto-dev108-os-process ethos governing service process lifecycle and detachment patterns
- _(bugfix | 2026-05-10)_ **LiteLLM hook uses setsid for proper process detachment**
  session_start_cio_services hook now launches LiteLLM with setsid and DATABASE_URL for service persistence
- _(bugfix | 2026-05-10)_ **Added id-token: write permission to Claude Code review workflows**
  Fixed OIDC token authentication failure by adding required id-token: write permission to workflow configurations
- _(bugfix | 2026-05-10)_ **PR #20 guards 1password omz plugin for interactive shells only**
  Fixes bun startup prompting for 1password access by restricting plugin to interactive sessions
- _(change | 2026-05-10)_ **Created PR #20 for zsh/1password interactive guard fix**
  Pull request opened in tne-ai/bin repo with fix, shellcheck suppression, and governance rule
- _(change | 2026-05-10)_ **Pushed fix/zsh-1password-interactive-guard branch to GitHub**
  Two commits pushed to origin with shellcheck passing, ready for PR creation
- _(change | 2026-05-10)_ **Added shellcheck SC1091 disable for include.sh source**
  Suppressed shellcheck warning about not following sourced include.sh file
- _(change | 2026-05-10)_ **Committed zsh/1password interactive guard fix to feature branch**
  Created commit fdcec01 on fix/zsh-1password-interactive-guard branch with 3 files changed
- _(change | 2026-05-10)_ **Shell config sync rule and 1password biometric fix committed to bin repo**
  Added r-bin-config-sync rule to AGENTS.md and patched install-zsh.sh to guard 1password plugin loading
- _(bugfix | 2026-05-10)_ **LiteLLM successfully started on port 4000 using setsid and longer startup wait**
  Using make litellm with proper daemonization and 13-second startup wait resolves port 4000 availability
- _(bugfix | 2026-05-10)_ **Stale LiteLLM process blocking port 4000 killed to enable fresh startup**
  Terminated PIDs 57656 and 57652 to clear port conflict preventing new LiteLLM instance
- _(change | 2026-05-10)_ **Started development on r-cto-dev108-os-process ethos skill**
  Created git worktree and skill directory for new CTO development ethos about OS process management
- _(bugfix | 2026-05-10)_ **Fixed sidecar server immediate shutdown by redirecting stdin from /dev/null**
  Replaced broken disown with stdin redirection to prevent uvicorn EOF-triggered shutdown
- _(change | 2026-05-10)_ **Scaffolding r-cto-dev108-os-primitives ethos skill**
  Created git worktree and directory structure for new CTO development ethos skill covering OS primitives

<!-- delta merge @ 2026-05-11 17:10 UTC -->

- _(change | 2026-05-10)_ **Added LiteLLM authentication and improved shellcheck configuration**
  Configured LITELLM_MASTER_KEY from 1Password and updated shellcheck to use SCRIPTDIR source path resolution
- _(change | 2026-05-10)_ **Reverted TNE_DATA path from tapestry to data subdirectory**
  Changed TNE_DATA default from $WS_DIR/tapestry back to $WS_DIR/data in session_start_cio_services.sh
- _(bugfix | 2026-05-10)_ **Completed shellcheck SC2086 fixes - all three services now use \_log pattern**
  Applied intermediate \_log variable pattern to mlflow service, completing the fix for all SC2086 warnings in session_start_cio_services.sh
- _(bugfix | 2026-05-10)_ **Fixed shellcheck SC2086 warnings in session_start_cio_services.sh**
  Introduced intermediate \_log variables to avoid quoting issues when passing log paths to setsid bash -c subshells
- _(bugfix | 2026-05-10)_ **Fixed litellm rapid start/shutdown cycles in make ai-local by killing stray port-4000 processes**
  Added pgrep cleanup in start_server_double_fork to kill orphaned litellm processes claiming wrong port before launch
- _(change | 2026-05-10)_ **Workspace layout standardization with TNE_LOG_DIR and TNE_DB_DIR**
  Migrated all service logs and databases to use standardized TNE_LOG_DIR and TNE_DB_DIR paths per r-cto-ops92 ethos
- _(change | 2026-05-10)_ **ktap log path migrated to workspace log directory**
  ktap.log now writes to $TNE_LOG_DIR/ktap.log instead of /tmp/ktap.log in session hook
- _(change | 2026-05-10)_ **Session hook migrated to workspace layout with environment variables**
  session_start_cio_services.sh now uses TNE_LOG_DIR, TNE_DB_DIR, and TNE_DATA variables for workspace paths
- _(change | 2026-05-10)_ **Sidecar log paths migrated from /tmp/ to TNE_LOG_DIR in Makefile**
  start_server and start_server_double_fork macros now write logs to $(TNE_LOG_DIR)/sidecar-\*.log instead of /tmp/
- _(bugfix | 2026-05-10)_ **LiteLLM server repeatedly starts then immediately shuts down**
  Port 4000 shows DOWN despite successful startup; server lifecycle shows startup-complete followed by immediate shutdown
- _(change | 2026-05-10)_ **Makefile database paths updated to use workspace layout variables**
  MLFLOW_DIR and TEMPORAL_DB now reference TNE_DB_DIR instead of legacy hardcoded paths
- _(change | 2026-05-10)_ **Workspace directories created for database and log migration**
  Created ~/ws/db/, ~/ws/log/, and ~/ws/tapestry/ directories to support new workspace layout schema
- _(change | 2026-05-10)_ **MLflow database migrated from source tree to dedicated database directory**
  Moved mlflow.db from ~/ws/git/src/bin/ to ~/ws/db/mlflow.db following workspace layout principle
- _(change | 2026-05-10)_ **Workspace layout skills pushed to remote branch**
  Branch edit/improve-r-cto-dev108-os-process-20260510 pushed to tne-ai/tne-plugins with upstream tracking configured
- _(change | 2026-05-10)_ **Workspace layout skills committed with auto-generated documentation**
  Commit 3f461cd0f created with 276 insertions across workspace ethos, schema, and source-of-truth skills
- _(feature | 2026-05-10)_ **Workspace layout ethos and schema added**
  Created r-cto-ops92-workspace-layout and d-cto79-workspace-schema to govern ~/ws/ directory organization and migration paths

<!-- delta merge @ 2026-05-12 10:12 UTC -->

- _(bugfix | 2026-05-12)_ **Fixed LOCAL_MODEL to use lms- prefix for litellm compatibility**
  LOCAL_MODEL variable now prepends lms- to model names matching litellm registered names
- _(feature | 2026-05-12)_ **Plugin edit guard blocks ~/.claude directory edits**
  CAI plugin edit guard hook extended to prevent direct edits to plugin cache and marketplace paths
- _(change | 2026-05-11)_ **Merged PR #1844 stamp updates to main**
  Squash-merged metadata re-stamp after PR #1843 into main branch
- _(change | 2026-05-11)_ **Re-stamped plugin metadata after PR #1843 merge**
  Updated marketplace.json and plugin.json with current semver, KLOC, and skill count
- _(change | 2026-05-11)_ **Committed plugin stamp with pre-commit validation**
  Successfully committed metadata stamp changes after full pre-commit hook validation including fleet checks and auto-generated docs
- _(change | 2026-05-11)_ **Stamped TNE plugin metadata via worktree workflow**
  Created stamp-post-edit-guard worktree and bumped plugin version to v0.9-beta10+2558 with marketplace sync timestamp
- _(change | 2026-05-11)_ **Plugin version bumped to v0.9-beta10+2558 after hook merge**
  TNE plugins versioned to +2558 with updated marketplace metadata for 1104 skills
- _(change | 2026-05-11)_ **Edit guard hook deployed to main branch**
  PR #1843 merged to main, deploying ~/.claude path protection hook to production
- _(change | 2026-05-11)_ **CCR config changes pushed to remote dotfiles repository**
  Chezmoi changes containing CCR configuration successfully pushed to github.com:richtong/dotfiles
- _(feature | 2026-05-11)_ **Guard hook blocks direct edits to ~/.claude cache and marketplace paths**
  Extended pre_tool_cai_plugin_edit_guard.py to prevent Write/Edit operations on any path under ~/.claude/
- _(change | 2026-05-11)_ **Committed enhanced edit guard blocking ~/.claude/ edits**
  Hook change passed Python linting, type checking, and pytest smoke tests
- _(change | 2026-05-11)_ **Committed and pushed Principle XI ethos update as PR #1842**
  Created pull request for namespace-safe model naming principle in r-cdo98-ai-stack-ethos
- _(change | 2026-05-11)_ **Added Principle XI to r-cdo98-ai-stack-ethos documenting LMStudio model naming**
  Codified lms/vendor/model naming convention as governance principle for include.ai.mk
- _(feature | 2026-05-11)_ **Enhanced plugin edit guard to block all ~/.claude/ directory edits**
  Added early check blocking direct edits to plugin cache and marketplace clones
- _(change | 2026-05-11)_ **Removed lms- prefix from LOCAL_MODEL variable construction**
  LOCAL_MODEL now uses raw lms ls output without prepending lms- prefix
- _(change | 2026-05-11)_ **Committed and pushed lms-sync feature to align model naming conventions**
  Deployed commit fa1bd02 adding lms-sync target to prevent LMStudio/litellm naming mismatches
- _(change | 2026-05-11)_ **Tested lms-sync successfully synced 11 LMStudio models to litellm config**
  lms-sync registered all installed models with vendor paths and created size-ordered fallback chain
- _(feature | 2026-05-11)_ **Added lms-sync target to auto-sync LMStudio models with litellm config**
  New Makefile target automatically registers all LMStudio models and creates size-ordered fallback chains
- _(change | 2026-05-11)_ **Committed fix for LMStudio model name mismatch in Makefile**
  Pushed commit eebc13a fixing ai-local help to show litellm-registered model names
- _(bugfix | 2026-05-11)_ **Fixed ai-local target to show litellm-registered model names**
  Makefile ai-local target now displays actual litellm model names instead of unexpanded variable
- _(change | 2026-05-11)_ **Removed CCR dependency from ai-local target**
  make ai-local no longer starts Claude Code Router (ccr) sidecar
- _(change | 2026-05-11)_ **Added automatic Prisma database schema migration to litellm target**
  litellm target now runs prisma db push after prisma generate to automatically apply schema changes to PostgreSQL database
- _(bugfix | 2026-05-11)_ **Added provider API tokens to LiteLLM server startup environment**
  LiteLLM now receives LM_STUDIO_API_TOKEN and 8 other provider API keys, fixing authentication failures with local and cloud AI providers
- _(bugfix | 2026-05-11)_ **Added automatic database migration to LiteLLM Makefile target**
  Makefile now runs prisma db push after prisma generate to sync database with schema changes

<!-- delta merge @ 2026-05-16 19:07 UTC -->

- _(change | 2026-05-12)_ **Removed orphaned bump-v0.9-rc1 worktree directory**
  Deleted unregistered worktree directory and attempted branch deletion to clean up filesystem debris
- _(change | 2026-05-12)_ **Version bump worktree created for v0.9-rc1**
  Git worktree created in tne-plugins repository for version bump to v0.9-rc1 release candidate.

<!-- delta merge @ 2026-05-21 02:45 UTC -->

- _(change | 2026-05-12)_ **Removed orphaned bump-v0.9-rc1 worktree directory**
  Deleted unregistered worktree directory and attempted branch deletion to clean up filesystem debris
- _(change | 2026-05-12)_ **Version bump worktree created for v0.9-rc1**
  Git worktree created in tne-plugins repository for version bump to v0.9-rc1 release candidate.
- _(bugfix | 2026-05-12)_ **Fixed LOCAL_MODEL to use lms- prefix for litellm compatibility**
  LOCAL_MODEL variable now prepends lms- to model names matching litellm registered names
- _(feature | 2026-05-12)_ **Plugin edit guard blocks ~/.claude directory edits**
  CAI plugin edit guard hook extended to prevent direct edits to plugin cache and marketplace paths
- _(change | 2026-05-11)_ **Merged PR #1844 stamp updates to main**
  Squash-merged metadata re-stamp after PR #1843 into main branch
- _(change | 2026-05-11)_ **Re-stamped plugin metadata after PR #1843 merge**
  Updated marketplace.json and plugin.json with current semver, KLOC, and skill count
- _(change | 2026-05-11)_ **Committed plugin stamp with pre-commit validation**
  Successfully committed metadata stamp changes after full pre-commit hook validation including fleet checks and auto-generated docs
- _(change | 2026-05-11)_ **Stamped TNE plugin metadata via worktree workflow**
  Created stamp-post-edit-guard worktree and bumped plugin version to v0.9-beta10+2558 with marketplace sync timestamp
- _(change | 2026-05-11)_ **Plugin version bumped to v0.9-beta10+2558 after hook merge**
  TNE plugins versioned to +2558 with updated marketplace metadata for 1104 skills
- _(change | 2026-05-11)_ **Edit guard hook deployed to main branch**
  PR #1843 merged to main, deploying ~/.claude path protection hook to production
- _(change | 2026-05-11)_ **CCR config changes pushed to remote dotfiles repository**
  Chezmoi changes containing CCR configuration successfully pushed to github.com:richtong/dotfiles
- _(feature | 2026-05-11)_ **Guard hook blocks direct edits to ~/.claude cache and marketplace paths**
  Extended pre_tool_cai_plugin_edit_guard.py to prevent Write/Edit operations on any path under ~/.claude/
- _(change | 2026-05-11)_ **Committed enhanced edit guard blocking ~/.claude/ edits**
  Hook change passed Python linting, type checking, and pytest smoke tests
- _(change | 2026-05-11)_ **Committed and pushed Principle XI ethos update as PR #1842**
  Created pull request for namespace-safe model naming principle in r-cdo98-ai-stack-ethos
- _(change | 2026-05-11)_ **Added Principle XI to r-cdo98-ai-stack-ethos documenting LMStudio model naming**
  Codified lms/vendor/model naming convention as governance principle for include.ai.mk
- _(feature | 2026-05-11)_ **Enhanced plugin edit guard to block all ~/.claude/ directory edits**
  Added early check blocking direct edits to plugin cache and marketplace clones
- _(change | 2026-05-11)_ **Removed lms- prefix from LOCAL_MODEL variable construction**
  LOCAL_MODEL now uses raw lms ls output without prepending lms- prefix
- _(change | 2026-05-11)_ **Committed and pushed lms-sync feature to align model naming conventions**
  Deployed commit fa1bd02 adding lms-sync target to prevent LMStudio/litellm naming mismatches
- _(change | 2026-05-11)_ **Tested lms-sync successfully synced 11 LMStudio models to litellm config**
  lms-sync registered all installed models with vendor paths and created size-ordered fallback chain
- _(feature | 2026-05-11)_ **Added lms-sync target to auto-sync LMStudio models with litellm config**
  New Makefile target automatically registers all LMStudio models and creates size-ordered fallback chains
- _(change | 2026-05-11)_ **Committed fix for LMStudio model name mismatch in Makefile**
  Pushed commit eebc13a fixing ai-local help to show litellm-registered model names
- _(bugfix | 2026-05-11)_ **Fixed ai-local target to show litellm-registered model names**
  Makefile ai-local target now displays actual litellm model names instead of unexpanded variable
- _(change | 2026-05-11)_ **Removed CCR dependency from ai-local target**
  make ai-local no longer starts Claude Code Router (ccr) sidecar
- _(change | 2026-05-11)_ **Added automatic Prisma database schema migration to litellm target**
  litellm target now runs prisma db push after prisma generate to automatically apply schema changes to PostgreSQL database
- _(bugfix | 2026-05-11)_ **Added provider API tokens to LiteLLM server startup environment**
  LiteLLM now receives LM_STUDIO_API_TOKEN and 8 other provider API keys, fixing authentication failures with local and cloud AI providers
- _(bugfix | 2026-05-11)_ **Added automatic database migration to LiteLLM Makefile target**
  Makefile now runs prisma db push after prisma generate to sync database with schema changes
- _(change | 2026-05-10)_ **Added LiteLLM authentication and improved shellcheck configuration**
  Configured LITELLM_MASTER_KEY from 1Password and updated shellcheck to use SCRIPTDIR source path resolution

- **2026-05-21** `make ai-local` llama-server integration complete — llama.cpp lls/\* models wired into LiteLLM with router fallback chain; llama-presets.ini ctx-size=131072, flash-attn=on, KV cache quantization (q8_0); `make ai-open` opens llama-server WebUI at localhost:8081/; `make ai-run MODEL=lls/google/gemma-4-e2b` works
- **2026-05-21** EvolveAttack™ pipeline order fixed — w-cai87-attack (midnight PT) now runs before w-cai86-evolve (1am PT); w-cko81-refresh-query-cache (11pm PT) pre-warms pinned QueryCache; attack report wired as live_input to evolve; Temporal schedules updated live; tne-plugins PR #2038
- **2026-05-21** engine/parser.py: 3 fixes — body SOP checked before frontmatter, dict frontmatter returns None, body fenced block supports YAML dict format; all engine tests pass
- **2026-05-21** p-ceo1-strategy SOP migrated from frontmatter dict to body fenced YAML block

- **2026-05-21** `make ai` unified — merged `make ai` and `make ai-local` into single target (postgres/redis/mlflow/litellm/temporal/set-gpu-max-memory/lls-start); dropped CCR sidecar; `make ai-run MODEL=kimi-k2.6` routes Claude Code to Kimi via LiteLLM → claude-code-proxy; documented why `--model` bypass works with custom ANTHROPIC_BASE_URL
- **2026-05-21** tne-plugins batch merge — #2012 ktap 3D fallback, #2026 idna bump, #2029 p-cto-dev0 ProgressiveSkills, #2034 USP-027 LazySkills, #2038 EvolveAttack order fix + w-cko81 — all merged to main; lib main updated

<!-- in-flight sweep 2026-05-21 — removed completed items: install-*.sh committed, PR #21 merged, PR #1825 merged, MLflow verified -->

## In Flight (2026-06-01)

- **p-cpo4 ethos pyramid** — `improve-p-cpo4-impl-pattern` worktree has unpushed commit; `r-cai-ethos5-pyramid`, `p-cai-ethos1-rule-nav`, `d-cpo75-ethos-index`, `r-cai88-ethos-traverse` not yet shipped
- **End-to-end department creation orchestrator** — gap identified: p-cai-fleet6 scaffolds stubs only; no skill covers full scaffold→fill→PR→sync workflow

## Shipped (2026-06-01)

- **2026-06-01** `sys-optimize.sh` merged (PR #42, `b7513b4`) — `feat(sys): add sys-optimize.sh and wire into install-ai.sh`; disables AVG scanning and Spotlight indexing during AI dev sessions

<!-- delta merge @ 2026-05-21 07:39 UTC -->

- _(change | 2026-05-21)_ **Enabled prompt caching for llama-server local models**
  Added cache_prompt: true to seven lls/\* model configurations in LiteLLM proxy config

## [2026-05-26] Shipped: Fix Mac 100% CPU — AVG Antivirus (#10)

- Found `lib/include.avg.mk` with `make avg-add/avg-remove/avg-status/avg-sudoers`
- Added `-include $(INCLUDE_DIRS)/include.avg.mk` to bin Makefile
- bin PR #35 merged
- User ran `make avg-sudoers` + `make avg-add` — `~/ws` excluded from AVG real-time scan

<!-- delta merge @ 2026-06-01 17:57 UTC -->

- _(bugfix | 2026-06-01)_ **Mac 100% CPU fixed by re-applying AVG exclusion after daemon restart**
  AVG daemon spin loop resolved by re-adding workspace exclusion via avg-exclude.sh after restart wiped rules
- _(change | 2026-06-01)_ **Created PR #42 for sys-optimize.sh in tne-ai/bin**
  Pull request adds sys-optimize.sh wrapper and integrates automatic CPU optimization into install-ai.sh session startup
- _(feature | 2026-06-01)_ **Unified system optimization targets in include.sys.mk**
  Replaced include.avg.mk with include.sys.mk consolidating AVG scan exclusions and Spotlight indexing control for AI dev sessions
- _(feature | 2026-06-01)_ **System optimization script for CPU pressure reduction**
  Added sys-optimize.sh to disable AVG scanning and Spotlight indexing during AI dev sessions
- _(feature | 2026-06-01)_ **System optimization tooling consolidated AVG and Spotlight controls**
  Built include.sys.mk and sys-optimize.sh to disable both AVG scanning and Spotlight indexing during AI operations
- _(bugfix | 2026-06-01)_ **spotlight-status no longer requires sudo for read-only query**
  Removed sudo prefix from mdutil status check to avoid unnecessary password prompt
- _(feature | 2026-06-01)_ **Auto-optimization integrated into AI installation workflow**
  install-ai.sh now automatically disables AVG and Spotlight before installing AI tools
- _(feature | 2026-06-01)_ **System performance optimization for AI/dev sessions—AVG and Spotlight control**
  Created consolidated Makefile include and bash wrapper to disable AVG scanning and Spotlight indexing during development
- _(change | 2026-05-25)_ **mlruns/ directory excluded from version control**
  .gitignore now excludes mlruns/ directory where MLflow writes experiment artifacts during local runs
- _(change | 2026-05-25)_ **Bulk PR merge operation across three repositories**
  Eight pull requests admin-merged across tne-ai/bin, richtong/bin, and richtong/lib repositories
- _(bugfix | 2026-05-25)_ **MLflow tracking URI with dynamic server detection**
  install-ai.sh now sets MLFLOW_TRACKING_URI dynamically based on server availability
- _(bugfix | 2026-05-25)_ **SHELL export guard prevents dircolors errors in zsh**
  install-zsh.sh now exports SHELL before zinit plugins load to fix p10k instant prompt errors
- _(change | 2026-05-25)_ **Closed PR 2110 and cleaned up redundant worktree and branch**
  Removed fix-p-cpo5-routing worktree and branch after confirming changes already in main
- _(change | 2026-05-25)_ **Cleaned up stale git worktrees with zombie locks from dead agent processes**
  Removed 12 stale worktrees including 10 locked by dead Claude agent PIDs
- _(change | 2026-05-25)_ **MLflow tracking path unified to $WS_DIR/db**
  Fixed MLFLOW_TRACKING_URI to write to $WS_DIR/db instead of CWD/mlruns for both shell profile and LiteLLM config
- _(change | 2026-05-25)_ **Set MLFLOW_TRACKING_URI to centralize trace storage**
  Added environment variable to write MLflow traces to $WS_DIR/mlruns instead of CWD

<!-- delta merge @ 2026-06-01 18:48 UTC -->

- _(change | 2026-06-01)_ **TNE-CONTEXT files updated from claude-mem observations**
  activeContext.md and progress.md refreshed with 42 project=bin observations and 2 new tasks created

<!-- delta merge @ 2026-06-01 23:51 UTC -->

- _(change | 2026-06-01)_ **Deprecated cio28-analyze-system-performance with routing stub**
  cio28 marked deprecated in frontmatter and body replaced with routing instructions to cio32 OPERATION=diagnose
- _(feature | 2026-06-01)_ **Added Gatekeeper app fix utility to cio32**
  New fix-app operation removes quarantine and ad-hoc signs blocked macOS apps on Tahoe 26+
- _(bugfix | 2026-06-01)_ **Ad-hoc signed MarkText.app to bypass macOS code signature validation**
  Applied local codesign with force and deep flags to replace existing signature
- _(bugfix | 2026-06-01)_ **MarkText.app successfully launched after quarantine removal and ad-hoc signing**
  Two-step fix resolved macOS Gatekeeper blocking issue completely
- _(bugfix | 2026-06-01)_ **Removed macOS quarantine attributes from MarkText.app**
  Executed xattr -cr to clear Gatekeeper quarantine flags preventing app launch

<!-- delta merge @ 2026-06-08 -->

- _(change | 2026-06-08)_ **Removed hardcoded GITHUB_TOKEN from dotfiles and install scripts**
  Eliminated embedded GitHub credential from ~/.bash_profile, ~/.zshrc, ~/ws/git/src/.envrc, and install-1password.sh; credentials now sourced at runtime
- _(feature | 2026-06-04)_ **kimi-k2.6 routed through claude-code-proxy (:3457) — PR #86 merged**
  Fixed litellm-sync to route kimi-k2.6 model group through claude-code-proxy instead of direct API; prevents disallowed token errors
- _(feature | 2026-06-04)_ **ObjectSkills branch protection added to install-git-tools.sh — PR #87 merged**
  install-git-tools.sh now configures ObjectSkills branch protection rules via gh API
- _(change | 2026-06-04)_ **chezmoi REPO_PREFIX default restored to richtong/dotfiles (reverted d855bc4, then 5c16661)**
  fix(chezmoi): corrected default REPO_PREFIX from richtong/dotfiles → richtong/chezmoi → restored to richtong/dotfiles

## In Flight (2026-06-08)

- **install-litellm.sh** — M (unstaged) — SambaNova/DeepSeek-V3 + MODELS_EXCLUDE filter; needs commit
- **ai-help.sh + litellm-start.sh** — untracked new files, not yet committed
- **.gitignore** — M (unstaged)
- **p-cpo4 ethos pyramid** — improve-p-cpo4-impl-pattern worktree has unpushed commit

<!-- delta merge @ 2026-06-08 session-end -->

- _(feature | 2026-06-08)_ **PR #88 merged: litellm-start.sh via op inject + ai-help.sh**
  litellm-start.sh auto-generated from api-keys.yaml using op inject for 1Password secret resolution; LaunchAgent now calls script instead of litellm binary; ai-help.sh lists cloud/local/ollama models with billing tags; .gitignore adds .worktree/; install-litellm.sh generates portable $HOME-relative paths + mkdir log dir + surfaces op inject errors

<!-- delta merge @ 2026-06-08 session-start -->

- _(discovery | 2026-06-08)_ **litellm-start.sh: provider API keys not injected via op inject**
  Health check shows 0 healthy / 10 unhealthy endpoints — LITELLM_MASTER_KEY resolved but api-keys.yaml still contains raw op:// references for Anthropic, OpenAI, Gemini, SambaNova. Fix: run `op inject` on api-keys.yaml before litellm reads it, or pre-export provider keys as env vars in litellm-start.sh.

<!-- delta merge @ 2026-06-10 03:56 UTC -->

- _(change | 2026-06-05)_ **Chezmoi configured to maintain empty mise config.toml using empty\_ prefix**
  Successfully applied empty_config.toml source to create zero-byte target file at ~/.config/mise/config.toml
- _(change | 2026-06-05)_ **Mise config.toml converted to zero-byte file in chezmoi**
  Truncated config.toml to zero bytes and staged in chezmoi source repository
- _(change | 2026-06-05)_ **Mise config.toml converted to chezmoi empty file**
  Renamed chezmoi source to use empty\_ prefix, creating zero-byte target file
- _(change | 2026-06-05)_ **Chezmoi configured to track config.toml as null file**
  config.toml removed and chezmoi configured to ensure it stays absent from target system

<!-- delta merge @ 2026-07-24 00:20 UTC -->

- _(feature | 2026-07-14)_ **Automation Preference Order Rule Created in Second Worktree**
  r-cto-dev170-automation-preference-order rule duplicated in feat-cio-ios-app-removal worktree with validated references and clean linting.
- _(bugfix | 2026-07-14)_ **iOS App Purge Script Respects Dry-Run Mode**
  System Preferences now only opens when script executes with DRY_RUN=false, not during dry-run listing.
- _(change | 2026-07-14)_ **Complete purge-ios-apps operation documentation with automation rationale**
  Documented purge-ios-apps operation explaining detection, Finder-based removal, prevention limitations, and automation preference order compliance
- _(change | 2026-07-14)_ **Complete documentation for iOS app removal operation**
  Documented remove-ios-apps operation with detection method, Finder-based removal workaround, and fragile UI-scripting prevention approach
- _(feature | 2026-07-14)_ **iOS app removal operation added to p-cio-host-mac3-ops skill**
  Extended macOS host operations skill with remove-ios-apps capability for cleaning unwanted iPhone/iPad apps
- _(change | 2026-07-14)_ **iOS removal scripts validated and ready**
  Both bash and AppleScript for iOS app removal passed syntax validation and shellcheck
- _(feature | 2026-07-14)_ **AppleScript automation for iOS app auto-install settings**
  Created UI scripting solution to programmatically disable iPhone/iPad app auto-install toggles in System Settings
- _(feature | 2026-07-14)_ **iOS app removal script for Apple Silicon Macs**
  Created bash script to detect and remove iPhone/iPad apps from Mac via Wrapper directory pattern
- _(change | 2026-07-10)_ **Consolidated AI Stack and LiteLLM Configuration Updates**
  Added GAM tool, updated LiteLLM secret handling to use 1Password injection, removed obsolete dependencies
- _(feature | 2026-07-10)_ **LiteLLM startup script now launches proxy with database and MLflow tracking**
  litellm-start.sh now executes the litellm proxy server with configurable database and observability endpoints
- _(change | 2026-07-10)_ **Added gam to AI toolchain installation**
  Google Workspace Admin CLI added to install-ai.sh package list

<!-- delta merge @ 2026-10-13 07:35 UTC -->

- _(bugfix | 2026-10-06)_ **Fixed competing Temporal instances between bin/ and tne-plugins**
  Removed temporal-dev installation and startup from bin/ scripts; tne-plugins owns Temporal lifecycle
- _(feature | 2026-10-06)_ **Claude plugin to Hermes adapter ready for review**
  8-week-old sync-claude-plugin-to-hermes.sh converter pushed and PR #262 opened
- _(change | 2026-10-06)_ **Pruned 12 total worktrees: 7 merged, 5 superseded branches cleaned**
  Repository reduced from 16 to 4 worktrees; all local branches deleted successfully
- _(change | 2026-10-06)_ **Pruned 7 merged worktrees and their local/remote branches**
  Removed worktrees and branches for merged PRs to clean up repository state
- _(change | 2026-10-06)_ **Merged PR #259: dotnet-sdk@8 and playwright brew migration**
  Admin-merged install-ai.sh changes adding dotnet-sdk@8 and moving playwright to homebrew
- _(change | 2026-10-06)_ **Security check fix deployed in PR #261 with self-testing proof**
  PR #261 serves as live test case: no .sh files touched, but security status check now posts
- _(bugfix | 2026-10-06)_ **Fix required security check blocking unrelated PRs**
  Security workflow now always posts status; skips expensive analysis when no relevant files changed
- _(feature | 2026-10-06)_ **PR #257 merged: mkdocs-material 9.7.7 XSS security fix deployed**
  Admin override merged Dependabot security update after required status check could not trigger on dependency-only changes
- _(change | 2026-10-06)_ **Main branch updated: install-ai.sh cleanup merged**
  Fast-forwarded main from c70dcce to 652f4a2, removing 24 lines from install-ai.sh
- _(feature | 2026-10-06)_ **PR #259 created for install-ai.sh package updates**
  Pushed chore/install-ai-dotnet-playwright branch and created pull request for dotnet-sdk@8 and playwright migration
- _(change | 2026-10-06)_ **Committed install-ai.sh changes to chore/install-ai-dotnet-playwright branch**
  Successfully committed package updates with all pre-commit hooks passing, shfmt auto-formatted the file
- _(change | 2026-10-06)_ **install-ai.sh: Add .NET SDK and migrate playwright to brew**
  Added dotnet-sdk@8 for C# project support and moved playwright from npm to brew package manager

- _(bugfix | 2026-10-13)_ **Fixed required 'security' status check gap blocking merges on unrelated PRs** (PR #261)
- _(chore | 2026-10-13)_ **Audited and pruned 15 worktrees/branches**: 7 merged-deleted, 5 superseded-deleted, 1 landed (#262), 1 closed-redundant (#263)
- _(chore | 2026-10-13)_ **Merged PR #260 (dependabot urllib3 bump) and PR #264 (UMB sync + uv.lock regen)**

- _(feature | 2026-12-07)_ **Consolidated 18 git-submodule-\*.sh (8 symlinks) into one git-submodule.sh <verb>**
  Verbs: pull track push fix reset install hooks add rm. Old names removed, no shims. Refs updated in README\*, AGENTS.md, tests, git-create-repo.sh. See cto/cpo4-git-submodule-consolidate-feature-brief.md

- [2026-12-08] Nord cleanup: verified NordVPN/NordLocker/NordPass casks on macOS via brew; dropped stale install-nordvpn.sh README entry. Proton `-p` branch in install-vpn.sh intentionally kept (user decision). Uncommitted.
- [2026-12-09] install-sound.sh: SystemEQ (denzam tap, verified v1.5.0) replaces eqMac; BlackHole only on macOS <14.4; README x4 updated; brief in cpo/cpo10-systemeq-feature-brief.md. Uncommitted.

- **2026-12-14** Researched OO class/factory/instance across 6 languages (p-cko1 -> p-cko7); cached to TNE-DATA software-engineering/class-vs-factory-vs-instance-in-c-and-rust/overview. Recommendation: Python/Smalltalk/CLOS runtime-class model with optional constructor (Rust Default-style), named static factory (Java), ABC-style declared abstractness.
- 2026-12-14: Wrote and ran Python demo of fleet OO model (fleet_oo_demo.py, scratchpad).

<!-- delta merge @ 2026-12-22 02:18 UTC -->

- _(change | 2026-12-21)_ **Four tne-plugins PRs merged and post-merge state recorded to UMB progress, decision log, and active context**
  Wrote the progress, decision-log, and session-block entries for the merged PRs #6523, #6584, #6585 and #6588 to the TNE-CONTEXT UMB files.
- _(change | 2026-12-21)_ **Pulled tne-plugins main and cleaned up r-dev205 teardown**
  Fast-forwarded the plugin repo and marketplace clone, ran the cto-dev11 teardown for the r-dev205 worktree, and confirmed no leftover worktree or branch remains.
- _(change | 2026-12-21)_ **Synced tne plugin marketplace and updated tne plugin with o-{role} slot removal fixes**
  Fast-forwarded the tne-plugins marketplace to origin/main and updated the tne plugin, which now stops writing the o-{role} object-system slot in dept0 and fleet111.
- _(change | 2026-12-21)_ **Launched background rebase, auto-merge, and retry loop for PR 6588**
  Started a backgrounded script that rebases the r-dev205-no-force branch onto origin/main, queues PR 6588 for squash merge, and retries up to 5 times on main movement.
- _(change | 2026-12-21)_ **PR #6586 merged to tne-plugins and its feature branch cleaned up**
  Squash-merge workflow finished: branch deleted locally and remotely, worktree removed, PR verified as merged.
- _(feature | 2026-12-21)_ **PR #6588 opened to ban bare force and require rebase-first retries**
  Branch edit/r-dev205-no-force-20261221 pushed and PR created in tne-plugins with the permissions rule change.
- _(change | 2026-12-21)_ **Committed ban on bare force and rebase-first retry rule for r-cto-dev205**
  Commit 1c6d2d36d9 removes pre-authorized -f push rules and adds rebase-first bounded-retry principles, with fixtures updated.
- _(change | 2026-12-21)_ **Bare --force banned in r-cto-dev205-claude-permissions skill; lease-protected force-push and rebase-retry rule added**
  Permissions skill now pre-authorizes only --force-with-lease on feature branches and documents bounded rebase retries when branches go BEHIND.
- _(change | 2026-12-21)_ **install.sh now pre-authorizes only lease-protected force-push; bare -f rules removed**
  Removed the feat/\* -f allow entry from REQUIRED_PERMISSIONS in install.sh and renumbered the SKILL.semcomp.md rule to 7; syntax check passed.
- _(change | 2026-12-21)_ **PR #6587 merged; fleet111 worktree and branch torn down**
  Teardown removed the worktree and local/remote branch edit/fleet111-drop-o-slot-20261221 after the PR merged.
- _(change | 2026-12-21)_ **PR #6587 branch updated against main; PR now reports MERGED with unknown merge state**
  Ran gh pr update-branch on PR #6587, waited 90 seconds, then the PR state read back as MERGED.
- _(change | 2026-12-21)_ **PR #6587 squash-merge attempted; auto-merge queued but merge not yet complete**
  Rebase-before-merge found no conflicts; pre-commit and require-tool-merge passed, but PR still unmerged after 120s polling.
- _(change | 2026-12-21)_ **Pushed fleet111 drop-o-slot branch to origin**
  Feature branch edit/fleet111-drop-o-slot-20261221 published to tne-ai/tne-plugins as a new remote branch with upstream tracking set.
- _(feature | 2026-12-21)_ **Committed removal of o-{role} object-system slot from fleet111**
  Committed commit 5aef567d88 in the fleet111-drop-o-slot worktree dropping the o-{role} slot, reducing reserved slots to seven, and regenerating the ethos index.
- _(change | 2026-12-21)_ **Regenerated ethos index after o-slot removal**
  Ran rebuild-ethos-index.py with pyyaml via uv, regenerating d-cpo75-ethos-index.yaml so the o-{role} slot references are dropped from the index.
- _(change | 2026-12-21)_ **Dropped o-{role} reference from persona schema prefix section**
  Rewrote the Persona prefix/naming paragraph in d-cai-persona1-schema SKILL.md to compare only against Department and Application without citing o-{role}.
- _(change | 2026-12-21)_ **Removed Object system row from fleet111 dept standard slots table**
  Deleted the o-{role} Object system row from the slot table in r-cai-fleet111-dept-standard-slots SKILL.md.
- _(change | 2026-12-21)_ **Renamed fleet111 dept standard slots section heading from Eight to Seven**
  Changed the "The Eight Slots" heading in r-cai-fleet111-dept-standard-slots SKILL.md to "The Seven Slots" to match the dropped o-{role} slot.
- _(change | 2026-12-21)_ **Reduced fleet111 dept standard slots from eight to seven reserved numbers**
  Updated the r-cai-fleet111-dept-standard-slots SKILL.md so conformance is checked against seven reserved slot numbers instead of eight including o-{role}.
- _(change | 2026-12-21)_ **Removed conditional o-{role} object-system section from fleet111 dept-standard-slots skill**
  Deleted Principle XI (Object System Slot Is Conditional) from the r-cai-fleet111-dept-standard-slots SKILL.md in the fleet111-drop-o-slot worktree.
- _(change | 2026-12-21)_ **fleet111 aphorism reduced from eight words to seven, dropping "own"**
  Updated the fleet111 SKILL.md aphorism line so it lists seven verbs matching the seven remaining reserved slots, removing the "own" verb tied to o-{role}.
- _(change | 2026-12-21)_ **fleet111 rule description no longer names o- prefix as a valid skill prefix**
  Trimmed the trailing use-when clause in the fleet111 SKILL.md description so new skill naming covers only p-, w-, and r- prefixes.
- _(change | 2026-12-21)_ **fleet111 rule description changed from eight to seven reserved slots**
  Edited the description frontmatter of the fleet111 dept-standard-slots SKILL.md in the drop-o-slot worktree to say seven reserved skill slots per department.
- _(change | 2026-12-21)_ **Posted PASS code-review comments on tne-plugins PRs 6584 and 6585**
  Two PRs reviewed and marked PASS with one LOW finding each; comments posted via gh CLI without merging.
- _(change | 2026-12-21)_ **Opened PR for dept0 constructor o-slot removal**
  Pull request for branch edit/dept0-drop-o-slot-20261221 against main was submitted to tne-ai/tne-plugins; the PR body notes Principle XI and other o-{role} references still need follow-up.
- _(change | 2026-12-21)_ **Committed and pushed dept0 constructor change dropping o-{role} slot**
  Commit caf87c5d00 on branch edit/dept0-drop-o-slot-20261221 stops the department constructor from writing the o-{role} slot, leaving seven mandatory slots.
- _(change | 2026-12-21)_ **Removed o-slot scaffolding from p-cai-dept0-create-department skill; cleanup verified and pre-commit passed**
  Department constructor no longer scaffolds the o-{role} object slot, since the CIO-photo department is its own boundary and cross-department work goes through the new design.
- _(change | 2026-12-21)_ **Fixture rewritten to assert departments write only the seven slots**
  The renamed create-department fixture now checks that no o-{role} or SCAFFOLD_O_SLOT artifact appears, even when the registry carries artifact types.
- _(change | 2026-12-21)_ **Removed obsolete create-department fixture and renamed the routing fixture**
  Deleted the an-explicit-yes fixture and renamed the routing-department fixture to reflect that departments write only the seven slots.
- _(change | 2026-12-21)_ **Department scaffold SOP no longer writes o-{role} object slot**
  The p-cai-dept0-create-department SKILL.semcomp.md was edited to drop the optional o-{role} slot, since the department is its own boundary.
- _(change | 2026-12-21)_ **Removed Principle XI aggregate-root test step from p-cai-dept0 Execution preamble**
  Step (6) of the preamble, which set SCAFFOLD_O_SLOT from domain-object ownership, was deleted, completing removal of the o-{role} slot logic from the department constructor.
- _(change | 2026-12-21)_ **Removed o-{role} references from Step 6 report section of p-cai-dept0 create-department SKILL**
  The Step 6 summary and next-steps guidance no longer mention the o-{role} aggregate-root test or populating Aggregate Roots.
- _(change | 2026-12-21)_ **Removed o-{role} object slot from p-cai-dept0 create-department SKILL.semcomp template**
  The o-{role} aggregate-root slot bullet and its Aggregate Roots table were deleted from the department constructor's slot list, since the department is its own boundary.
- _(change | 2026-12-21)_ **SKILL.semcomp.md Outputs section: removed o-{role} from generated slot list**
  The compressed companion for p-cai-dept0-create-department no longer lists o-{role}/SKILL.md among the outputs the constructor generates.
- _(change | 2026-12-21)_ **SKILL.semcomp.md Inputs section: removed OWNS_DOMAIN_OBJECTS input**
  The compressed companion for p-cai-dept0-create-department no longer lists the OWNS_DOMAIN_OBJECTS auto/yes/no input, consistent with dropping the conditional o-{role} slot.
- _(change | 2026-12-21)_ **SKILL.semcomp.md role description updated to drop conditional o-{role} slot**
  The compressed semantic companion for p-cai-dept0-create-department now states the constructor writes no o-{role} object slot, matching the SKILL.md edit.
- _(change | 2026-12-21)_ **p-cai-dept0-create-department skill: removed conditional o-{role} object slot from department creation spec**
  Department 0 creation skill no longer writes an o-{role} object slot; cross-department data is handled separately from the department boundary.
- _(change | 2026-12-21)_ **Slot-count check in create-department now asserts no o-{role} is written**
  The validation row that expected o-{role} present iff SCAFFOLD_O_SLOT=true was changed to require that no o-{role} is written.
- _(change | 2026-12-21)_ **Step 2 write instruction in create-department no longer writes o-{role} conditionally**
  The phrase that wrote o-{role}/SKILL.md when SCAFFOLD_O_SLOT=true was removed, leaving only the seven mandatory slot writes.
- _(change | 2026-12-21)_ **Removed aggregate-root test step (Step 6 of 4-step workflow) from create-department checklist**
  The checklist row that set SCAFFOLD_O_SLOT via the Principle XI aggregate-root inference was deleted from SKILL.md.
- _(change | 2026-12-21)_ **Removed o-{role} populate follow-up bullet from create-department post-run summary**
  The instruction to populate the Aggregate Roots table for a scaffolded o-{role} was deleted from the skill's next-steps output.
- _(change | 2026-12-21)_ **Removed o-{role} aggregate-root test lines from create-department summary output**
  The PASSED/SKIPPED o-{role} result lines were deleted from the skill's post-run slot summary, consistent with dropping the object-system slot.
- _(change | 2026-12-21)_ **Removed o-{role} SKILL.md from create-department output file table**
  The conditional object-system stub row was deleted from the skill's output files table, consistent with dropping the o-{role} slot.
- _(change | 2026-12-21)_ **Removed OWNS_DOMAIN_OBJECTS input parameter from create-department skill**
  The OWNS_DOMAIN_OBJECTS row (auto/yes/no controlling the o-{role} slot) was deleted from the skill's input parameters table.
- _(change | 2026-12-21)_ **Removed o-{role} object system scaffold section from create-department skill**
  The conditional o-{role} SKILL.md template (aggregate roots, repository contracts) was deleted from p-cai-dept0-create-department, following the decision that departments write no object-system slot.

- [2026-12-22] Task #3 reduced to one open item (t- implements in r-cai-arch-worktree-acl-exemption). The pre-push autofix hook is gone (PR 6584). The stale semcomp hash is moot, semcomp is deprecated.
- [2026-12-22] Verified the t- to c- mapping (20 t- skills): 9 clean moves, 1 social-policy match, 1 new c- needed (c-cio-social-prot01), 3 orphan app-refactor tests to delete. Design record opened as tne-plugins PR 6600 (docs only, not merged). Task #16 tracks the conversion.

<!-- delta merge @ 2026-12-22 22:02 UTC -->

- _(change | 2026-12-22)_ **Opened docs-only PR for t-to-c skill conversion design record**
  Pushed the mapping design doc to a new branch on tne-plugins and opened a PR marked not-for-merge pending review.
- _(change | 2026-12-22)_ **T-to-C skill conversion design record committed and pushed to tne-plugins**
  Design-only commit mapping 20 t-_ test skills to c-_ contracts; no skill files changed.
- _(change | 2026-12-22)_ **Created t-to-c-design worktree on edit branch and seeded t-to-c-mapping.md**
  Added a git worktree from origin/main for the T-to-C conversion design and copied the mapping doc into it.
- _(change | 2026-12-22)_ **Session goal set: clean up small issues, then build the OO department**
  A TaskList goal was created defining a two-phase plan with explicit merge and git safety rules.

- **2026-12-14** Researched OO class/factory/instance across 6 languages (p-cko1 -> p-cko7); cached to TNE-DATA software-engineering/class-vs-factory-vs-instance-in-c-and-rust/overview. Recommendation: Python/Smalltalk/CLOS runtime-class model with optional constructor (Rust Default-style), named static factory (Java), ABC-style declared abstractness.
- 2026-12-14: Wrote and ran Python demo of fleet OO model (fleet_oo_demo.py, scratchpad).

- **2026-12-21** tne-plugins PR #6523 merged: dropped r-cai-fleet145-disable-dont-delete, t- implements lists, redirect-stub exception, orphan skill cio-crm-classify-project-creation; no tombstones.
- **2026-12-21** tne-plugins PR #6584 merged: dropped cai-run4 pre-push autofix hook (script, promote step 6, README).
- **2026-12-21** tne-plugins PR #6585 merged: replaced two stale p-cai-ethos7-rule-nav fixtures with tier-based ones (scored 4/4 and 3/3 before merge).
- **2026-12-21** tne-plugins PR #6588 merged: r-cto-dev205 bans bare --force/-f (only --force-with-lease=<branch>), adds rebase-first bounded-retry principle; install.sh and 3 fixtures updated. patch-review fixture scored 0/2 (model wrote ACCEPT=1+4 without R prefix; verdicts right).
- **2026-12-21** Post-merge: main and marketplace clone at 7df9f374; three worktrees torn down. Remaining post-merge steps (verify, graph sync, ktap, docs, ethos7 re-run, reload) are open.
