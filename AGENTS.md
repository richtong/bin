# AGENTS.md

Cross-platform Bash install and utility scripts for macOS and Ubuntu. The script list lives in `README.md`, not here.

## Install

```sh
make install-repo   # propagate Makefile and workflows (or: git-submodule.sh install)
./install-ai.sh     # desktop AI tools
```

Python scripts run with `uv`. Tool versions are pinned in `.tool-versions`.

## Use

- Standard flags on every script: `-h -d -v -n -f`. Run `<script> -h` for usage.
- Source `include.sh` for shared helpers; it is safe to source under `set -euo pipefail`.

## Change

- Copy the header from an existing script. New scripts get a `README.md` entry, in alphabetical order.
- A config fix must also be made in the matching `install-*.sh` (r-bin-config-sync).
- Add a bats test in `tests/` with the change.

```sh
make test           # bats unit tests (CI-safe)
make test-all       # all bats tests (needs live services)
pre-commit run --all-files
```
