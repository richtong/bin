# Progress

## Shipped

- **2026-04-06** Refactored installation scripts to use `config_upsert_json` / `config_edit_json` JSON helpers (lib-config.sh) — heredoc overwrites eliminated across all install-\*.sh scripts
- **2026-04-15** `install-git-tools.sh`: Blacksmith GitHub Actions runner setup — sets `RUNNER_LABEL` org variable (`blacksmith-4vcpu-ubuntu-2404`), README updated with decision table and workflow YAML pattern
- **2026-04-17** `install-claude.sh`: CCR providers updated — Kimi (kimi-k2.5, cleancache transformer), MiniMax (MiniMax-M2.7), Qwen (+qwen3-coder-next), GLM (glm-5.1); Router defaults updated
- **2026-04-17** `p-cto5-rank-ccr-models` skill merged (PR #945, `12c0f8c5b`) — dynamic CCR model ranking with TTL cache, vendor+model approval checkpoints, dated rationale file, upsert-ccr-providers.sh
- **2026-04-18** `bats-smoke-tests` pre-commit fix merged (`e8961916d`) — `config.local.yaml` gitignored+untracked; navigator flock scoped to `ppid-$$` when no session ID

## In Flight

- **install-tne.sh** — new file, staged (A) in bin repo, not yet committed
- **install-claude.sh** — CCR provider updates, unstaged (M) in bin repo, not yet committed
- **install-mise.sh** — staged (M) in bin repo, not yet committed
- **install-markdown.sh** — unstaged (M) in bin repo, not yet committed
- **Task #1** — Run `p-cto5-rank-ccr-models` to apply live CCR model selection (prereq: `/plugin reload tne-plugins`)

## Known Issues

- markdownlint-cli2 (v0.21.0 pinned in pre-commit) conflicts with prettier on some TNE-CONTEXT markdown files — loop resolved each session by running both to convergence before committing

## Upcoming

- Narrow GitHub Actions push triggers from `**` to `[main, master]` across bin-adjacent repos to conserve CI minutes
