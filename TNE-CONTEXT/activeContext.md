# Active Context

## Current Focus

llama-server local inference stack complete. `make ai` now starts the full sidecar stack (postgres/redis/mlflow/litellm/temporal/llama-server); any model reachable via `make ai-run MODEL=<name>` — Claude Max, Kimi, Gemini, or local GPU via lls/\*. All tne-plugins PRs merged.

## Open Blockers

- **p-cpo4 worktree orphaned** — `improve-p-cpo4-impl-pattern` has 1 unpushed commit + uncommitted deletions; ethos pyramid system (`r-cai-ethos5-pyramid`, `p-cai-ethos1-rule-nav`, `d-cpo75-ethos-index`) not yet shipped
- Run `p-cto5-rank-ccr-models` to refresh CCR model selection (requires `/marketplace → tne-plugins → Update` first)
- **lib PR #73 open** — fixes cliproxyapi port 8080→8317, ai-auth gemini/codex OAuth, ai-run→ai dependency chain; needs merge + `make ai-auth PROVIDER=kimi` (token expired)

## Active Decisions

- `make ai` and `make ai-local` are now the same target — one stack serves all models
- `make ai-run MODEL=<name>` accepts any LiteLLM model_name; ANTHROPIC_BASE_URL custom endpoint disables Claude Code's model allowlist
- `setsid` is the correct daemonization for LiteLLM in session hooks (not `nohup`)
- Hook `.sh` files use kebab-case; `TNE_CCO11_STAMP=1` is the correct bypass for stamp git operations outside a worktree

## Next Steps

1. Pick up `improve-p-cpo4-impl-pattern` worktree — ship ethos pyramid system (r-cai-ethos5-pyramid, p-cai-ethos1-rule-nav, d-cpo75-ethos-index, r-cai88-ethos-traverse)
2. Run `p-cto5-rank-ccr-models` after plugin cache reload

## Patterns Noticed

- `ANTHROPIC_BASE_URL` pointing at a custom endpoint disables Claude Code's model ID allowlist — any `model_name` registered in LiteLLM config.yaml works with `--model`
- `setsid bash -c "cmd </dev/null >>log 2>&1" &>/dev/null &` — correct pattern for session-persistent sidecars
- `TNE_CCO11_STAMP=1` exempts stamp git operations from the CAI Workflow Gate
- r- skills should be self-contained (not delta-only) — LLM has no recursive recall of `extends:` chains at runtime
- Ethos pyramid (tier 0=apex always → tier 3=full text) is designed solution for minimal-byte ethos injection; lives in p-cpo4 worktree, not yet shipped
