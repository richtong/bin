#!/usr/bin/env bats
# fold-install-claude.bats: install-claude.sh is retired and folded into install-ai.sh.
# The tne plugin owns Claude Code env defaults (config/claude-settings-defaults.json);
# compass.sh is the launcher and only operates when WS_DIR is set. Task #201.
#
# Run: bats tests/fold-install-claude.bats

bats_require_minimum_version 1.5.0

setup() {
	BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
}

@test "install-claude.sh is removed" {
	[ ! -e "$BIN_DIR/install-claude.sh" ]
}

@test "no script or doc in bin still references install-claude" {
	run grep -rIl --exclude=.git --exclude-dir=.git --exclude-dir=.worktree --exclude-dir=TNE-CONTEXT --exclude=fold-install-claude.bats "install-claude" "$BIN_DIR"
	[ "$status" -eq 1 ]
}

@test "install-ai.sh installs the claude brew packages" {
	run grep -E '^\s*(claude-code|claude-code-router)\b' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
}

@test "install-ai.sh has no stale 'moved to install-claude' comments" {
	run grep -n "moved to install-claude" "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 1 ]
}

@test "compass.sh exits non-zero with a message when WS_DIR is unset" {
	run env -u WS_DIR bash "$BIN_DIR/compass.sh"
	[ "$status" -ne 0 ]
	[[ "$output" == *"WS_DIR"* ]]
}

@test "bin/AGENTS.md does not list install-claude.sh" {
	run grep -n "install-claude" "$BIN_DIR/AGENTS.md"
	[ "$status" -eq 1 ]
}

# --- INSTALL_CLAUDE_ACTIONS: disable by default, enable on request ---

@test "INSTALL_CLAUDE_ACTIONS defaults to no" {
	# shellcheck disable=SC2016  # literal $ is intentional for grep -F
	run grep -F 'INSTALL_CLAUDE_ACTIONS="${INSTALL_CLAUDE_ACTIONS:-no}"' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
}

@test "claude actions default to dry run" {
	# shellcheck disable=SC2016  # literal $ is intentional for grep -F
	run grep -F 'CLAUDE_ACTIONS_DRY_RUN="${CLAUDE_ACTIONS_DRY_RUN:-yes}"' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
}

@test "setup-token and secret sync sit inside the yes branch only" {
	run awk '/INSTALL_CLAUDE_ACTIONS" == "yes"/{y=1} /^else$/{y=0} /^[[:space:]]*#/{next} /claude setup-token|gh secret set/{ if(!y) bad=1 } END{exit bad}' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
}

@test "claude_actions_apply dry run lists workflows and never calls gh workflow" {
	fn="$(sed -n '/^claude_actions_apply()/,/^}/p' "$BIN_DIR/install-ai.sh")"
	root="$BATS_TEST_TMPDIR/src"
	mkdir -p "$root/r1/.github/workflows"
	git -C "$root/r1" init -q && git -C "$root/r1" remote add origin git@github.com:acme/r1.git
	touch "$root/r1/.github/workflows/claude.yml" "$root/r1/.github/workflows/ci.yml"
	run bash -c "log_warning(){ echo WARN \"\$@\"; }; gh(){ echo GH-CALLED \"\$@\"; }; $fn; CLAUDE_ACTIONS_ROOT='$root' CLAUDE_ACTIONS_DRY_RUN=yes claude_actions_apply disable"
	[ "$status" -eq 0 ]
	[[ "$output" == *"would disable: acme/r1 claude.yml"* ]]
	[[ "$output" != *"GH-CALLED"* ]]
	[[ "$output" != *"ci.yml"* ]]
}

@test "claude_actions_apply applies enable via gh when dry run is off" {
	fn="$(sed -n '/^claude_actions_apply()/,/^}/p' "$BIN_DIR/install-ai.sh")"
	root="$BATS_TEST_TMPDIR/src"
	mkdir -p "$root/r1/.github/workflows"
	git -C "$root/r1" init -q && git -C "$root/r1" remote add origin https://github.com/acme/r1.git
	touch "$root/r1/.github/workflows/claude.yml"
	run bash -c "log_warning(){ echo WARN \"\$@\"; }; gh(){ echo GH-CALLED \"\$@\"; }; $fn; CLAUDE_ACTIONS_ROOT='$root' CLAUDE_ACTIONS_DRY_RUN=no claude_actions_apply enable"
	[ "$status" -eq 0 ]
	[[ "$output" == *"GH-CALLED workflow enable claude.yml --repo acme/r1"* ]]
}

# --- Claude Code plugin chain in install-ai.sh ---

@test "plugin chain is gated on the claude CLI and defines CLAUDE_DIR" {
	# shellcheck disable=SC2016  # literal $ is intentional for grep -F
	run grep -F 'CLAUDE_DIR="${CLAUDE_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
	run grep -E '^if command -v claude &>/dev/null; then' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
}

@test "install-ai.sh adds the three marketplaces and installs the tne plugin" {
	for m in anthropics/claude-plugins-official thedotmack/claude-mem tne-ai/tne-plugins; do
		run grep -F "$m" "$BIN_DIR/install-ai.sh"
		[ "$status" -eq 0 ]
	done
	run grep -F 'claude plugin install tne@tne-ai-tne-plugins' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
}

@test "install-ai.sh registers MCP servers" {
	run grep -F 'add_mcp_stdio playwright' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
}

@test "header documents the Claude-Code-only manual path" {
	run grep -F '/plugin install tne@tne-ai-tne-plugins' "$BIN_DIR/install-ai.sh"
	[ "$status" -eq 0 ]
}
