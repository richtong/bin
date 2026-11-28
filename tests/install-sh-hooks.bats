#!/usr/bin/env bats
# shellcheck disable=SC2016  # patterns deliberately match literal $VAR text in install.sh
# install-sh-hooks.bats — static guard that install.sh wires pre-commit hooks
# into the repos under $SOURCE_DIR (first-run installs must not leave them bare).

INSTALL="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)/install.sh"

# bats test_tags=unit
@test "install.sh runs install-pre-commit.sh on SOURCE_DIR" {
	grep -qE '^"\$SCRIPT_DIR/install-pre-commit\.sh" "\$SOURCE_DIR"' "$INSTALL"
}

# bats test_tags=unit
@test "install.sh runs install-pre-commit.sh after install-git-tools.sh" {
	local tools hooks
	tools=$(grep -n '^"\$SCRIPT_DIR/install-git-tools\.sh"' "$INSTALL" | head -1 | cut -d: -f1)
	hooks=$(grep -n '^"\$SCRIPT_DIR/install-pre-commit\.sh"' "$INSTALL" | head -1 | cut -d: -f1)
	[ -n "$tools" ] && [ -n "$hooks" ] && [ "$hooks" -gt "$tools" ]
}

# bats test_tags=unit
@test "install-pre-commit.sh failure is non-fatal in install.sh" {
	grep -A1 'install-pre-commit\.sh" "\$SOURCE_DIR"' "$INSTALL" | grep -q 'log_warning'
}
