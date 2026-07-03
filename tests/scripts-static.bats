#!/usr/bin/env bats
# scripts-static.bats — cheap, broad static coverage across every ./bin/*.sh.
# Per r-cto-dev91: static coverage is mandatory. shellcheck runs in pre-commit;
# this adds a shebang + parse (bash -n) sweep so a syntax break in ANY script is
# caught even before shellcheck, with a per-file bats assertion for clear output.
#
# Run:  bats tests/scripts-static.bats --filter-tags unit
# Make: make test

BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"

# bats test_tags=unit
@test "every top-level *.sh has a shebang" {
	local bad=()
	for f in "$BIN_DIR"/*.sh; do
		head -1 "$f" | grep -qE '^#!' || bad+=("$(basename "$f")")
	done
	if [ ${#bad[@]} -gt 0 ]; then
		printf 'missing shebang: %s\n' "${bad[@]}" >&2
		return 1
	fi
}

# bats test_tags=unit
@test "every bash *.sh parses (bash -n)" {
	local bad=()
	for f in "$BIN_DIR"/*.sh; do
		# only syntax-check bash scripts; skip sh/posix + non-bash interpreters
		head -1 "$f" | grep -qE 'bash' || continue
		bash -n "$f" 2>/dev/null || bad+=("$(basename "$f")")
	done
	if [ ${#bad[@]} -gt 0 ]; then
		printf 'parse failure: %s\n' "${bad[@]}" >&2
		return 1
	fi
}

# bats test_tags=unit
@test "no top-level *.sh contains a plaintext provider key" {
	# guards against a future install-script leak like the one fixed in bin#138.
	local hits
	hits=$(grep -rlE 'sk-(ant|proj|live)-[A-Za-z0-9_-]{20,}' "$BIN_DIR"/*.sh 2>/dev/null || true)
	if [ -n "$hits" ]; then
		echo "plaintext provider key found in:" >&2
		echo "$hits" >&2
		return 1
	fi
}
