# Active Context

## Current Focus

SessionStart service stability — LiteLLM setsid fix shipped (PR #1824, 2026-05-10): switched from `nohup` to `setsid` so LiteLLM survives session-end SIGTERM. Hook files renamed to kebab-case (PR #1826). settings.local.json rebuilt. Ethos pyramid system (p-cpo4 worktree) identified as next major work item.

## Open Blockers

- **p-cpo4 worktree orphaned** — `improve-p-cpo4-impl-pattern` has 1 unpushed commit + uncommitted deletions; ethos pyramid system (`r-cai-ethos5-pyramid`, `p-cai-ethos1-rule-nav`, `d-cpo75-ethos-index`) not yet shipped
- Commit pending bin repo files: `install-tne.sh` (A), `install-claude.sh` (M), `install-mise.sh` (M), `install-markdown.sh` (M)
- Run `p-cto5-rank-ccr-models` to refresh CCR model selection (requires `/marketplace → tne-plugins → Update` first)

## Active Decisions

- `setsid` is the correct daemonization for LiteLLM in session hooks (not `nohup`) — survives both session-end SIGTERM and bash tool exit
- Hook `.sh` files use kebab-case (not snake_case); `.py` hook files also use kebab-case (they are not importable modules)
- `TNE_CCO11_STAMP=1` env var is the correct bypass for stamp git operations on `plugins/` outside a worktree

## Next Steps

1. Pick up `improve-p-cpo4-impl-pattern` worktree — review what's needed to ship the ethos pyramid system (r-cai-ethos5-pyramid, p-cai-ethos1-rule-nav, d-cpo75-ethos-index, r-cai88-ethos-traverse)
2. Commit pending bin repo files (`install-tne.sh`, `install-claude.sh`, `install-mise.sh`, `install-markdown.sh`)
3. Run `p-cto5-rank-ccr-models` after plugin cache reload
4. Verify LiteLLM auto-starts cleanly on next session open (port 4000)

## Patterns Noticed

- `setsid bash -c "cmd </dev/null >>log 2>&1" &>/dev/null &` — correct pattern for session-persistent sidecars in hooks
- `TNE_CCO11_STAMP=1` exempts stamp git operations from the CAI Workflow Gate (not `TNE_CAI_PLUGIN_EDIT=1` which is for worktree creation only)
- r- skills should be self-contained (not delta-only) because LLM has no recursive recall of `extends:` chains at runtime
- Ethos pyramid (tier 0=apex always, tier 1=domain aphorism, tier 2=task aphorism, tier 3=full text) is the designed solution for minimal-byte ethos injection; lives in p-cpo4 worktree, not yet shipped
