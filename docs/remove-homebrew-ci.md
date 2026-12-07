# remove-homebrew-ci.sh

Takes Homebrew out of one repo's GitHub Actions workflows
(`r-cai-arch184-no-homebrew-in-gha`). The same edit applies to every repo in the
fleet, so it is a script, not hand edits (`r-cto-dev192-automation-first`).

## Usage

```bash
bin/remove-homebrew-ci.sh -C ../sys        # dry run: prints the diff, changes nothing
bin/remove-homebrew-ci.sh -y -C ../sys     # apply
for r in app/app-*; do bin/remove-homebrew-ci.sh -y -C "$r"; done
```

| Flag        | Meaning                                 |
| ----------- | --------------------------------------- |
| `-h`        | help                                    |
| `-d`        | toggle debug (`set -x`)                 |
| `-v`        | toggle verbose                          |
| `-y`        | apply the change (default is a dry run) |
| `-C <repo>` | repo path (default: current directory)  |

| Env                | Default                                   | Meaning                          |
| ------------------ | ----------------------------------------- | -------------------------------- |
| `HADOLINT_VERSION` | `v2.14.0`                                 | hadolint release to download     |
| `HADOLINT_SHA256`  | sha256 of the v2.14.0 linux-x86_64 binary | checked with `sha256sum -c`      |
| `WORKFLOW_PATH`    | every `.github/workflows/*.y*ml`          | limit the change to one workflow |

The script is idempotent: a clean repo reports "up to date".

## What it changes

1. `Homebrew/actions/setup-homebrew` steps are dropped.
2. `tecolicom/actions-use-homebrew-tools` and `brew install hadolint` become one
   pinned, sha256-verified hadolint release download.
3. `shellcheck --version && brew install shellcheck && shellcheck --version`
   becomes `shellcheck --version` (shellcheck is preinstalled on the runner).
4. Commented-out `brew install` lines and their `Install hadolint|shellcheck` names are removed.

Any other `brew` use is warned about and left alone. A workflow with
`runs-on: macos*` is skipped with a warning.

## Architecture

```text
plan       per workflow, a perl transform works on whole steps ("- " line plus body)
validate   ruby parses every changed YAML; failure aborts before any write
report     print "repo / hadolint / mode" and a unified diff per changed file
apply      -y only: copy results over the originals, print "wrote <file>"
```

Nothing is written until every changed YAML has validated.

## Rollout plan

Run on mktg, user, bd, sys (lint and `workflow.full.gha.yaml`), app, `app/app-*`,
demo, res and ip. lib is done (PR #167). Each repo gets its own branch and PR.
