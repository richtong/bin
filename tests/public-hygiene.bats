#!/usr/bin/env bats
# check-public-hygiene.sh must block literal vaults and extra private patterns.

setup() {
	GUARD="$BATS_TEST_DIRNAME/../check-public-hygiene.sh"
	F="$BATS_TEST_TMPDIR/x.sh"
}

# bats test_tags=unit
@test "blocks a literal op:// vault" {
	echo 'op read "op://SomeVault/item/field"' >"$F"
	run "$GUARD" "$F"
	[ "$status" -eq 1 ]
}

# bats test_tags=unit
@test "allows an env-var vault" {
	# shellcheck disable=SC2016  # literal text written to the fixture
	echo 'op read "op://${OP_VAULT_DEVOPS}/item/field"' >"$F"
	run "$GUARD" "$F"
	[ "$status" -eq 0 ]
}

# bats test_tags=unit
@test "blocks PUBLIC_GUARD_PATTERN matches" {
	echo 'mail someone@corp.invalid' >"$F"
	PUBLIC_GUARD_PATTERN='@corp\.invalid' run "$GUARD" "$F"
	[ "$status" -eq 1 ]
}

# bats test_tags=unit
@test "passes a clean file" {
	echo 'echo hello' >"$F"
	run "$GUARD" "$F"
	[ "$status" -eq 0 ]
}
