# Changelog

## Unreleased

### Added

- `bump-submodule-pointers.sh`: find submodules whose `origin/main` is ahead of the
  pointer an umbrella repo records, walk the chain depth first, and open one PR
  that bumps them. Dry run by default; `-y` applies; never merges. Bats tests in
  `tests/bump-submodule-pointers.bats`. Docs in `docs/bump-submodule-pointers.md`
  (task #149, precedent tne-ai/src#248).
- `pin-tool-versions-ci.sh`: pin lint tools so CI runs the releases developers run
  locally (apt gave shellcheck 0.9.0 vs 0.11+ on laptops, which failed SC2015 on
  PR #295). Writes shellcheck, bats and markdownlint-cli to `.tool-versions` and
  replaces their apt/npm installs with a `jdx/mise-action` step pinned by commit SHA
  (`r-cto-dev189` Law VIII). Dry run by default. Bats tests in
  `tests/pin-tool-versions-ci.bats`. Docs in `docs/pin-tool-versions-ci.md`.
- `remove-homebrew-ci.sh`: take Homebrew out of GitHub Actions workflows
  (`r-cai-arch184-no-homebrew-in-gha`) using a pinned, sha256-verified hadolint
  download. Dry run by default. Bats tests in `tests/remove-homebrew-ci.bats`.
  Docs in `docs/remove-homebrew-ci.md`.
- `migrate-python-pin.sh`: move a repo to the Python 3.13-only standard
  (`.tool-versions`, `python-version-file`, no matrix, no `lfs: true`,
  pre-commit `python3.13`). Dry run by default. Bats tests in
  `tests/migrate-python-pin.bats` (PR #292). Docs in `docs/migrate-python-pin.md`.
