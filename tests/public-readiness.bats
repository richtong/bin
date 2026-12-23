#!/usr/bin/env bats
# Guard: no personal emails, org domains or 1Password vault names in tracked files.
# Values belong in the user's .envrc, never in this repo.

setup() {
	BIN_DIR="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	cd "$BIN_DIR" || exit 1
}

# bats test_tags=unit
@test "no 1Password vault name is hardcoded in an op:// reference" {
	run git grep -nE 'op://(DevOps|Private|TNE|Finance)/' -- . ':!TNE-CONTEXT' ':!tests/public-readiness.bats'
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "no personal or business email domain is hardcoded" {
	run git grep -nE '@(tne\.ai|mercuries\.ai|tongfamily\.com|surround\.io)' -- . ':!TNE-CONTEXT' ':!tests/public-readiness.bats'
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "no app-specific mail password default in install-ssmtp.sh" {
	run grep -nE '^PASSWORD=.*:-"' install-ssmtp.sh
	[ "$status" -ne 0 ]
}

# bats test_tags=unit
@test "TNE-CONTEXT tracks only bin-specific context" {
	run bash -c "git ls-files TNE-CONTEXT | grep -Ev '^TNE-CONTEXT/(\.last-seen|\.tne-context-summary|[A-Za-z]+\.md|cto/(cpo4-git-submodule|triage-result-git-submodule)[^/]*\.md)$'"
	[ "$status" -ne 0 ]
}
