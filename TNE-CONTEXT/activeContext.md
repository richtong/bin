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

<!-- migrated from native memory @ 2026-05-10 21:01 UTC — Ethos Pyramid — p-cpo4 feature ideas -->

Key ideas to incorporate into p-cpo4 ethos pyramid feature before shipping:

1. **Bidirectional delta propagation** — changes don't only flow top-down. A delta at Tier 2 (specific rule) can propagate _up_ to generalize a Tier 1 principle, then _back down_ to all sibling rules. Analogous to delta-prop in reactive state systems. Example: OS bug discovered → updates a Tier 2 hook rule → propagates up to Tier 1 coding convention → flows back down to all Tier 2 rules that reference that convention.

2. **LiveInput** — real-world external signals (OS bugs, library API changes, new Claude model behaviors, new Claude Code features) can update Tier 0/1 principles directly, not just via human edit. A LiveInput listener detects changes and injects them into the pyramid.

3. **evalPyramid for ethics/ethos** — equivalent of the skill evalPyramid but for evaluating r-\* ethos rules themselves: Are they correct? Internally consistent? Stale? Conflicting with peers? Currently eval pyramid only covers skills.

4. **Self-organizing** — pyramid reorganizes tier assignments dynamically based on usage frequency, delta propagation patterns, and live inputs. Rules that get referenced often bubble up; rules that become stale sink or get merged.

5. **w-dream-reorg watchdog** — a scheduled w-\* watchdog that:
   - Reads all r-\* ethos files
   - Reads proposed changes (from LiveInput, from session observations)
   - Proposes pyramid reorganization (tier reassignments, merges, splits, new rules)
   - Writes proposals to TNE-CONTEXT for human review
   - Runs periodically like a "dream state" — system consolidates while idle

6. **USP** — this is highly unique: a self-organizing, self-evaluating, bidirectionally-propagating governance system. No equivalent in known LLM tooling.

**How:** Feed all of these into p-cpo4 as new inputs/phases before shipping. The w-dream-reorg is a separate w-\* skill to create alongside.

<!-- delta merge @ 2026-05-10 21:12 UTC -->

- _(refactor | 2026-05-10)_ **Renamed %.kill target to %.stop in include.ai.mk to match graceful-shutdown semantics**
  Pattern rule now correctly named %.stop for SIGTERM-then-SIGKILL graceful shutdown, reserving kill for force-only operation
- _(refactor | 2026-05-10)_ **Renamed ai-kill and ai-local-kill targets to ai-stop and ai-local-stop**
  User-facing Makefile targets now use correct stop terminology for graceful sidecar shutdown operations
- _(refactor | 2026-05-10)_ **Consolidated server startup macros with default-first naming convention**
  Renamed start_server_nohup to start_server as the default, establishing a pattern hierarchy where native binaries use the simple pattern first.
- _(refactor | 2026-05-10)_ **Committed hook file rename from snake_case to kebab-case**
  Created commit renaming CIO hooks to kebab-case with ethos updates enforcing naming convention
- _(refactor | 2026-05-10)_ **Renaming CIO hooks from snake_case to kebab-case**
  Created worktree and copied CIO service hooks to kebab-case filenames for naming convention consistency
- _(refactor | 2026-05-10)_ **Simplified start_server to nohup with stdin redirect based on proven pattern from earlier testing**
  Removed setsid and disown in favor of minimal nohup + stdin redirect pattern that successfully kept LiteLLM alive in observation #27783

<!-- delta merge @ 2026-05-11 17:10 UTC -->

- _(refactor | 2026-05-10)_ **Removed tne-ai/data submodule from src repo**
  Deinitialized data submodule, removed git tracking, and cleaned .gitmodules for standalone ~/ws/data migration
- _(refactor | 2026-05-10)_ **Skill renamed to resolve numbering conflict**
  r-cto-dev109-source-of-truth renamed to r-cto-dev111-source-of-truth in improve-r-cto-dev108-os-process worktree

<!-- delta merge @ 2026-05-12 10:12 UTC -->

- _(security_note | 2026-05-11)_ **CCR config added to chezmoi with environment variable references**
  Claude Code Router configuration now version-controlled via chezmoi with API keys externalized to environment variables
