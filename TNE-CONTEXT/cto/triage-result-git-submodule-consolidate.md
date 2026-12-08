# Triage Result — git-submodule-consolidate

| Field          | Value                                                                                  |
| -------------- | -------------------------------------------------------------------------------------- |
| Issue          | Consolidate 18 `git-submodule-*.sh` (8 symlink aliases) into `git-submodule.sh <verb>` |
| Classification | feature-internal                                                                       |
| Severity       | Medium                                                                                 |
| Routing        | p-cpo4-add-feature CONTEXT=internal DEPTH=lite                                         |
| Confidence     | Medium                                                                                 |

## Rationale

Infrastructure change to the repo's own tooling, so market demand is assumed and
feasibility is the gate. It adds a new public entry point and flag (`pull -S`) and
removes the old names with no shims, a breaking interface change, so it is not
`improvement` (which requires no new capability and no spec change).

## Ambiguities

Could be read as `improvement` (a refactor with unchanged behaviour). Classified as
a feature because the CLI surface changes and callers break (parent `Makefile` line 35).

## Execution note

p-cpo1-route classification run inline after the fact (Temporal down, user directive
2026-12-07). The implementation preceded this triage; `p-cpo4-add-feature` was not run
(its OOD invoke ACL requires the process runner / `TNE_INLINE_P_SKILL=1`). The feature
brief is `cpo4-git-submodule-consolidate-feature-brief.md`.
