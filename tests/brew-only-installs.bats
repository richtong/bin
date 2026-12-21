#!/usr/bin/env bats
# brew-only-installs.bats: Docker, PIA and XQuartz install from Homebrew casks only.
# The dmg/hdiutil fallbacks were removed (r-cio99, r-cto-dev134); apps with no
# cask use mac_dmg_install from lib-mac.sh instead.
#
# Run: bats tests/brew-only-installs.bats

bats_require_minimum_version 1.5.0

setup() {
	BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
}

@test "no dmg or hdiutil fallback in docker, pia, xquartz" {
	run grep -nE 'hdiutil|download_url_open|find_in_volume|\.dmg' \
		"$BIN_DIR/install-docker.sh" "$BIN_DIR/install-pia.sh" "$BIN_DIR/install-xquartz.sh"
	[ "$status" -eq 1 ]
}

@test "each script still installs its brew cask" {
	grep -q 'cask_install --force docker-desktop' "$BIN_DIR/install-docker.sh"
	grep -q 'package_install private-internet-access' "$BIN_DIR/install-pia.sh"
	grep -q 'package_install xquartz' "$BIN_DIR/install-xquartz.sh"
}

@test "scripts parse" {
	for f in install-docker.sh install-pia.sh install-xquartz.sh; do
		bash -n "$BIN_DIR/$f"
	done
}
