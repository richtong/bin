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

## [2026-05-10] — setsid over nohup for session-persistent sidecars

**Decision**: Use `setsid bash -c "cmd </dev/null >>log 2>&1" &>/dev/null &` for LiteLLM in session hook, not `nohup`
**Context**: Claude Code sends SIGTERM to child processes when a bash tool call exits; LiteLLM was dying on every tool call. `nohup` only protects against SIGHUP (terminal disconnect), not SIGTERM from parent process group
**Rationale**: `setsid` creates a new process session detached from the parent's process group — survives both session-end and tool-call exit
**Alternatives rejected**: `nohup` (wrong signal), `disown` (only disowns from shell job table, still in same process group)
**Implications**: All session-persistent sidecars in hooks should use `setsid`, not `nohup`

## [2026-05-10] — Hook .sh files use kebab-case, not snake_case

**Decision**: All hook files (`.sh` and `.py`) use kebab-case filenames — enforced by r-cai-fleet98 Principle I
**Context**: Two hook files were named with underscores (`session_start_cio_services.sh`) violating the hook naming formula
**Rationale**: The Principle I formula (`<event>-<cxo>-<description>.<ext>`) is all-kebab; `.py` hook files are not importable modules so snake_case is never required
**Alternatives rejected**: snake_case for `.sh` (violates Principle I), snake_case for `.py` hooks (they're hooks not modules)
**Implications**: Any new hook file must use hyphens throughout regardless of extension; r-cai-fleet98 Principle I is the enforcement gate

<!-- delta merge @ 2026-04-25 11:14 UTC -->

- _(decision | 2026-04-18)_ **CCR Arena Profiles Feature Design**
  Designed p-cto6-arena-ccr-models skill and p-cto5 improvements to add live testing and profile switching.
- _(decision | 2026-04-17)_ **Resolved rebase conflicts by accepting main branch versions**
  Used checkout --theirs strategy to accept upstream changes for documentation and plugin config files

<!-- delta merge @ 2026-05-10 21:12 UTC -->

- _(decision | 2026-05-10)_ **Multi-tier evaluation framework with philosophical grounding**
  Defined four conceptual levels (ethics, ethos, prothesis, praxis) with tailored evaluation pyramids and council tiers
- _(decision | 2026-05-10)_ **Canonical service lifecycle terminology aligned with systemd and launchd standards**
  Service lifecycle now uses standard Unix terms: load, start, stop, unload with kill as emergency-only last resort
- _(decision | 2026-05-10)_ **Ethos Pyramid Feature Specification Documented**
  Comprehensive design for self-organizing, bidirectionally-propagating governance system captured for p-cpo4 implementation
- _(decision | 2026-05-10)_ **Ethos Pyramid Reorganization and Dynamic Evaluation System**
  Design for bidirectional ethos propagation, eval pyramid for ethics/ethos, and self-organizing watchdog integration

<!-- delta merge @ 2026-05-10 21:25 UTC -->

- _(decision | 2026-05-10)_ **Four-tier knowledge hierarchy architecture defined**
  Data organized across in-memory cache, file-based storage, knowledge graphs/databases, and knowledge tapestry with increasing generality.

<!-- delta merge @ 2026-05-11 17:10 UTC -->

- _(decision | 2026-05-10)_ **Canonical LiteLLM launcher to fix port 4000 race condition**
  Created architectural plan for shared start-litellm.sh script to eliminate duplicate launch logic

<!-- delta merge @ 2026-05-12 10:12 UTC -->

- _(decision | 2026-05-11)_ **Decided lms/vendor/model naming convention for LMStudio models in litellm**
  Established namespace-safe naming scheme using directory hierarchy to prevent cloud model collisions
- _(decision | 2026-05-11)_ **LiteLLM stop hook intentionally removed to make it persistent across sessions**
  stop-cai-litellm.sh removed from dispatcher because killing litellm on session close broke shared proxy for concurrent sessions

<!-- delta merge @ 2026-05-21 02:45 UTC -->

- _(decision | 2026-05-11)_ **Decided lms/vendor/model naming convention for LMStudio models in litellm**
  Established namespace-safe naming scheme using directory hierarchy to prevent cloud model collisions
- _(decision | 2026-05-11)_ **LiteLLM stop hook intentionally removed to make it persistent across sessions**
  stop-cai-litellm.sh removed from dispatcher because killing litellm on session close broke shared proxy for concurrent sessions
- _(decision | 2026-05-10)_ **Canonical LiteLLM launcher to fix port 4000 race condition**
  Created architectural plan for shared start-litellm.sh script to eliminate duplicate launch logic

## [2026-05-21] — cliproxyapi default port is 8317 not 8080

**Decision**: Set CLIPROXYAPI_PORT=8317 in include.ai.mk
**Context**: ai-warn-bridges checked :8080 but cliproxyapi binds :8317 per /opt/homebrew/etc/cliproxyapi.conf
**Rationale**: Port must match the config file default; checking wrong port caused false "bridge down" on every make ai run
**Alternatives rejected**: Changing cliproxyapi.conf to 8080 — would break existing running instances
**Implications**: Any litellm config referencing cliproxyapi must use port 8317

## [2026-05-21] — claude-code-proxy kimi bridge start command

**Decision**: Use `PORT=$(KIMI_CLAUDE_PROXY_PORT) claude-code-proxy serve` not `claude-code-proxy kimi start`
**Context**: `kimi start` is not a valid subcommand — displays help and exits without binding a port
**Rationale**: `serve` is the only run command; port injected via PORT env var
**Alternatives rejected**: --port flag — not supported by claude-code-proxy serve
**Implications**: Any script starting the kimi bridge must use `PORT=3457 claude-code-proxy serve`

## [2026-05-21] — make ai-run depends on make ai

**Decision**: Added `ai-run: ai` as a Make dependency
**Context**: Users had to run make ai separately before make ai-run; easy to forget
**Rationale**: make is idempotent for already-running services; safe to call ai every time
**Alternatives rejected**: Checking port health inline in ai-run — less clean than make dependency graph
**Implications**: make ai-run is now the single entry point; make ai-auth still manual (interactive OAuth)

<!-- delta merge @ 2026-06-01 17:57 UTC -->

- _(decision | 2026-06-01)_ **cio-host Sub-Department Created for Compass Host Machine Management**
  OS-agnostic department established to manage local machine running Compass, separate from general p-cio cloud/IT functions.
- _(decision | 2026-06-01)_ **Created cio-host sub-department for OS-agnostic Compass host machine management**
  New sub-department separates local machine administration from general IT/cloud operations
- _(decision | 2026-06-01)_ **Spotlight indexing enabled by default, disabled only on demand for heavy workloads**
  AVG exclusion handles primary CPU drain; Spotlight only disabled explicitly for batch training or large builds

<!-- delta merge @ 2026-06-01 23:51 UTC -->

- _(decision | 2026-06-01)_ **CIO host machine skills consolidation planned**
  Planning to merge multiple CIO skills affecting host machine into single parameterized skill with fix script

## [2026-06-08] — Remove hardcoded GITHUB_TOKEN from shell configs and install scripts

**Decision**: Remove embedded GITHUB_TOKEN from ~/.bash_profile, ~/.zshrc, ~/ws/git/src/.envrc, and install-1password.sh
**Context**: Token was hardcoded in shell initialization files and version-controlled install scripts — a credential leak risk
**Rationale**: Credentials must be sourced from runtime resolution (1Password op://, gh auth, or env injection) not embedded in plaintext config files
**Alternatives rejected**: Keeping token in .envrc with restricted git (env file still visible; .envrc often committed)
**Implications**: Any credential needed at runtime must use `op run`, `gh auth token`, or explicit env injection — never hardcoded in shell profiles or install scripts

<!-- delta merge @ 2026-07-24 00:20 UTC -->

- _(decision | 2026-07-14)_ **Automation Preference Order Rule**
  Established r-cto-dev170 rule prioritizing CLI over API over MDM over UI-scripting for host automation.
- _(decision | 2026-07-13)_ **p-cio skill creation approach decided**
  Confirmed that new skill should be created as p-cio skill in tne-plugins using p-cai tool

## [2026-10-13] — Make 'security' required check always post

**Decision**: Removed the `paths:` filter on claude-security.yml's pull_request trigger; job always runs and internally gates the expensive Claude Security Analysis step behind a file-detection check.
**Context**: The required 'security' branch-protection check never posted for PRs not touching .sh/secret/credential/.env/install-1password files, permanently blocking merge without --admin (forced override on PR #257).
**Rationale**: Required checks must be postable on every PR; gating the expensive work internally preserves the cost-saving intent of the original paths filter without breaking branch protection.
**Alternatives rejected**: Removing 'security' from required checks (weakens protection); keeping paths filter and always admin-merging (tech debt, violates r-cai-fleet120-no-tech-debt).
**Implications**: Any future required check in this repo must avoid paths:/paths-ignore: filters on its trigger; gate expensive work inside the job instead.

- _(change | 2026-11-30)_ **Replace Proton with Nord suite in `install-vpn.sh`**
  **Rationale**: User directive to standardize on NordVPN/NordLocker/NordPass. Nord is now the default; Proton kept behind `-p` with a deprecation warning rather than deleted.
  **Alternatives rejected**: Deleting Proton code outright (loses easy rollback).
  **Implications**: `-n` flag removed; callers passing `-n` get "no flag". NordLocker has no Linux client; `nordpass` snap on Linux unverified.

## [2026-12-07] — Consolidate git-submodule-\*.sh into one verb-dispatch script

**Decision**: Replace 18 `git-submodule-*.sh` files (8 symlink aliases) with `git-submodule.sh <verb>`; remove old names with no shims.
**Context**: Overlapping scripts and aliases made it unclear which does a full submodule update; boilerplate duplicated across files.
**Rationale**: One entry point, one flag convention, one place to fix bugs; aliases were pure duplication.
**Alternatives rejected**: Keep aliases as shims (user wants them gone); keep 10 separate scripts (still ambiguous); merge `reset` into `fix` (destructive vs non-destructive).
**Implications**: External callers of old names break (parent `Makefile` line 35 needs `git-submodule.sh pull -v`).

## [2026-12-09] — install-sound.sh: SystemEQ (denzam tap) replaces eqMac

**Decision**: Install SystemEQ from tap `denzam/systemeq`; add BlackHole 2ch only when macOS < 14.4.
**Context**: User wants free OSS EQ; said BlackHole unnecessary on macOS 26+.
**Rationale**: Upstream README verified via GitHub: native Process Tap on 14.4+, BlackHole required on 13-14.3.
**Alternatives rejected**: Keep eqMac (user directive); gate at 26 (would needlessly install a driver on 14.4-25).
**Implications**: Third-party tap needs `brew trust` (Homebrew 6); CISO tap review pending. See cpo/cpo10-systemeq-feature-brief.md

## [2026-12-20] — Hand-translate READMEs; keep Veracrypt scripts unused

**Decision**: Hand-translate README to ES/JP/ZH/HI from English `README.md` for now; keep `secrets-*` and `veracrypt-*` scripts but do not use them; drop the zsh-branch `AGENTS.md` rule.
**Context**: Veracrypt deprecated in favor of 1Password; READMEs needed translations; the short `AGENTS.md` replaced the long `r-bin-workflow-source` rule.
**Rationale**: Hand translation avoids depending on a doc-gen translator until p-cpo/p-cto are fixed; keeping scripts avoids breaking existing users.
**Alternatives rejected**: nord-rosetta/automated translation (not needed now); deleting the scripts (user wants them kept).
**Implications**: Doc-gen README translation step deferred until p-cpo and p-cto are fixed.
