#!/usr/bin/env bats
# pin-tool-versions-ci.bats: pin lint tools in .tool-versions and install them in CI
# with jdx/mise-action (SHA-pinned per r-cto-dev189 Law VIII) instead of apt/npm.
# CI used apt shellcheck (0.9.0) while developers ran 0.11+, so the same file passed
# locally and failed pre-commit (bin PR #295, SC2015). Task #126, supersedes #123.
# The script must be dry-run by default, leave unrelated steps alone, skip macOS
# jobs, keep existing .tool-versions pins, and be idempotent.
#
# Run: bats tests/pin-tool-versions-ci.bats

bats_require_minimum_version 1.5.0

setup() {
	BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
	SCRIPT="$BIN_DIR/pin-tool-versions-ci.sh"
	REPO="$(mktemp -d)"
	git -C "$REPO" init -q
	mkdir -p "$REPO/.github/workflows"
	WF="$REPO/.github/workflows/lint.workflow.yaml"
	TV="$REPO/.tool-versions"
	cat >"$WF" <<-'EOF'
		name: Lint
		on: [push]
		jobs:
		  lint:
		    runs-on: ubuntu-latest
		    steps:
		      - name: Checkout action
		        uses: actions/checkout@v5
		      - name: Install shellcheck and bats
		        run: |
		          sudo apt-get install -y shellcheck
		          sudo apt-get install -y bats
		      - name: Install markdownlint
		        run: npm install -g markdownlint-cli
		      - name: Install hadolint
		        run: |
		          HADOLINT_VERSION=v2.12.0
		          curl -sSL "https://github.com/hadolint/hadolint/releases/download/${HADOLINT_VERSION}/hadolint-Linux-x86_64" \
		            -o /usr/local/bin/hadolint && chmod +x /usr/local/bin/hadolint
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
	[[ "$output" == *"DRY RUN"* ]]
	[ "$(cat "$WF")" = "$before" ]
	[ ! -e "$TV" ]
}

@test "-y writes shellcheck, bats and markdownlint-cli to .tool-versions" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	grep -qE '^shellcheck [0-9]+\.[0-9]+\.[0-9]+$' "$TV"
	grep -qE '^bats [0-9]+\.[0-9]+\.[0-9]+$' "$TV"
	grep -qE '^markdownlint-cli [0-9]+\.[0-9]+\.[0-9]+$' "$TV"
}

@test "existing .tool-versions pins are kept and not duplicated" {
	printf 'python 3.12.8\nshellcheck 0.11.0\n' >"$TV"
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	grep -q '^python 3.12.8$' "$TV"
	grep -q '^shellcheck 0.11.0$' "$TV"
	[ "$(grep -c '^shellcheck ' "$TV")" -eq 1 ]
}

@test "-y replaces the apt and npm installs with a mise-action step" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	run ! grep -qE 'apt(-get)? install.*(shellcheck|bats)' "$WF"
	run ! grep -q 'npm install -g markdownlint-cli' "$WF"
	grep -q 'uses: jdx/mise-action@' "$WF"
}

@test "the mise-action is pinned by 40-char SHA with the tag in a comment" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	grep -qE 'uses: jdx/mise-action@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+' "$WF"
}

@test "MISE_ACTION_SHA and MISE_ACTION_TAG override the pin" {
	sha=0123456789abcdef0123456789abcdef01234567
	MISE_ACTION_SHA=$sha MISE_ACTION_TAG=v9.9.9 run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	grep -q "uses: jdx/mise-action@$sha # v9.9.9" "$WF"
}

@test "a non-SHA MISE_ACTION_SHA is rejected and nothing is written" {
	before="$(cat "$WF")"
	MISE_ACTION_SHA=v5 run "$SCRIPT" -y -C "$REPO"
	[ "$status" -ne 0 ]
	[[ "$output" == *"40-char"* ]]
	[ "$(cat "$WF")" = "$before" ]
}

@test "the hadolint step and other steps are untouched" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	grep -q 'HADOLINT_VERSION=v2.12.0' "$WF"
	grep -q 'chmod +x /usr/local/bin/hadolint' "$WF"
	grep -q 'run: make lint' "$WF"
	grep -q 'actions/checkout@v5' "$WF"
}

@test "-y output is valid YAML" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	run ruby -ryaml -e 'YAML.load_file(ARGV[0])' "$WF"
	[ "$status" -eq 0 ]
}

@test "idempotent: a second run reports up to date and changes nothing" {
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	cp "$WF" "$BATS_TMPDIR/once.yaml"
	cp "$TV" "$BATS_TMPDIR/once.tv"
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	[[ "$output" == *"up to date"* ]]
	cmp "$WF" "$BATS_TMPDIR/once.yaml"
	cmp "$TV" "$BATS_TMPDIR/once.tv"
}

@test "a tool mixed with other packages is warned about and left alone" {
	cat >"$WF" <<-'EOF'
		name: Lint
		on: [push]
		jobs:
		  lint:
		    runs-on: ubuntu-latest
		    steps:
		      - name: Install tools
		        run: sudo apt-get install -y shellcheck jq
	EOF
	before="$(cat "$WF")"
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	[[ "$output" == *"left alone"* ]]
	[ "$(cat "$WF")" = "$before" ]
}

@test "a macOS workflow is skipped with a warning" {
	cat >"$WF" <<-'EOF'
		name: Mac
		on: [push]
		jobs:
		  mac:
		    runs-on: macos-latest
		    steps:
		      - run: sudo apt-get install -y shellcheck
	EOF
	before="$(cat "$WF")"
	run "$SCRIPT" -y -C "$REPO"
	[ "$status" -eq 0 ]
	[[ "$output" == *"targets macOS runners, skipped"* ]]
	[ "$(cat "$WF")" = "$before" ]
}

@test "a repo with no tool installs reports up to date" {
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
	run ! grep -q 'apt-get install -y shellcheck' "$WF"
	grep -q 'apt-get install -y shellcheck' "$other"
}

@test "not a git repo fails" {
	d="$(mktemp -d)"
	run "$SCRIPT" -C "$d"
	rm -rf "$d"
	[ "$status" -ne 0 ]
	[[ "$output" == *"not a git repo"* ]]
}
