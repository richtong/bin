#!/usr/bin/env bats
# darktable-install.bats: darktable installs from the upstream arm64 dmg with an opt-in
# Gatekeeper bypass (-g), and is skipped on Intel because no x86_64 dmg is published.
#
# Run: bats tests/darktable-install.bats

bats_require_minimum_version 1.5.0

setup() {
	BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
}

@test "darktable uses mac_dmg_install with -g" {
	grep -q 'mac_dmg_install -g darktable' "$BIN_DIR/install-photo-video-tools.sh"
}

@test "darktable url is arm64 only" {
	run grep -n 'darktable-.*x86_64' "$BIN_DIR/install-photo-video-tools.sh"
	[ "$status" -eq 1 ]
	grep -qF "darktable-\$DARKTABLE_VERSION-arm64.dmg" "$BIN_DIR/install-photo-video-tools.sh"
}

@test "script parses" {
	bash -n "$BIN_DIR/install-photo-video-tools.sh"
}
