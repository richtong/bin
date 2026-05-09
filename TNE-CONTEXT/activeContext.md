# Active Context

## Current Focus

SessionStart service health. KTAP timeout fix shipped (PR #1809, 2026-05-09): `session_start_cio_services.sh` timeout increased 10→60s so `uv run ktap serve` cold-start completes before hook is killed. MLflow auto-start gap remains open.

## Open Blockers

- MLflow does **not** auto-start — `session_start_cio_services.sh` starts it via `nohup mlflow server`, but the process may not survive if timeout was also the issue; verify on next session start
- PR #1806 (CCR URL trailing slash fix in `_session_start_cai_session_init.py`) — status unknown; check if merged

## Active Decisions

- `session_start_cio_services.sh` hook timeout set to 60s (up from 10s) to allow uv run cold-starts for all services

## Next Steps

1. Verify ktap auto-starts cleanly on next session open
2. Check PR #1806 status — merge if still open
3. Verify MLflow auto-starts on next session (port 5001); if not, investigate whether same timeout issue applies
4. Commit pending bin repo files: `install-tne.sh` (A), `install-claude.sh` (M), `install-mise.sh` (M), `install-markdown.sh` (M)
5. Run `p-cto5-rank-ccr-models` to refresh CCR model selection (requires plugin cache reload first)

## Patterns Noticed

- `session_start_cio_services.sh` uses `nohup uv run` for Python services — cold-start (venv resolution) easily exceeds 10s; 60s is the safe floor
- SessionStart hook timeout applies to the entire script, not per-service; all services share the budget
- `config.local.yaml` (navigator local state) must never be git-tracked — causes pre-commit stash loops if tracked
- `app` repo has branch protection on `main` — merges require PR + approval; use `tne-ops` account for admin merges
