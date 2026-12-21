## Task List

| #   | Task                                               | Status      | Notes                                                                                                    |
| --- | -------------------------------------------------- | ----------- | -------------------------------------------------------------------------------------------------------- |
| 1   | sys-optimize.sh PR #42                             | **Merged**  | Merged to main as commit b7513b4                                                                         |
| 2   | pomatez-signed-dmg                                 | pending     | Blocked on Apple Developer ID cert renewal                                                               |
| 3   | p-cpo4 ethos pyramid                               | in flight   | improve-p-cpo4-impl-pattern worktree has unpushed commit                                                 |
| 4   | End-to-end department creation orchestrator        | in flight   | Gap: p-cai-fleet6 scaffolds stubs only; no scaffold→fill→PR→sync skill                                   |
| 5   | OSS LLM loader decision                            | **Done**    | Verdict written: llama.cpp 9/10, Ollama 8/10, LM Studio 5/10 GUI-only                                    |
| 6   | install-tne.sh                                     | **Merged**  | Committed and pushed                                                                                     |
| 7   | install-claude.sh CCR provider updates             | **Merged**  | Committed and pushed                                                                                     |
| 8   | install-mise.sh                                    | **Merged**  | Committed and pushed                                                                                     |
| 9   | install-markdown.sh                                | **Merged**  | Committed and pushed                                                                                     |
| 10  | install-litellm.sh + ai-help.sh + litellm-start.sh | **Merged**  | PR #88 merged — op inject startup, LaunchAgent wired, model listing                                      |
| 11  | .gitignore                                         | **Merged**  | PR #88 — .worktree/ excluded                                                                             |
| 12  | Run p-cto5-rank-ccr-models                         | pending     | Refresh CCR model selection (prereq: /plugin reload)                                                     |
| 13  | Narrow GitHub Actions push triggers                | upcoming    | Change `**` → `[main, master]` across bin-adjacent repos                                                 |
| 14  | Fix: litellm-start.sh provider keys not injected   | blocker     | op inject only resolves LITELLM_MASTER_KEY; api-keys.yaml op:// refs unexpanded — 0/10 endpoints healthy |
| 15  | Fix: no litellm vars in .zshrc                     | blocker     | Audit install scripts for litellm env var exports to shell profiles                                      |
| 16  | objectskills-protect worktree                      | in flight   | feat/objectskills-branch-protection-20260608 — check/merge pending                                       |
| 17  | Fix: cai-umb-write.py not created                  | known issue | p-cai-mem2 falls back to direct Edit/Write tools                                                         |
| 18  | Fix: cto-dev21-stamp-skills.sh missing             | known issue | Per-skill hash stamping skipped during version bump                                                      |
| 19  | Fix: markdownlint-cli2 vs prettier loop            | known issue | Convergence required each session on TNE-CONTEXT files                                                   |

## Current Session (2026-05-21)

<!-- session: fix-ai-bridges:w13t0p0 -->

## Current Session (2026-05-21)

<!-- session: fix-ai-bridges:w13t0p0 -->

**Focus:** AI subscription bridge fixes for make ai-run MODEL=kimi-k2.6

**Completed:**

- lib PR #71 merged — fixed cliproxyapi hang (nohup background, not foreground start_server_self)
- lib PR #72 merged — fixed claude-code-proxy start command (serve + PORT env, not kimi start subcommand)
- lib PR #73 authored — cliproxyapi port 8080→8317, ai-auth uses cliproxyapi -login/-codex-login, ai-run depends on ai
- bin PR #31 merged — added cliproxyapi + claude-code-proxy + codex to install-ai.sh
- Task #3 (test kimi ai-run) completed

**Blockers at session end:**

- lib PR #73 needs merge
- kimi OAuth token expired — requires interactive: make ai-auth PROVIDER=kimi

**Next session:** merge PR #73, re-auth kimi, then pick up p-cpo4 ethos pyramid

## Current Session (2026-05-26)

<!-- session: avg-cpu-fix:w17t0p0 -->

**Focus:** Mac 100% CPU diagnosis and fix

**Completed:**

- Diagnosed Mac CPU spike: com.avg.daemon at 178% + com.avg.Antivirus.EndpointSecurity at 82% triggered by new Pomatez.app install
- Found lib/include.avg.mk with make avg-add/avg-remove/avg-status/avg-sudoers targets (from prior session git log)
- Added -include $(INCLUDE_DIRS)/include.avg.mk to bin Makefile
- bin PR #35 merged (squash, admin)
- User ran make avg-sudoers + make avg-add — ~/ws now excluded from AVG real-time scanning
- Task #10 completed

**Blockers at session end:**

- None for this task

**Next session:** Merge bin PR #34, renew Apple cert, build signed DMG

## Current Session (2026-05-31)

<!-- session: 100-cpu-sys-optimize:ce7f084f -->

**Focus:** Mac 100% CPU diagnosis + sys-optimize consolidation

**Completed:**

- Diagnosed 100% CPU: corespotlightd (139%), iTerm2 (107%), AVG (53%), 6x Claude sessions
- Confirmed find /Users/rich PID 90852 was spawned by this session's investigation — not a hook
- Built lib/include.sys.mk — replaces include.avg.mk; adds Spotlight targets + combined sys-optimize/sys-restore/sys-status
- Built bin/sys-optimize.sh — bash wrapper mirroring avg-exclude.sh pattern, callable from CIO skills
- Wired install-ai.sh to call sys-optimize.sh optimize early in run
- Deleted lib/include.avg.mk (absorbed into include.sys.mk)

**Blockers at session end:**

- None — run make sys-sudoers once to set up NOPASSWD for avg + mdutil

**Next session:** Merge bin PR #34, renew Apple cert, build signed DMG

## Current Session (2026-06-01)

<!-- session: cai-load-context:a1b2c3d4 -->

**Focus:** Load TNE-CONTEXT from claude-mem observations

**Completed:**

- Pulled 42 claude-mem observations scoped to project=bin
- Classified observations: 24 home, 15 cross-repo to tne-plugins, 3 cross-repo to lib
- Updated activeContext.md Current Focus and added session block
- Updated progress.md In Flight section

**Blockers at session end:**

- None

**Next session:** Merge sys-optimize PR #42, continue p-cpo4 ethos pyramid implementation

<!-- delta merge @ 2026-06-01 23:51 UTC -->

- _(refactor | 2026-06-01)_ **Refactored cio32 to absorb cio28 as multi-operation hub**
  cio32-administer-machine expanded to operation-based routing with cio28-analyze-system-performance deprecated and merged

## Current Session (2026-06-08)

<!-- session: cai-load-context:EDBADE8F -->

**Focus:** PR #88 — litellm-start.sh via op inject + ai-help.sh; bin cleanup

**Completed:**

- PR #88 merged to tne-ai/bin: litellm-start.sh (op inject secret resolution), ai-help.sh (model listing), .gitignore (.worktree/), install-litellm.sh (LaunchAgent + portable $HOME paths)
- Fixed: litellm-start.sh log dir mkdir + op inject error surfacing (no 2>/dev/null)
- bin main branch cleaned up — reset to origin/main (was diverged with local UMB commits)
- p-cpo4 ethos pyramid worktree: branch gone (stale UMB entry), task dropped
- pomatez DMG task dropped (deferred indefinitely)

**Open Blockers:**

- None

**Next Steps:**

- objectskills-protect worktree still open (feat/objectskills-branch-protection-20260608)

## Current Session (2026-06-08)

<!-- session: cai-load-context:29DC2221 -->

**Focus:** Context load — PR #88 shipped; fixing litellm provider key injection

**Completed:**

- Pulled 7 claude-mem observations (all HOME, project=bin)
- Updated task list: tasks 10/11 → Merged (PR #88)
- Identified blocker: litellm-start.sh op inject does not expand api-keys.yaml provider secrets

**Open Blockers:**

- Task #14: litellm provider key injection fix
- Task #15: audit .zshrc for litellm env var exports

**Next Steps:**

1. Fix litellm-start.sh: op inject on api-keys.yaml before launch
2. Verify nothing writes litellm vars to .zshrc
3. Check objectskills-protect worktree

<!-- delta merge @ 2026-07-24 00:20 UTC -->

- _(refactor | 2026-07-14)_ **Refined iOS app removal script with DRY_RUN pattern**
  Renamed script to purge-ios-apps with conventional DRY_RUN parameter replacing --yes flag for safer defaults

<!-- delta merge @ 2026-10-13 07:35 UTC -->

- _(security_alert | 2026-10-06)_ **Dependabot PR #257: mkdocs-material 9.7.7 fixes DOM-based XSS vulnerability**
  Critical security update for mkdocs-material addressing XSS in search suggestions, all CI checks pass except auto-merge
- _(security_note | 2026-10-06)_ **GitHub Dependabot reports 11 vulnerabilities in bin repository**
  Default branch has 4 high, 6 moderate, and 1 low severity vulnerabilities requiring attention

## Current Session (2026-10-13)

<!-- session: claude-sonnet-5:DE976793 -->

Focus: Repo sync, PR merges, branch-protection gap fix, worktree/branch audit and cleanup.
Completed:

- Fixed required `security` status-check gap that forced admin-merge overrides (PR #261, merged).
- Audited all 15 worktrees: 7 deleted (fully merged), 5 deleted (superseded by later refactors), 1 landed as new PR #262 (merged), 1 closed as redundant PR #263 (superseded by #232 + #247), 1 left alone (umb/session-6d703a5f, session bookkeeping).
- Merged PR #260 (dependabot urllib3 bump) and PR #264 (TNE-CONTEXT UMB sync + uv.lock regen).
  Blockers: none outstanding.
  Next steps: none pending from this session; repo main is clean and in sync with origin.

## Current Session (2026-12-14)

<!-- session: oo-class-model:22f2b63b -->

**Focus:** Fleet OO model (factory → department → abstract → concrete → instance) for a darktable department; constructors optional.

**Completed:**

- Research cached in TNE-DATA: software-engineering/class-vs-factory-vs-instance-in-c-and-rust/overview
- Recommendation: Python/Smalltalk runtime-class model, optional slot 0, ABC-style abstractness
- Python demo written and run: scratchpad/fleet_oo_demo.py (abstract refusal, runtime class via slot 0, concrete without slot 0)

**Open:** constructor-optional edits to r-cai-fleet111 and p-cai-dept0 (need tne-plugins checkout path); verify hierarchy vs d-cai-ood1-object-classes; final slug p-cio-photo-darktable.
