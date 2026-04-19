# Active Context

## Current Focus

Post-merge cleanup after two sessions (Apr 17–18). What shipped:

1. **install-claude.sh CCR providers updated** — added Kimi (kimi-k2.5), MiniMax (MiniMax-M2.7), updated Qwen (qwen3-coder-next), updated GLM (glm-5.1); Router defaults updated to point think/longContext → kimi-k2.5, default → glm-5.1. Changes unstaged in bin repo.
2. **p-cto5-rank-ccr-models skill** — merged PR #945 (`12c0f8c5b`). Dynamic CCR model ranking skill with TTL cache, approval checkpoints (vendors then models), dated rationale file, upsert-ccr-providers.sh helper.
3. **bats-smoke-tests pre-commit fix** — merged `e8961916d`. `config.local.yaml` added to `.gitignore` and untracked; navigator flock key scoped to `ppid-$$` when no session ID. Cleared 19 stale worktree stashes.
4. **install-tne.sh** — new file staged in bin repo, not yet committed.

## Open Blockers

None currently.

## Active Decisions

None open.

## Next Steps

1. Commit bin repo: `install-tne.sh` (staged A), `install-claude.sh` (unstaged M), `install-mise.sh` (staged M), `install-markdown.sh` (unstaged M)
2. Reload tne-plugins cache: `/plugin reload tne-plugins`
3. Run Task #1: `p-cto5-rank-ccr-models` to select and apply CCR model providers

## Patterns Noticed

- `config.local.yaml` (navigator local state) must never be git-tracked — it's updated every session and causes pre-commit stash loops if tracked
- Pre-commit stash accumulation (19+ stashes) corrupts working tree state; periodic `git stash clear` in worktrees is good hygiene
- bats tests pass when run directly from worktree but fail via pre-commit when a tracked auto-managed file is dirty
- `app` repo has branch protection on `main` — merges require PR + approval; use `tne-ops` account for admin merges
