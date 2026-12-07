#!/usr/bin/env bats
# remove-homebrew-ci.bats: fleet rollout of r-cai-arch184-no-homebrew-in-gha.
# The script must be dry-run by default, replace Homebrew steps with the pinned
# hadolint download, leave unrelated brew use alone, skip macOS jobs and be idempotent.
#
# Run: bats tests/remove-homebrew-ci.bats

bats_require_minimum_version 1.5.0

setup() {
	BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
	SCRIPT="$BIN_DIR/remove-homebrew-ci.sh"
	REPO="$(mktemp -d)"
	git -C "$REPO" init -q
	mkdir -p "$REPO/.github/workflows"
	WF="$REPO/.github/workflows/lint.workflow.yaml"
	cat >"$WF" <<-'EOF'
		name: Lint
		on: [push]
		jobs:
		  lint:
		    runs-on: ubuntu-latest
		    steps:
		      - name: Checkout action
		        uses: actions/checkout@v5

		      - name: Setup Homebrew
		        uses: Homebrew/actions/setup-homebrew@master

		      - name: Install hadolint
		        uses: tecolicom/actions-use-homebrew-tools@v1
		        with:
		          tools: hadolint

		      - name: Install shellcheck
		        run: shellcheck --version && brew install shellcheck && shellcheck --version

		      - name: Run lint
		        run: make lint
	EOF
}

teardown() {
	rm -rf "$REPO"
}

@test "dry run prints a diff and writes nothing" {
	before="$(cat "$WF")"
	run "$SCRIPT" -C "$REPO"
	[ "$status" -eq 0 ]
	[[ "$output" == *"DRY RUN: 1 file(s) would change"* ]]
	[ "$(cat "$WF")" = "$before" ]
}

@test "-y removes Homebrew and pins hadolint with its sha256" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	run ! grep -q 'brew install' "$WF"
	run ! grep -q 'setup-homebrew' "$WF"
	run ! grep -q 'actions-use-homebrew-tools' "$WF"
	grep -q 'HADOLINT_SHA256: 6bf226944684f56c84dd014e8b979d27425c0148f61b3bd99bcc6f39e9dc5a47' "$WF"
	grep -q 'sha256sum -c' "$WF"
	grep -q 'run: shellcheck --version$' "$WF"
	grep -q 'run: make lint' "$WF"
}

@test "-y output is valid YAML" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	run ruby -ryaml -e 'YAML.load_file(ARGV[0])' "$WF"
	[ "$status" -eq 0 ]
}

@test "idempotent: a second run reports up to date" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	cp "$WF" "$BATS_TMPDIR/once.yaml"
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	[[ "$output" == *"up to date"* ]]
	cmp "$WF" "$BATS_TMPDIR/once.yaml"
}

@test "brew install hadolint run step becomes the pinned download" {
	cat >"$WF" <<-'EOF'
		name: Lint
		on: [push]
		jobs:
		  lint:
		    runs-on: ubuntu-latest
		    steps:
		      - name: Install hadolint
		        run: brew install hadolint
		      - name: Lint
		        run: hadolint Dockerfile
	EOF
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	run ! grep -q 'brew install' "$WF"
	grep -q 'HADOLINT_SHA256' "$WF"
	[ "$(grep -c 'Install hadolint (pinned' "$WF")" -eq 1 ]
}

@test "commented-out brew lines are removed" {
	cat >"$WF" <<-'EOF'
		name: Lint
		on: [push]
		jobs:
		  lint:
		    runs-on: ubuntu-latest
		    steps:
		      # - name: Install shellcheck
		      #   run: brew install shellcheck
		      - name: Lint
		        run: make lint
	EOF
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	run ! grep -q 'brew install' "$WF"
	grep -q 'run: make lint' "$WF"
}

@test "unrelated brew use is warned about and left alone" {
	cat >"$WF" <<-'EOF'
		name: Lint
		on: [push]
		jobs:
		  lint:
		    runs-on: ubuntu-latest
		    steps:
		      - name: Setup Homebrew
		        uses: Homebrew/actions/setup-homebrew@master
		      - name: Install jq
		        run: brew install jq
	EOF
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	[[ "$output" == *"other brew use left alone"* ]]
	grep -q 'brew install jq' "$WF"
	run ! grep -q 'setup-homebrew' "$WF"
}

@test "a macOS workflow is skipped with a warning" {
	cat >"$WF" <<-'EOF'
		name: Mac
		on: [push]
		jobs:
		  mac:
		    runs-on: macos-latest
		    steps:
		      - run: brew install hadolint
	EOF
	before="$(cat "$WF")"
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	[[ "$output" == *"targets macOS runners, skipped"* ]]
	[ "$(cat "$WF")" = "$before" ]
}

@test "a clean repo reports up to date" {
	cat >"$WF" <<-'EOF'
		name: Lint
		on: [push]
		jobs:
		  lint:
		    runs-on: ubuntu-latest
		    steps:
		      - run: make lint
	EOF
	run "$SCRIPT" -C "$REPO"
	[ "$status" -eq 0 ]
	[[ "$output" == *"up to date"* ]]
}

@test "WORKFLOW_PATH limits the change to one file" {
	other="$REPO/.github/workflows/other.yaml"
	cp "$WF" "$other"
	WORKFLOW_PATH=.github/workflows/lint.workflow.yaml run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	run ! grep -q 'brew install' "$WF"
	grep -q 'brew install shellcheck' "$other"
}

@test "not a git repo fails" {
	d="$(mktemp -d)"
	run "$SCRIPT" -C "$d"
	rm -rf "$d"
	[ "$status" -ne 0 ]
	[[ "$output" == *"not a git repo"* ]]
}
