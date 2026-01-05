# Testing

This repository uses multiple testing strategies for bash scripts and other
code.

## BATS - Bash Automated Testing System

We use [BATS](https://github.com/bats-core/bats-core) for automated testing of
bash scripts. BATS provides a simple way to verify your bash code is working
correctly.

### Running Tests Locally

```bash
# Install BATS (macOS)
brew install bats-core

# Install BATS (Ubuntu/Debian)
sudo apt-get install bats

# Run all tests
bats tests/*.bats

# Run tests with timing information
bats --timing tests/*.bats

# Run a specific test file
bats tests/include.bats
```

### Test Structure

Tests are located in the `tests/` directory:

- `test_helper.bash` - Common test utilities and setup functions
- `include.bats` - Tests for the include.sh library functions
- `scripts_syntax.bats` - Syntax validation for all bash scripts
- `scripts_structure.bats` - Project structure validation

### Writing New Tests

Create a new `.bats` file in the `tests/` directory:

```bash
#!/usr/bin/env bats

load 'test_helper'

@test "description of what you're testing" {
    run your_command
    [ "$status" -eq 0 ]
    [[ "$output" == *"expected"* ]]
}
```

## Pre-commit Pipeline

This uses a pre-commit pipeline that checks for markdown, shellscript and other
errors. It also checks for properly formatted git commit rules. You should use
an editor like vim with a plugin like ALE to do this syntax checking. Currently
we are using markdownlint-cli, shellcheck, mypy and black for markdown, shell
scripts and python. There could be more later.

Also this repository uses the Angular [git commit conventions](https://github.com/angular/angular/blob/main/CONTRIBUTING.md#commit):

1. The one line header should be type(scope): summary without period or
   capitals. As an example `fix(install-docker.sh): shellchecked` means that
   there was a non-breaking fix for this file and then says shellcheck was
   uses. The valid types are "fix, feat, perf, refactor, test, docs, ci, build"
   which mean a bug fix, new feature, performance improvement, refactoring so
   neither a fix nor a feature, test to add or fix testing, ci for CI config
   changes like github actions and build for build system things like npm.
2. There is required message body that explains why the change is made or what
   behavior changes, should be written in imperitive present so "fix" not
   "fixed" or "fixes"
3. The footer may include a GitHub issue with Fixes #23 to fix issue 23 or if
   it is break changing then BREAKING CHANGE or DEPRECATED if something is
   going away and then Closes #12 to close Pull Request #12

## GitHub Actions CI

Automated testing runs on every push and pull request via GitHub Actions. The
workflows are located in `.github/workflows/`:

### bash-tests.yaml

Runs BATS tests and validates bash scripts:

- **BATS Tests**: Runs all `.bats` test files in the `tests/` directory
- **ShellCheck Validation**: Lints all shell scripts for common issues
- **Syntax Check**: Verifies all scripts have valid bash syntax and shebangs

Triggers on:

- Push to main, master, or rich-* branches (when .sh files change)
- Pull requests (when .sh files change)
- Manual workflow dispatch

### lint.workflow.yaml

Runs pre-commit hooks and Python linting:

- Pre-commit validation (shellcheck, shfmt, markdownlint, etc.)
- Python version matrix testing (3.11, 3.12)
