# migrate-python-pin.sh

Moves one repo to the Python 3.13-only standard (`r-cto-dev195-tool-versions`).
The same edit applies to every repo in the fleet, so it is a script, not hand
edits (`r-cto-dev192-automation-first`).

## Usage

```bash
bin/migrate-python-pin.sh -C ../demo        # dry run: prints the diff, changes nothing
bin/migrate-python-pin.sh -y -C ../demo     # apply
for r in app/app-*; do bin/migrate-python-pin.sh -y -C "$r"; done
```

| Flag        | Meaning                                 |
| ----------- | --------------------------------------- |
| `-h`        | help                                    |
| `-d`        | toggle debug (`set -x`)                 |
| `-v`        | toggle verbose                          |
| `-y`        | apply the change (default is a dry run) |
| `-C <repo>` | repo path (default: current directory)  |

| Env              | Default                                | Meaning                                              |
| ---------------- | -------------------------------------- | ---------------------------------------------------- |
| `PYTHON_VERSION` | `3.13`                                 | version written to `.tool-versions` and `python3.13` |
| `WORKFLOW_PATH`  | `.github/workflows/lint.workflow.yaml` | workflow to edit                                     |

The script is idempotent: a conforming repo reports "up to date".

## What it changes

1. `.tool-versions`: created, or the `python` line replaced.
2. `lint.workflow.yaml`: a Python-only `strategy` matrix and its comments removed.
3. Every `setup-python` step: `python-version:` becomes `python-version-file: .tool-versions`.
4. Checkout options: `lfs: true` removed (`r-cai-arch185-no-git-lfs`). An empty `with:` is dropped; one holding only comments is commented out.
5. `.pre-commit-config.yaml`: `default_language_version: python: python3.13`.

A matrix with keys other than `python-version` (`os`, `fail-fast`) is not a
Python matrix. The script warns and leaves it alone.

## Architecture

```text
plan       read the repo, decide which of the 5 edits apply
transform  each edit writes its result into a mktemp dir (removed on exit)
validate   ruby parses every changed YAML; failure aborts before any write
report     print "repo / target / mode" and a unified diff per changed file
apply      -y only: copy results over the originals, print "wrote <file>",
           then run yamllint and print WARN on findings
```

Nothing is written until every changed YAML has validated, so a failure leaves
the repo untouched.

## Rollout plan

| Order | Repo                  | Notes                         |
| ----- | --------------------- | ----------------------------- |
| 1     | bin                   | PR #291 merged                |
| 2     | user                  | PR #54 merged                 |
| 3     | sys                   | PR #43                        |
| 4     | bd                    |                               |
| 5     | demo                  | no matrix, no lfs             |
| 6     | app, then `app/app-*` | batch after app's CI is green |

One PR per repo.

**Check rename.** Removing the matrix renames the check from `python (3.13)` to
`python`. Before merging, read the required checks:

```bash
gh api repos/tne-ai/<repo>/branches/main/protection/required_status_checks --jq .contexts
```

A 404 means the branch is unprotected, so nothing breaks. Otherwise update the
required check name (`r-cto-dev197-required-check-naming`).

**LFS.** `lfs: true` is removed fleet-wide because the fleet no longer uses Git LFS.

## Tests

`tests/migrate-python-pin.bats` has 15 cases. Run `bats tests/migrate-python-pin.bats`.
