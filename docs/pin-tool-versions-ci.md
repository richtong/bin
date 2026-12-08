# pin-tool-versions-ci.sh

Pins lint tools in `.tool-versions` and installs them in CI with `jdx/mise-action`,
so CI runs the releases developers run locally. CI installed shellcheck with apt
(0.9.0 on ubuntu-24.04) while laptops run 0.11+, so the same file passed locally and
failed pre-commit (bin PR #295, SC2015). bats (apt) and markdownlint-cli (npm) were
equally unpinned. The same edit applies to every repo, so it is a script
(`r-cto-dev192-automation-first`). Supersedes the shellcheck-only draft (task #123);
tracked as task #126.

## Usage

```bash
bin/pin-tool-versions-ci.sh -C ../sys        # dry run: prints the diff, changes nothing
bin/pin-tool-versions-ci.sh -y -C ../sys     # apply
```

| Flag        | Meaning                                 |
| ----------- | --------------------------------------- |
| `-h`        | help                                    |
| `-d`        | debug (`set -x`)                        |
| `-v`        | verbose                                 |
| `-y`        | apply the change (default is a dry run) |
| `-C <repo>` | repo path (default: current directory)  |

| Env                        | Default                          | Meaning                                 |
| -------------------------- | -------------------------------- | --------------------------------------- |
| `SHELLCHECK_VERSION`       | `0.12.0`                         | `.tool-versions` pin for new entries    |
| `BATS_VERSION`             | `1.14.0`                         | same                                    |
| `MARKDOWNLINT_CLI_VERSION` | `0.50.1`                         | same                                    |
| `MISE_ACTION_SHA`          | v5.6.0 commit                    | 40 hex chars, anything else is rejected |
| `MISE_ACTION_TAG`          | `v5.6.0`                         | tag written in the trailing comment     |
| `WORKFLOW_PATH`            | every `.github/workflows/*.y*ml` | limit the change to one workflow        |

## What it changes

- Removes plain installs of shellcheck and bats (`apt[-get] install`) and
  markdownlint-cli (`npm install -g`), as a whole step or as a line inside a run block.
- Adds one `jdx/mise-action@<sha> # <tag>` step in front of the first removed install
  (once per job). The SHA pin follows `r-cto-dev189` Law VIII.
- Appends `<tool> <version>` to `.tool-versions` for each tool replaced. Existing pins
  are kept, never duplicated or overwritten.
- A tool mixed with other packages in one command is warned about and left alone.
  Workflows that target macOS runners are skipped. hadolint and other steps are
  untouched. The result is parsed as YAML before anything is written. A second run
  reports "up to date".

## Overlap with remove-homebrew-ci.sh (task #113)

`remove-homebrew-ci.sh` edits the same "Install hadolint and shellcheck" step. Run it
first; this script only touches the plain installs.

## Next

The weekly `mise upgrade --bump` workflow (R2) moves the `.tool-versions` pins after
the `r-ciso94` cooldown. See the spec in sys TNE-CONTEXT `cpo25-tool-versions`.
