## Task List

| #   | Task                                               | Status      | Notes                                                                                                    |
| --- | -------------------------------------------------- | ----------- | -------------------------------------------------------------------------------------------------------- |
| 1   | sys-optimize.sh PR #42                             | **Merged**  | Merged to main as commit b7513b4                                                                         |
| 2   | pomatez-signed-dmg                                 | pending     | Blocked on Apple Developer ID cert renewal                                                               |
| 3   | p-cpo4 ethos pyramid                               | in flight   | improve-p-cpo4-impl-pattern worktree has unpushed commit                                                 |
| 4   | End-to-end department creation orchestrator        | in flight   | Gap: p-cai-fleet6 scaffolds stubs only; no scaffold→fill→PR→sync skill                                   |
| 5   | OSS LLM loader decision                            | **Done**    | Verdict written: llama.cpp 9/10, Ollama 8/10, LM Studio 5/10 GUI-only                                    |
| 6   | install-tne.sh                                     | **Merged**  | Committed and pushed                                                                                     |
| 7   | install-claude.sh CCR provider updates             | **Merged**  | Committed and pushed                                                                                     |
| 8   | install-mise.sh                                    | **Merged**  | Committed and pushed                                                                                     |
| 9   | install-markdown.sh                                | **Merged**  | Committed and pushed                                                                                     |
| 10  | install-litellm.sh + ai-help.sh + litellm-start.sh | **Merged**  | PR #88 merged — op inject startup, LaunchAgent wired, model listing                                      |
| 11  | .gitignore                                         | **Merged**  | PR #88 — .worktree/ excluded                                                                             |
| 12  | Run p-cto5-rank-ccr-models                         | pending     | Refresh CCR model selection (prereq: /plugin reload)                                                     |
| 13  | Narrow GitHub Actions push triggers                | upcoming    | Change `**` → `[main, master]` across bin-adjacent repos                                                 |
| 14  | Fix: litellm-start.sh provider keys not injected   | blocker     | op inject only resolves LITELLM_MASTER_KEY; api-keys.yaml op:// refs unexpanded — 0/10 endpoints healthy |
| 15  | Fix: no litellm vars in .zshrc                     | blocker     | Audit install scripts for litellm env var exports to shell profiles                                      |
| 16  | objectskills-protect worktree                      | in flight   | feat/objectskills-branch-protection-20260608 — check/merge pending                                       |
| 17  | Fix: cai-umb-write.py not created                  | known issue | p-cai-mem2 falls back to direct Edit/Write tools                                                         |
| 18  | Fix: cto-dev21-stamp-skills.sh missing             | known issue | Per-skill hash stamping skipped during version bump                                                      |
| 19  | Fix: markdownlint-cli2 vs prettier loop            | known issue | Convergence required each session on TNE-CONTEXT files                                                   |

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

## Current Session (2026-05-26)

<!-- session: avg-cpu-fix:w17t0p0 -->

**Focus:** Mac 100% CPU diagnosis and fix

**Completed:**

- Diagnosed Mac CPU spike: com.avg.daemon at 178% + com.avg.Antivirus.EndpointSecurity at 82% triggered by new Pomatez.app install
- Found lib/include.avg.mk with make avg-add/avg-remove/avg-status/avg-sudoers targets (from prior session git log)
- Added -include $(INCLUDE_DIRS)/include.avg.mk to bin Makefile
- bin PR #35 merged (squash, admin)
- User ran make avg-sudoers + make avg-add — ~/ws now excluded from AVG real-time scanning
- Task #10 completed

**Blockers at session end:**

- None for this task

**Next session:** Merge bin PR #34, renew Apple cert, build signed DMG

## Current Session (2026-05-31)

<!-- session: 100-cpu-sys-optimize:ce7f084f -->

**Focus:** Mac 100% CPU diagnosis + sys-optimize consolidation

**Completed:**

- Diagnosed 100% CPU: corespotlightd (139%), iTerm2 (107%), AVG (53%), 6x Claude sessions
- Confirmed find /Users/rich PID 90852 was spawned by this session's investigation — not a hook
- Built lib/include.sys.mk — replaces include.avg.mk; adds Spotlight targets + combined sys-optimize/sys-restore/sys-status
- Built bin/sys-optimize.sh — bash wrapper mirroring avg-exclude.sh pattern, callable from CIO skills
- Wired install-ai.sh to call sys-optimize.sh optimize early in run
- Deleted lib/include.avg.mk (absorbed into include.sys.mk)

**Blockers at session end:**

- None — run make sys-sudoers once to set up NOPASSWD for avg + mdutil

**Next session:** Merge bin PR #34, renew Apple cert, build signed DMG

## Current Session (2026-06-01)

<!-- session: cai-load-context:a1b2c3d4 -->

**Focus:** Load TNE-CONTEXT from claude-mem observations

**Completed:**

- Pulled 42 claude-mem observations scoped to project=bin
- Classified observations: 24 home, 15 cross-repo to tne-plugins, 3 cross-repo to lib
- Updated activeContext.md Current Focus and added session block
- Updated progress.md In Flight section

**Blockers at session end:**

- None

**Next session:** Merge sys-optimize PR #42, continue p-cpo4 ethos pyramid implementation

<!-- delta merge @ 2026-06-01 23:51 UTC -->

- _(refactor | 2026-06-01)_ **Refactored cio32 to absorb cio28 as multi-operation hub**
  cio32-administer-machine expanded to operation-based routing with cio28-analyze-system-performance deprecated and merged

## Current Session (2026-06-08)

<!-- session: cai-load-context:EDBADE8F -->

**Focus:** PR #88 — litellm-start.sh via op inject + ai-help.sh; bin cleanup

**Completed:**

- PR #88 merged to tne-ai/bin: litellm-start.sh (op inject secret resolution), ai-help.sh (model listing), .gitignore (.worktree/), install-litellm.sh (LaunchAgent + portable $HOME paths)
- Fixed: litellm-start.sh log dir mkdir + op inject error surfacing (no 2>/dev/null)
- bin main branch cleaned up — reset to origin/main (was diverged with local UMB commits)
- p-cpo4 ethos pyramid worktree: branch gone (stale UMB entry), task dropped
- pomatez DMG task dropped (deferred indefinitely)

**Open Blockers:**

- None

**Next Steps:**

- objectskills-protect worktree still open (feat/objectskills-branch-protection-20260608)

## Current Session (2026-06-08)

<!-- session: cai-load-context:29DC2221 -->

**Focus:** Context load — PR #88 shipped; fixing litellm provider key injection

**Completed:**

- Pulled 7 claude-mem observations (all HOME, project=bin)
- Updated task list: tasks 10/11 → Merged (PR #88)
- Identified blocker: litellm-start.sh op inject does not expand api-keys.yaml provider secrets

**Open Blockers:**

- Task #14: litellm provider key injection fix
- Task #15: audit .zshrc for litellm env var exports

**Next Steps:**

1. Fix litellm-start.sh: op inject on api-keys.yaml before launch
2. Verify nothing writes litellm vars to .zshrc
3. Check objectskills-protect worktree

<!-- delta merge @ 2026-07-24 00:20 UTC -->

- _(refactor | 2026-07-14)_ **Refined iOS app removal script with DRY_RUN pattern**
  Renamed script to purge-ios-apps with conventional DRY_RUN parameter replacing --yes flag for safer defaults

<!-- delta merge @ 2026-10-13 07:35 UTC -->

- _(security_alert | 2026-10-06)_ **Dependabot PR #257: mkdocs-material 9.7.7 fixes DOM-based XSS vulnerability**
  Critical security update for mkdocs-material addressing XSS in search suggestions, all CI checks pass except auto-merge
- _(security_note | 2026-10-06)_ **GitHub Dependabot reports 11 vulnerabilities in bin repository**
  Default branch has 4 high, 6 moderate, and 1 low severity vulnerabilities requiring attention

## Current Session (2026-10-13)

<!-- session: claude-sonnet-5:DE976793 -->

Focus: Repo sync, PR merges, branch-protection gap fix, worktree/branch audit and cleanup.
Completed:

- Fixed required `security` status-check gap that forced admin-merge overrides (PR #261, merged).
- Audited all 15 worktrees: 7 deleted (fully merged), 5 deleted (superseded by later refactors), 1 landed as new PR #262 (merged), 1 closed as redundant PR #263 (superseded by #232 + #247), 1 left alone (umb/session-6d703a5f, session bookkeeping).
- Merged PR #260 (dependabot urllib3 bump) and PR #264 (TNE-CONTEXT UMB sync + uv.lock regen).
  Blockers: none outstanding.
  Next steps: none pending from this session; repo main is clean and in sync with origin.

## Current Session (2026-12-14)

<!-- session: oo-class-model:22f2b63b -->

**Focus:** Fleet OO model (factory → department → abstract → concrete → instance) for a darktable department; constructors optional.

**Completed:**

- Research cached in TNE-DATA: software-engineering/class-vs-factory-vs-instance-in-c-and-rust/overview
- Recommendation: Python/Smalltalk runtime-class model, optional slot 0, ABC-style abstractness
- Python demo written and run: scratchpad/fleet_oo_demo.py (abstract refusal, runtime class via slot 0, concrete without slot 0)

**Open:** constructor-optional edits to r-cai-fleet111 and p-cai-dept0 (need tne-plugins checkout path); verify hierarchy vs d-cai-ood1-object-classes; final slug p-cio-photo-darktable.

<!-- delta merge @ 2026-12-22 02:18 UTC -->

- _(overconfidence | 2026-12-22)_ **Stated darktable adapter naming and binding as settled fact**
  Assistant presented specific naming and binding conventions as definitive without checking the user's existing registry or catalog.
- _(overconfidence | 2026-12-22)_ **Claimed Law VI and Laws I/II violations without reading the rules**
  The assistant cited specific architecture laws and a registry format it admits it never read.
- _(overconfidence | 2026-12-22)_ **Asserted ServiceNow spoke count and browsing details without verified source**
  The reply states catalog facts as settled while its own note admits the page was only partly read.
- _(correction | 2026-12-22)_ **Assistant admitted bypassing the search pipeline and cache-write step**
  Assistant acknowledged running WebSearch inline instead of through the CKO pipeline and failing to cache results.
- _(overconfidence | 2026-12-22)_ **Assistant claimed search results were reliable despite not reading the pages**
  Assistant stated search-summary claims as findings while admitting it never fetched the primary pages to verify them.
- _(overconfidence | 2026-12-22)_ **Unverified claim that the CKO cache index was corrupt and the cache check missed**
  The reply states the index corruption and web-search unlock as settled fact, though the exchange shows no verification of either.
- _(overconfidence | 2026-12-21)_ **Scale claim stated as fact without checking the fleet**
  unverified_inference: Assistant asserted the scale and design claims while admitting it had not tested them.
- _(overconfidence | 2026-12-21)_ **Claimed patch was generated before merges and may not apply, but recommendation given without testing**
  The reply says the patch may no longer apply cleanly and was untested, yet still recommends deleting it after the planned PR.
- _(overconfidence | 2026-12-21)_ **Claimed contract and consumer facts without reading the rules or skills**
  The reply asserts specific ownership, consumer counts, and rule conflicts while admitting only light reading, and later items show it never verified the precedent.
- _(overconfidence | 2026-12-21)_ **Claimed no existing s-{dept} skills after a partial search**
  The assistant asserts no department-named s- skill exists, though the exchange shows only a limited look.
- _(overconfidence | 2026-12-21)_ **Claimed writes landed in specific paths without showing verification**
  The reply states exact write locations and a completed save as fact, but it only checked the writer's own output.
- _(commitment | 2026-12-21)_ **Redesign r-cto-dev to learn from classifier denials via liveInput and docs search**
  Assistant agreed to make the rule update itself from denial events and official docs instead of a hard-coded classifier model, and logged it as TaskList #10.
- _(overconfidence | 2026-12-21)_ **Asserted that the CCO naming rule and router text validate cco-photo without checking**
  The reply states the CCO router reserves the acronym and that cco-photo does not collide, while no lookup appears in the exchange.
- _(overconfidence | 2026-12-21)_ **Claimed classifier behavior stated as fact without verification**
  Assistant asserted the classifier reads only the last message, then admitted it hadn't verified this against docs.
- _(overconfidence | 2026-12-21)_ **Asserted the CMO org-chart fit as established fact**
  Confidently declared the CMO the right home and claimed real-world companies place photo editing there, without any shown check.
- _(overconfidence | 2026-12-21)_ **Gap between rule and actual branch naming asserted without verification**
  Assistant says allow rules probably don't cover pushes, a hedged claim, then says the gap is confirmed as a known issue.
- _(overconfidence | 2026-12-21)_ **Real-world gate result stated without having been run**
  Assistant claims the gate was "not run" yet recommends a path that depends on it, while stating department fit as settled.
- _(commitment | 2026-12-21)_ **Assistant defers the constructor run until user reloads plugins**
  The assistant states it cannot reload the session itself, asks the user to run two commands, and promises to start Task #13 afterward.
- _(insight | 2026-12-21)_ **SSH signing failures tied to 1Password app being inactive**
  User identified that the SSH failure usually occurs when the 1Password app is not running, and asked for a recovery step.
- _(overconfidence | 2026-12-21)_ **Plugin reload claim stated as fact without verification**
  Assistant asserted the installed plugin cache is stale and needs reload, without checking the cache contents.
- _(overconfidence | 2026-12-21)_ **Claimed force-with-lease pushes went through on approval, unverified**
  Assistant stated its earlier pushes likely relied on user approval, then flagged that it did not verify this.
- _(commitment | 2026-12-21)_ **Treat rebase BEHIND races as normal and retry with lease**
  User asked to codify rebase-first, lease-push retry as a principle alongside banning bare force in the r-cto-dev205 rule.
- _(overconfidence | 2026-12-21)_ **Claimed rule-based guards without showing verification**
  The assistant states rule behavior as settled fact in an exchange that shows no check of the rule files.
- _(overconfidence | 2026-12-21)_ **Claimed merge was clean and checks were fine despite a FAILURE run**
  The reply called the merge normal and the checks passing, while one required check showed FAILURE and was waved off.
- _(commitment | 2026-12-21)_ **Delete o-cio-photo slot and proceed with remaining followups**
  User authorized deleting the o-cio-photo slot; assistant committed to removing it if it appears during the cio-photo build.
- _(overconfidence | 2026-12-21)_ **Claimed force push only overwrites the PR branch without verifying**
  Assistant asserted the scope of the force push as fact without showing it checked the branch or remote state.
- _(overconfidence | 2026-12-21)_ **Asserted PR #6584 was BEHIND main without a fresh check**
  The reply states the branch is BEHIND main and gives the rebase fix, but the subagent report it relays never mentions a status check.
- _(overconfidence | 2026-12-21)_ **Claimed edit path compliance without shown verification**
  Assistant asserts the hook was never triggered and the Edit tool path was valid, but the exchange shows no check of the hook.

<!-- delta merge @ 2026-12-22 02:20 UTC -->

- _(insight | 2026-12-22)_ **User prioritizes OO class model as fleet-wide, above darktable work**
  User says the object-class model is how they think about objects overall and outranks the darktable scaffold.

## Current Session (2026-12-22)

<!-- session: bin:78767659 -->

**Focus**: t- to c- conversion (task 16) on top of the OO class model priority (tasks 5-7, goal task 15).
**Done**: mapping verified; design record in tne-plugins PR 6600 (open, unmerged); bin copy deleted.
**Blockers**: none. Waiting on review of PR 6600.
**Pending decisions**: whether to use p-cto-dev100-commit-push instead of plain git commit for the conversion PR.
**Next**: Part A of task 16 (10 moves and the c-cai-invr01 rewrite), then new c- skills, then consumers and deletes.

<!-- delta merge @ 2026-12-22 22:02 UTC -->

- _(overconfidence | 2026-12-22)_ **Stated cause of UMB split as fact while the delta-merge link was unverified**
  The reply asserts the 12-21 work was folded in automatically, then says the lines can't be matched and the reworded entries are unchecked.
- _(commitment | 2026-12-22)_ **Task #16 scoped to s- class only, others deferred**
  User narrowed Task #16 to the s- cross-department class; a- deferred to another owner, r- and c- stay department-focused.
- _(overconfidence | 2026-12-22)_ **Asserted 'cio-crm' lacks a doctor/manage slot without reading the bodies**
  Reply states CRM sub-department structure as fact after admitting it never read the CRM skill bodies.
- _(overconfidence | 2026-12-22)_ **Asserted that the 12-21 entries were absent from progress.md despite a failed check**
  The reply says 0 dated lines were found yet still asserts the entries' state without verifying it.
- _(overconfidence | 2026-12-22)_ **Claimed the four TNE-CONTEXT files are the uncommitted work without checking the session worktrees**
  Stated the commit scope as fact, then admitted it had not verified which worktree holds the latest entries.
- _(overconfidence | 2026-12-22)_ **Adapter governance claims stated as settled while the defaults overlap was unchecked**
  The reply asserts an enforced governance table, then admits the existing defaults rule was never checked.
- _(overconfidence | 2026-12-22)_ **Claimed the PR state and checks are normal without showing evidence**
  The reply asserts PR #6600's BLOCKED state is normal and hooks passed, yet the exchange shows no check results after the re-commit.
- _(overconfidence | 2026-12-22)_ **Adapter split claimed without reading most adapters**
  The assistant asserted which adapters need code after reading only two of them in full.
- _(overconfidence | 2026-12-22)_ **Asserted classifications and counts for unexamined adapters**
  The reply states skill mappings and counts for 20+ adapters while admitting it read only two of them in full.
- _(insight | 2026-12-22)_ **Design notes live in bin, implementation belongs in tne-plugins worktree**
  Assistant clarified that the conversion work targets sys/tne-plugins while working notes stay in bin/TNE-CONTEXT per standing directive.
- _(overconfidence | 2026-12-22)_ **Unverified counts and rule-change claims in design comparison**
  Claims about arch rule impacts and migration counts were stated as fact without any shown verification.
- _(insight | 2026-12-22)_ **Trade-off comparison of two adapter-definition designs for connectors**
  The assistant laid out per-adapter skills (A) versus a config-only gate (B) with concrete examples, pros, cons and risks.
- _(commitment | 2026-12-22)_ **Staged approval before bulk TNE refactor PR**
  Assistant proposed a three-part staged plan and paused for user review before starting Part A.
- _(overconfidence | 2026-12-22)_ **Asserted cio20 invocation path and d-cio71 availability as if known**
  The trace presents resolution steps as settled while the reply itself admits the invocation mechanism and d-cio71 state were never checked.
- _(overconfidence | 2026-12-22)_ **Rule-out verification claimed complete without shown checks**
  Assistant declared the verification complete with exact counts it never showed in this exchange.
- _(overconfidence | 2026-12-22)_ **Declared that the fix is a generic connection binding, without verifying the code**
  The reply labels its own proposal as the answer to the connection gap while admitting it has not read the adapter libs.
- _(commitment | 2026-12-22)_ **Narrowed open task to item 2 only**
  User agreed item 1 is resolved and item 3 is dropped, leaving only item 2 open under task #3.
- _(overconfidence | 2026-12-22)_ **Asserted that skill names and capabilities are the proposed design without reading most skills**
  Assistant admitted reading only two skills, yet presented the full adapter table and capability names as established.
- _(overconfidence | 2026-12-22)_ **Item 2 and 3 described as tracked in #16 while #3 recommended as complete**
  Assistant recommended marking #3 complete while two of its three items remain open, a contradictory stance.
- _(overconfidence | 2026-12-22)_ **Stated Law V and file contents as verified fact**
  Described specific rule text and line numbers as read, though the exchange shows only partial grep access.
- _(overconfidence | 2026-12-22)_ **Claimed Claude Code lacks WebFetch without checking**
  Asserted a fact about the session's available tools without any verification shown in the exchange.
- _(overconfidence | 2026-12-22)_ **Stated the c-cio-social-secu01-policy match as partial after reading only part of the file**
  Assigned a verification result for t-sec-cio-social-policy while admitting only the top of the c- file was read.
- _(overconfidence | 2026-12-22)_ **Asserted that t-\* skills contain no test code without showing the check**
  Claimed the t-\* folders hold only fixture YAML and that assertions live in scripts/tests, stated as settled fact.
- _(insight | 2026-12-22)_ **Harness-independent capability binding via a new harness provider kind**
  Proposes binding native tools like WebFetch through a capability layer so skills work across different coding harnesses.
- _(correction | 2026-12-22)_ **Dropped "collides with CKO search stack" objection after user pushback**
  Assistant accepted the user's point that search and fetch are common verbs, withdrew its collision claim, and kept the remaining open questions.
- _(overconfidence | 2026-12-22)_ **Mapping claims stated before verification**
  The assistant listed specific skill matches as settled while admitting they rest only on descriptions.
- _(overconfidence | 2026-12-22)_ **Claimed the "search" name fits the skills it was applied to**
  Assistant asserted `search` is the right category word, then listed collisions that undercut that claim without resolving them.
- _(overconfidence | 2026-12-22)_ **Fleet-wide invariant explanation for implements lists stated as fact**
  Assistant states the reason for the uniform lists as settled, though it says it did not trace every consumer.
- _(overconfidence | 2026-12-22)_ **Google Workspace auth claim stated as settled fact**
  Assistant asserted a single OAuth login covers all listed services, with no verification shown in this exchange.
- _(overconfidence | 2026-12-22)_ **Claimed Semcomp source_hash mismatch as stale without showing the hash comparison**
  Reply asserts the Semcomp hash is stale and recommends deletion, but the exchange shows no computation backing the comparison.
- _(overconfidence | 2026-12-22)_ **Merge verdict for s-gdrive stated before checking credentials**
  Assistant lays out a merge-or-keep rule for the Drive skill while admitting it has not checked the credential.
- _(overconfidence | 2026-12-22)_ **Claims about Microsoft Graph structure stated without verification**
  Assistant proposes a Microsoft Graph single-app design while admitting it is from memory and unresearched.
- _(overconfidence | 2026-12-22)_ **Caller counts stated as fact despite uninspected lib/ hits**
  The reply reports caller results definitively while admitting the lib/ hits and other-skill callers were never inspected.
- _(overconfidence | 2026-12-22)_ **Ownership and reasons for the 'DO NOT rename' rule stated without checking**
  Reply claims the taxonomy change needs edits to specific rules, though it admits it never read the skill bodies.
- _(overconfidence | 2026-12-22)_ **Hook and semcomp items asserted as superseded without checking main**
  Assistant calls two open issues "probably resolved" and "may not matter" while admitting it has not verified them against main.
- _(overconfidence | 2026-12-22)_ **Asserted that the unified API vendors don't cover local tools without evidence shown**
  Reply states as fact that vendors cover only CRM, HR and ticketing, a claim the exchange does not verify.
- _(insight | 2026-12-22)_ **YAGNI explained via build-when-needed analogy**
  The assistant explained YAGNI with a lamp analogy and applied it to the user's mail and photo tooling.
- _(overconfidence | 2026-12-22)_ **Vendor selection and escape-hatch claims stated without verification**
  The reply presents conclusions about MCP and vendor mechanisms as settled while its own source notes list key pages as unread.
- _(commitment | 2026-12-22)_ **Phased goal with guardrails for git pushes and auth failures**
  Assistant recorded a two-phase TaskList goal and carried explicit push and SSH-failure guardrails into it.
- _(overconfidence | 2026-12-22)_ **Asserting five "unblocked" fixes without checking current gate status**
  The reply declares five fixes unblocked and gate-free but shows no check of the current state.

<!-- delta merge @ 2026-12-22 22:05 UTC -->

- _(overconfidence | 2026-12-22)_ **Blanket claim that the Foundry connection stack is safe to rename without further checks**
  Assistant asserted renames break only specific named files, though it admitted it never found where blueprints are stored.
- _(overconfidence | 2026-12-22)_ **Claimed no uncommitted or foreign content reached the 12-22 worktree before diff review**
  Assistant asserted the appends were clean and confined, but then found the worktree had changed underneath it without reading the other added content.
