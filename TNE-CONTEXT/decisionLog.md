# Decision Log

## [2026-04-06] — Use config_upsert_json/config_edit_json helpers in all install scripts

**Decision**: Replace heredoc JSON overwrites with `config_upsert_json` (add-if-absent) and `config_edit_json` (merge-edit) from lib-config.sh
**Context**: Install scripts were overwriting user-edited config files on re-run
**Rationale**: Idempotent upsert pattern preserves user customisations; keyed by `.name` or path
**Alternatives rejected**: Heredoc overwrite (destructive), jq inline (verbose, not reusable)
**Implications**: All future install-\*.sh additions must use these helpers, never raw jq overwrites

## [2026-04-15] — Blacksmith as default CI runner for private repos

**Decision**: Set `RUNNER_LABEL=blacksmith-4vcpu-ubuntu-2404` at org level; use conditional `runs-on` pattern in workflows
**Context**: GitHub-hosted runners for private repos consume paid minutes; Blacksmith offers 3000 free min/month at 2x speed
**Rationale**: Cost + speed win for private repos; public repos continue using free `ubuntu-latest`
**Alternatives rejected**: Universal Blacksmith (would cost for public repos), manual per-repo override (not maintainable)
**Implications**: New workflows should use the 3-way conditional runs-on pattern; `install-git-tools.sh` sets org variable

## [2026-04-17] (retrospective) — p-cai-ccr-rank-models reassigned to p-cto5 namespace

**Decision**: Renamed skill from `p-cai-ccr-rank-models` (no number, wrong namespace) to `p-cto5-rank-ccr-models`
**Context**: Skill was hand-written outside p-cai1 pipeline, bypassing naming validation; CCR model ranking is a CTO/infrastructure decision, not a plugin-editing concern
**Rationale**: r-cai96 requires a number (N1 mandatory fail without one); `p-cto` is the correct domain for technical stack decisions
**Alternatives rejected**: `p-cai` namespace (wrong domain), no rename (would fail all evaluators)
**Implications**: CTO-domain skills (ccr, infra, stack decisions) use `p-cto` prefix; next available is `p-cto6`

## [2026-04-18] — config.local.yaml moved to .gitignore

**Decision**: Add `config.local.yaml` to `.gitignore` and untrack from git in tne-plugins
**Context**: Navigator auto-updates this file every session (intro_count, last_session), making it perpetually dirty; pre-commit was stashing it before running bats, causing exit 2 failures after 19+ stash accumulations
**Rationale**: Local session state should never be git-tracked; `.nav-cache.json` was already gitignored, `config.local.yaml` should follow the same pattern
**Alternatives rejected**: Committing the file on each session (noise in history), adding pre-commit exception (masks root cause)
**Implications**: Any new auto-managed local state files (session caches, last-seen markers) must be added to .gitignore before first commit

<!-- delta merge @ 2026-04-25 11:14 UTC -->

- _(decision | 2026-04-18)_ **CCR Arena Profiles Feature Design**
  Designed p-cto6-arena-ccr-models skill and p-cto5 improvements to add live testing and profile switching.
- _(decision | 2026-04-17)_ **Resolved rebase conflicts by accepting main branch versions**
  Used checkout --theirs strategy to accept upstream changes for documentation and plugin config files
