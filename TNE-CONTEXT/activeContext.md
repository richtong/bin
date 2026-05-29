## Current Focus

Pomatez ESC fix complete and running locally (unsigned arm64 app). Pending: cert renewal to build signed DMG for homebrew tap. Apple codesigning secrets infrastructure in place (install-apple-codesigning.sh + install-1password.sh entries). bin PR #34 open.

## Open Blockers

- **p-cpo4 worktree orphaned** — `improve-p-cpo4-impl-pattern` has 1 unpushed commit + uncommitted deletions; ethos pyramid system (`r-cai-ethos5-pyramid`, `p-cai-ethos1-rule-nav`, `d-cpo75-ethos-index`) not yet shipped
- Run `p-cto5-rank-ccr-models` to refresh CCR model selection (requires `/marketplace → tne-plugins → Update` first)
- **lib PR #73 open** — fixes cliproxyapi port 8080→8317, ai-auth gemini/codex OAuth, ai-run→ai dependency chain; needs merge + `make ai-auth PROVIDER=kimi` (token expired)
- **Pomatez signed DMG** — blocked on Apple Developer ID Application cert renewal at developer.apple.com; run `bash install-apple-codesigning.sh --renew-cert` for 8-step walkthrough

## Active Decisions

- `make ai` and `make ai-local` are now the same target — one stack serves all models
- `webContents.on('before-input-event')` for Esc in Pomatez break window (not globalShortcut — system-wide interception)
- Apple codesigning secrets in 1Password DevOps vault `Apple Developer Codesigning Dev`; injected via op:// in install-1password.sh
- `make ai-run MODEL=<name>` accepts any LiteLLM model_name; ANTHROPIC_BASE_URL custom endpoint disables Claude Code's model allowlist
- `setsid` is the correct daemonization for LiteLLM in session hooks (not `nohup`)
- Hook `.sh` files use kebab-case; `TNE_CCO11_STAMP=1` is the correct bypass for stamp git operations outside a worktree
- `include.avg.mk` in lib provides `make avg-add / avg-remove / avg-status / avg-sudoers` — excludes `$WS_DIR` from AVG real-time scanning; added to bin Makefile in PR #35

## Next Steps

1. Merge bin PR #34 (Apple codesigning secrets in 1Password)
2. Renew Apple Developer ID Application cert (`bash install-apple-codesigning.sh --renew-cert`)
3. Run `bash install-apple-codesigning.sh` to populate 1Password and push to GitHub Actions
4. Build signed DMG: `cd $WS_DIR/git/src/extern/pomatez && yarn build:mwl`
5. Create homebrew tap release (see PATCH.md Option B in extern/pomatez)
6. Merge lib PR #73 (cliproxyapi port + OAuth + ai-run dependency)
7. Run `make ai-auth PROVIDER=kimi` (kimi token expired ~2026-05-21)
8. Pick up `improve-p-cpo4-impl-pattern` worktree — ship ethos pyramid system

## Patterns Noticed

- `webContents.on('before-input-event')` is the correct Electron pattern for window-scoped key blocking; `globalShortcut` is system-wide and should only be used when global capture is the intent
- `security find-identity -v -p codesigning | grep "Developer ID Application"` — canonical check for valid codesigning identity
- `ANTHROPIC_BASE_URL` pointing at a custom endpoint disables Claude Code's model ID allowlist — any `model_name` registered in LiteLLM config.yaml works with `--model`
- `setsid bash -c "cmd </dev/null >>log 2>&1" &>/dev/null &` — correct pattern for session-persistent sidecars
- r- skills should be self-contained (not delta-only) — LLM has no recursive recall of `extends:` chains at runtime
- `make avg-add` (from `lib/include.avg.mk`) excludes `$WS_DIR` from AVG real-time scanning — run `make avg-sudoers` once first to avoid password prompts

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
