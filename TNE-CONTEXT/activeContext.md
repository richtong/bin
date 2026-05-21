## Current Focus

AI bridge fixes complete. lib PRs #72 (claude-code-proxy serve fix) and #73 (cliproxyapi port 8317, OAuth login, ai-run→ai dependency) authored; #72 merged, #73 open. make ai-run MODEL=kimi-k2.6 unblocked pending: (1) merge PR #73, (2) make ai-auth PROVIDER=kimi (token expired).

## Open Blockers

- **p-cpo4 worktree orphaned** — `improve-p-cpo4-impl-pattern` has 1 unpushed commit + uncommitted deletions; ethos pyramid system (`r-cai-ethos5-pyramid`, `p-cai-ethos1-rule-nav`, `d-cpo75-ethos-index`) not yet shipped
- Run `p-cto5-rank-ccr-models` to refresh CCR model selection (requires `/marketplace → tne-plugins → Update` first)
- **lib PR #73 open** — fixes cliproxyapi port 8080→8317, ai-auth gemini/codex OAuth, ai-run→ai dependency chain; needs merge + `make ai-auth PROVIDER=kimi` (token expired)

## Active Decisions

- `make ai` and `make ai-local` are now the same target — one stack serves all models
- `make ai-run MODEL=<name>` accepts any LiteLLM model_name; ANTHROPIC_BASE_URL custom endpoint disables Claude Code's model allowlist
- `setsid` is the correct daemonization for LiteLLM in session hooks (not `nohup`)
- Hook `.sh` files use kebab-case; `TNE_CCO11_STAMP=1` is the correct bypass for stamp git operations outside a worktree
- `claude-code-proxy serve` is the only valid run subcommand (not `kimi start`); port set via `PORT` env var
- `cliproxyapi` default port is 8317 (set in `/opt/homebrew/etc/cliproxyapi.conf`); OAuth stored in `~/.cli-proxy-api/` via `cliproxyapi -login`
- `make ai-run` now depends on `make ai` — one command starts stack + launches harness

## Next Steps

1. Merge lib PR #73 (cliproxyapi port + OAuth + ai-run dependency)
2. Run `make ai-auth PROVIDER=kimi` (kimi token expired ~2026-05-21T08:35)
3. Pick up `improve-p-cpo4-impl-pattern` worktree — ship ethos pyramid system
4. Run `p-cto5-rank-ccr-models` after plugin cache reload

## Patterns Noticed

- `ANTHROPIC_BASE_URL` pointing at a custom endpoint disables Claude Code's model ID allowlist — any `model_name` registered in LiteLLM config.yaml works with `--model`
- `setsid bash -c "cmd </dev/null >>log 2>&1" &>/dev/null &` — correct pattern for session-persistent sidecars
- `TNE_CCO11_STAMP=1` exempts stamp git operations from the CAI Workflow Gate
- r- skills should be self-contained (not delta-only) — LLM has no recursive recall of `extends:` chains at runtime
- Ethos pyramid (tier 0=apex always → tier 3=full text) is designed solution for minimal-byte ethos injection; lives in p-cpo4 worktree, not yet shipped
- Bridge startup debugging pattern: check port (nc -z), check auth status (`claude-code-proxy <provider> auth status`), check process (lsof -i :PORT), check log tail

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
