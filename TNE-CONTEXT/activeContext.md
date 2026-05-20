# Active Context

## Current Focus

Bin repo cleanup (2026-05-13). Four install scripts pending commit. AI stack stable: LiteLLM persistent across sessions (stop hook removed 2026-05-11), `lms-sync` target added, `lms/vendor/model` naming codified, `LOCAL_MODEL` lms- prefix fixed. CCR excluded from `make ai-local` as of 2026-05-11. p-cai-mem2 now documents concurrent-safe UMB writes (script absent from repo; fallback active).

## Open Blockers

- `install-tne.sh` (A), `install-claude.sh` (M), `install-mise.sh` (M), `install-markdown.sh` (M) — staged/unstaged in bin repo, not yet committed

## Active Decisions

- `[[ -o interactive ]]` guard prevents OMZ 1password plugin side effects in non-interactive shells
- LiteLLM stop hook removed — proxy is now persistent across Claude Code sessions (shared by concurrent sessions)
- CCR excluded from `make ai-local` — use `make ccr` or `make ai` for full stack
- LMStudio models registered in litellm using `lms/vendor/model` naming (collision-safe, mirrors lms ls output); `make lms-sync` automates registration
- `session_start_cio_services.sh` hook timeout set to 60s for uv run cold-starts
- Standalone stamp after `cto-dev11` squash-merge is unnecessary — pre-commit hook stamps automatically

## Next Steps

1. Commit pending bin repo files: `install-tne.sh` (A), `install-claude.sh` (M), `install-mise.sh` (M), `install-markdown.sh` (M)
2. Check PR #21 (tne-ai/bin) and PR #1825 (tne-plugins) status — merge if still open
3. Run `p-cto5-rank-ccr-models` to refresh CCR model selection (requires `/plugin reload tne-plugins`)
4. Verify MLflow auto-starts on next session (port 5001)
5. Run `make lms-sync` after any LMStudio model changes to keep litellm config current

## Patterns Noticed

- `session_start_cio_services.sh` uses `nohup uv run` for Python services — cold-start (venv resolution) easily exceeds 10s; 60s is the safe floor
- SessionStart hook timeout applies to the entire script, not per-service; all services share the budget
- `config.local.yaml` (navigator local state) must never be git-tracked — causes pre-commit stash loops if tracked
- `app` repo has branch protection on `main` — merges require PR + approval; use `tne-ops` account for admin merges
- Python ASGI/WSGI servers (LiteLLM, MLflow, ktap) need `setsid` double-fork pattern — `nohup` alone is insufficient for detachment
- `prisma db push` while LiteLLM is running kills the service — shared PostgreSQL database interference; run migrations only before or after server
- LMStudio models use `lms/vendor/model` format in litellm; `make lms-sync` syncs all installed models automatically

## Current Session (2026-05-13)

<!-- session: make-local -->

**Focus**: `make local` — bin repo cleanup. Loading context, reviewing pending install script commits (install-tne.sh, install-claude.sh, install-mise.sh, install-markdown.sh). Session named "make local".

## Current Session (2026-05-19)

<!-- session: unnamed:79200486 -->

**Focus**: Exploratory — OSS LLM loader evaluation (llama.cpp/Ollama/LM Studio) for Apple Silicon + KV caching. Fleet skill prefix orientation (p-, d-, u-, w-, r-, e-). Context loaded via p-cai-mem2.

<!-- p-cpo4 feature ideas (preserved from prior session) -->

Key ideas to incorporate into p-cpo4 ethos pyramid feature before shipping:

1. **Bidirectional delta propagation** — changes don't only flow top-down. A delta at Tier 2 (specific rule) can propagate _up_ to generalize a Tier 1 principle, then _back down_ to all sibling rules.

2. **LiveInput** — real-world external signals (OS bugs, library API changes, new Claude model behaviors) can update Tier 0/1 principles directly, not just via human edit.

3. **evalPyramid for ethics/ethos** — equivalent of the skill evalPyramid but for evaluating r-\* ethos rules themselves.

4. **Self-organizing** — pyramid reorganizes tier assignments dynamically based on usage frequency, delta propagation patterns, and live inputs.

5. **w-dream-reorg watchdog** — scheduled w-\* watchdog that reads all r-\* ethos files, proposes pyramid reorganization, writes proposals to TNE-CONTEXT for human review.

6. **USP** — this is highly unique: a self-organizing, self-evaluating, bidirectionally-propagating governance system.
