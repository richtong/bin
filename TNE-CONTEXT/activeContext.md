## Current Focus

| #   | Task                | Status     | Notes                                                                       |
| --- | ------------------- | ---------- | --------------------------------------------------------------------------- |
| 1   | make-models-dynamic | **Active** | ai_resolve_model_names → make ai-help live cloud models; lib+bin PRs merged |
| 2   | pomatez-signed-dmg  | pending    | Blocked on Apple Developer ID cert renewal                                  |
| 3   | merge-bin-pr-34     | pending    | Apple codesigning secrets in 1Password                                      |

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

- Diagnosed Mac CPU spike: `com.avg.daemon` at 178% + `com.avg.Antivirus.EndpointSecurity` at 82% triggered by new Pomatez.app install
- Found `lib/include.avg.mk` with `make avg-add/avg-remove/avg-status/avg-sudoers` targets (from prior session git log)
- Added `-include $(INCLUDE_DIRS)/include.avg.mk` to bin Makefile
- bin PR #35 merged (squash, admin)
- User ran `make avg-sudoers` + `make avg-add` — `~/ws` now excluded from AVG real-time scanning
- Task #10 completed

**Blockers at session end:**

- None for this task

**Next session:** Merge bin PR #34, renew Apple cert, build signed DMG

## Current Session (2026-05-31)

<!-- session: 100-cpu-sys-optimize:ce7f084f -->

**Focus:** Mac 100% CPU diagnosis + sys-optimize consolidation

**Completed:**

- Diagnosed 100% CPU: corespotlightd (139%), iTerm2 (107%), AVG (53%), 6x Claude sessions
- Confirmed `find /Users/rich` PID 90852 was spawned by this session's investigation — not a hook
- Built `lib/include.sys.mk` — replaces `include.avg.mk`; adds Spotlight targets + combined `sys-optimize/sys-restore/sys-status`
- Built `bin/sys-optimize.sh` — bash wrapper mirroring avg-exclude.sh pattern, callable from CIO skills
- Wired `install-ai.sh` to call `sys-optimize.sh optimize` early in run
- Deleted `lib/include.avg.mk` (absorbed into include.sys.mk)

**Blockers at session end:**

- None — run `make sys-sudoers` once to set up NOPASSWD for avg + mdutil

**Next session:** Merge bin PR #34, renew Apple cert, build signed DMG
