# Changelog

## Unreleased

### Added

- `remove-homebrew-ci.sh`: take Homebrew out of GitHub Actions workflows
  (`r-cai-arch184-no-homebrew-in-gha`) using a pinned, sha256-verified hadolint
  download. Dry run by default. Bats tests in `tests/remove-homebrew-ci.bats`.
  Docs in `docs/remove-homebrew-ci.md`.
- `migrate-python-pin.sh`: move a repo to the Python 3.13-only standard
  (`.tool-versions`, `python-version-file`, no matrix, no `lfs: true`,
  pre-commit `python3.13`). Dry run by default. Bats tests in
  `tests/migrate-python-pin.bats` (PR #292). Docs in `docs/migrate-python-pin.md`.
