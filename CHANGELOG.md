# Changelog

## Unreleased

### Added

- `migrate-python-pin.sh`: move a repo to the Python 3.13-only standard
  (`.tool-versions`, `python-version-file`, no matrix, no `lfs: true`,
  pre-commit `python3.13`). Dry run by default. Bats tests in
  `tests/migrate-python-pin.bats` (PR #292). Docs in `docs/migrate-python-pin.md`.
