## Task List

| #   | Task                                              | Status      | Notes                                                                   |
| --- | ------------------------------------------------- | ----------- | ----------------------------------------------------------------------- |
| 1   | sys-optimize.sh PR #42                            | **Merged**  | Merged to main as commit b7513b4                                        |
| 2   | pomatez-signed-dmg                                | pending     | Blocked on Apple Developer ID cert renewal                              |
| 3   | p-cpo4 ethos pyramid                              | in flight   | improve-p-cpo4-impl-pattern worktree has unpushed commit                |
| 4   | End-to-end department creation orchestrator        | in flight   | Gap: p-cai-fleet6 scaffolds stubs only; no scaffold→fill→PR→sync skill |
| 5   | OSS LLM loader decision                           | **Done**    | Verdict written: llama.cpp 9/10, Ollama 8/10, LM Studio 5/10 GUI-only  |
| 6   | install-tne.sh                                    | **Merged**  | Committed and pushed                                                    |
| 7   | install-claude.sh CCR provider updates            | **Merged**  | Committed and pushed                                                    |
| 8   | install-mise.sh                                   | **Merged**  | Committed and pushed                                                    |
| 9   | install-markdown.sh                               | **Merged**  | Committed and pushed                                                    |
| 10  | install-litellm.sh                                | in flight   | M (unstaged) — SambaNova/DeepSeek-V3 + MODELS_EXCLUDE; needs commit    |
| 11  | ai-help.sh + litellm-start.sh                     | in flight   | Untracked new files in bin repo                                         |
| 12  | .gitignore                                        | in flight   | M (unstaged) in bin repo                                                |
| 13  | Run p-cto5-rank-ccr-models                        | pending     | Refresh CCR model selection (prereq: /plugin reload)                    |
| 14  | Narrow GitHub Actions push triggers               | upcoming    | Change `**` → `[main, master]` across bin-adjacent repos               |
| 15  | Fix: cai-umb-write.py not created                 | known issue | p-cai-mem2 falls back to direct Edit/Write tools                        |
| 16  | Fix: cto-dev21-stamp-skills.sh missing            | known issue | Per-skill hash stamping skipped during version bump                     |
| 17  | Fix: markdownlint-cli2 vs prettier loop           | known issue | Convergence required each session on TNE-CONTEXT files                  |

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
- *(refactor | 2026-06-01)*  **Refactored cio32 to absorb cio28 as multi-operation hub**
  cio32-administer-machine expanded to operation-based routing with cio28-analyze-system-performance deprecated and merged

## Current Session (2026-06-08)

<!-- session: cai-load-context:EDBADE8F -->

**Focus:** Session start — context load from claude-mem; litellm + ai-help tooling in flight

**Context:**
- install-litellm.sh modified (unstaged) — SambaNova/DeepSeek-V3 + MODELS_EXCLUDE filter added
- ai-help.sh + litellm-start.sh — new untracked files, not yet committed
- .gitignore modified (unstaged)
- GITHUB_TOKEN removed from ~/.bash_profile, ~/.zshrc, ~/ws/git/src/.envrc, install-1password.sh (obs #681)
- Recent merged: kimi-k2.6 → claude-code-proxy routing fix (PR #86), ObjectSkills branch protection (PR #87), chezmoi REPO_PREFIX fixes

**Open Blockers:**
- None

**Next Steps:**
1. Commit + push install-litellm.sh, ai-help.sh, litellm-start.sh, .gitignore changes
2. Continue p-cpo4 ethos pyramid (unpushed worktree commit)
3. Renew Apple Developer cert → build pomatez signed DMG
