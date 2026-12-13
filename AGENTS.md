# AGENTS.md

Cross-platform Bash install and utility scripts for macOS and Ubuntu.

## Build

```sh
make install-repo   # propagate Makefile and workflows (or: git-submodule.sh install)
make test           # bats unit tests (CI-safe)
make test-all       # all bats tests (needs live services)
pre-commit run --all-files
```

Python scripts run with `uv`. Tool versions are pinned in `.tool-versions`.

## Conventions

- Source `include.sh` for shared helpers; copy the header from an existing script.
- Standard flags: `-h -d -v -n -f`.
- A config fix must also be made in the matching `install-*.sh` (r-bin-config-sync).
- New scripts get a `README.md` entry, in alphabetical order.
