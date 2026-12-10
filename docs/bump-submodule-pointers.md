# bump-submodule-pointers.sh

Moves drifted submodule pointers in an umbrella repo to each submodule's
`origin/main`. The same edit applies across the fleet, so it is a script, not
hand edits (`r-cto-dev192-automation-first`).

## Usage

```bash
bin/bump-submodule-pointers.sh -C ~/ws/git/src      # dry run: prints drift and commit log
bin/bump-submodule-pointers.sh -y -C ~/ws/git/src   # push a bump branch, open one PR
```

| Flag        | Meaning                                         |
| ----------- | ----------------------------------------------- |
| `-h`        | help                                            |
| `-y`        | apply (default is a dry run)                    |
| `-C <repo>` | umbrella repo path (default: current directory) |

## Behaviour

- Fetches every submodule's origin default branch and compares it with the pointer
  its parent records.
- Handles the chain depth first (leaf, then parent, then umbrella). A leaf-only
  change also bumps every parent above it.
- Apply mode never touches your checkout. The umbrella commit is made in a
  temporary worktree off `origin/main`; nested repos get a plumbing commit pushed
  to a bump branch.
- Opens PRs and never merges. Merge with `cto-dev11-merge-pr.sh`, nested repos
  first. No AI attribution in commits or PRs.
- Idempotent: the branch name derives from the target commits, so a re-run for the
  same drift finds the pushed branch and stops. Two dry runs print the same report.
- Not initialised submodules and failed fetches are warned about and skipped.

## Reuse (r-cto-dev174)

`git-submodule.sh pull` updates checkouts. This script works from a detached
worktree off `main`, so it fetches directly instead.

## Not in this script

The `p-` wrapper (last step of #82 Dependabot triage) and the weekly dry-run drift
report live in `tne-plugins`, as separate PRs.
