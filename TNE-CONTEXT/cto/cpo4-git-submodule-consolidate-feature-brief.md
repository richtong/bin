# Feature Brief: consolidate git-submodule-\*.sh into git-submodule.sh

- Route: p-cpo1-route → p-cpo4-add-feature (CONTEXT=internal, DEPTH=lite). Executed inline (Temporal engine down, user directive 2026-12-07).
- Date: 2026-12-07

## Problem

18 `git-submodule-*.sh` files, but only 10 distinct scripts: 8 were symlink aliases kept for
old names. Several verbs overlapped (`pull`/`update`/`checkout-default`/`switch-default` all
set submodules to default-branch latest; `track`/`set-branch` identical). Each script repeated
~60 lines of getopts boilerplate. Users could not tell which one does a "full update".

## Design

One script, `git-submodule.sh <verb>` (default verb `pull`). Each legacy body became a
`cmd_<verb>` function, run in a subshell so `exit` and variables stay isolated.

| Verb    | Absorbs                                                             |
| ------- | ------------------------------------------------------------------- |
| pull    | pull, update, checkout-default, switch-default (`-S` = switch only) |
| track   | track, set-branch                                                   |
| push    | sync, commit-push                                                   |
| fix     | doctor, detect-and-fix                                              |
| reset   | reset, clean-all                                                    |
| install | bootstrap, install-lib                                              |
| hooks   | pre-commit                                                          |
| add     | fork-init, upstream-install                                         |
| rm      | rm                                                                  |

Internal calls (`push` → `fix`/`track`/`pull -R`; `add` → `track`/`pull -S`/`pull`) use
`"$SELF" <verb>`.

## Decisions

- Removed all 8 symlink aliases and all old names with **no shims** (user directive).
- `reset` stays a separate verb from `fix`: it is destructive (`reset --hard`, `clean -xfd`),
  `fix` is not. Its help text previously said "Delete a submodule" (copy-paste error); corrected.
- `hooks` stays separate from `install`: different input (`-o org`, `.gitmodules` discovery).
- Tests renamed `git-submodule-fix.bats`, `git-submodule-hooks.bats` to match the verbs.

## Out of scope / follow-ups

- The parent `src` repo `Makefile` (line 35) still calls `bin/git-submodule-pull.sh -v`;
  change to `./git-submodule.sh pull -v` in the same bump as this PR.
- `lib/TNE-CONTEXT` docs mention old names (historical).
- Further merging of `track` into `pull`, and de-duplicating the per-verb getopts boilerplate.
