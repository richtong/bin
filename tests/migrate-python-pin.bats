#!/usr/bin/env bats
# migrate-python-pin.bats: fleet rollout of the Python 3.13-only standard
# (r-cto-dev195-tool-versions). The script must be dry-run by default, apply the
# same four edits to any repo, and be idempotent.
#
# Run: bats tests/migrate-python-pin.bats

setup() {
	BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
	SCRIPT="$BIN_DIR/migrate-python-pin.sh"
	REPO="$(mktemp -d)"
	git -C "$REPO" init -q
	mkdir -p "$REPO/.github/workflows"
	WF="$REPO/.github/workflows/lint.workflow.yaml"
	cat >"$WF" <<-'EOF'
		name: Lint
		on: [push]
		jobs:
		  python:
		    runs-on: ubuntu-latest
		    # Note with this version testing you do not need tox in the cloud
		    strategy:
		      matrix:
		        # Need to quote "3.10" as this gets converted otherwise to 3.1
		        python-version: ["3.12", "3.13"]
		    steps:
		      - name: Checkout action
		        uses: actions/checkout@v5
		        with:
		          lfs: true
		          # The default GITHUB_TOKEN does not work for submodules
		          token: ${{ secrets.TOKEN }}
		      - name: Setup python
		        uses: actions/setup-python@v6
		        with:
		          python-version: ${{ matrix.python-version }}
		  pre-commit:
		    runs-on: ubuntu-latest
		    steps:
		      - name: Checkout action
		        uses: actions/checkout@v5
		        with:
		          lfs: true
		          # submodules should be tested one at a time
		          # submodules: recursive
		      - name: Setup python
		        uses: actions/setup-python@v6
		        with:
		          python-version: 3.13
	EOF
	cat >"$REPO/.pre-commit-config.yaml" <<-'EOF'
		default_stages: [pre-commit]
		default_language_version:
		  python: python3.12
		repos: []
	EOF
}

teardown() {
	rm -rf "$REPO"
}

migrate() {
	run "$SCRIPT" "$@" -C "$REPO"
}

@test "-h prints usage and exits 0" {
	run "$SCRIPT" -h
	[ "$status" -eq 0 ]
	[[ "$output" == *"usage"* ]]
}

@test "dry run is the default and changes nothing" {
	before="$(cat "$WF" "$REPO/.pre-commit-config.yaml")"
	migrate
	[ "$status" -eq 0 ]
	[[ "$output" == *"DRY RUN"* ]]
	[ ! -e "$REPO/.tool-versions" ]
	[ "$before" = "$(cat "$WF" "$REPO/.pre-commit-config.yaml")" ]
}

@test "dry run shows the diff it would apply" {
	migrate
	[[ "$output" == *"-          lfs: true"* ]]
	[[ "$output" == *"+          python-version-file: .tool-versions"* ]]
}

@test "-y removes the python matrix and its comments" {
	migrate -y
	[ "$status" -eq 0 ]
	run grep -cE 'matrix|strategy|Need to quote' "$WF"
	[ "$output" = "0" ]
}

@test "-y switches every setup-python step to python-version-file" {
	migrate -y
	[ "$(grep -c 'python-version-file: .tool-versions' "$WF")" -eq 2 ]
	run grep -E '^\s+python-version:' "$WF"
	[ "$status" -eq 1 ]
}

@test "-y drops lfs: true and keeps sibling keys under with:" {
	migrate -y
	run grep -c 'lfs' "$WF"
	[ "$output" = "0" ]
	# shellcheck disable=SC2016  # literal GitHub expression, must not expand
	grep -qF 'token: ${{ secrets.TOKEN }}' "$WF"
	grep -q 'The default GITHUB_TOKEN does not work' "$WF"
}

@test "-y comments out a with: block left holding only comments" {
	migrate -y
	grep -q '^        # with:$' "$WF"
	grep -q '#   submodules: recursive\|# submodules: recursive' "$WF"
	# the parsed pre-commit checkout step has no with: key left (empty with: is null)
	run ruby -ryaml -e '
		step = YAML.load_file(ARGV[0])["jobs"]["pre-commit"]["steps"][0]
		exit(step.key?("with") ? 1 : 0)' "$WF"
	[ "$status" -eq 0 ]
}

@test "-y writes .tool-versions with python 3.13" {
	migrate -y
	[ "$(cat "$REPO/.tool-versions")" = "python 3.13" ]
}

@test "-y updates an existing python line and keeps other tools" {
	printf 'nodejs 22\npython 3.12.4\n' >"$REPO/.tool-versions"
	migrate -y
	grep -qx 'nodejs 22' "$REPO/.tool-versions"
	grep -qx 'python 3.13' "$REPO/.tool-versions"
	[ "$(grep -c '^python' "$REPO/.tool-versions")" -eq 1 ]
}

@test "-y appends python when .tool-versions has none" {
	printf 'nodejs 22\n' >"$REPO/.tool-versions"
	migrate -y
	grep -qx 'nodejs 22' "$REPO/.tool-versions"
	grep -qx 'python 3.13' "$REPO/.tool-versions"
}

@test "-y pins pre-commit default_language_version to python3.13" {
	migrate -y
	grep -q '  python: python3.13' "$REPO/.pre-commit-config.yaml"
	run grep -c 'python3.12' "$REPO/.pre-commit-config.yaml"
	[ "$output" = "0" ]
}

@test "-y leaves valid YAML" {
	migrate -y
	ruby -ryaml -e 'YAML.load_file(ARGV[0]); YAML.load_file(ARGV[1])' \
		"$WF" "$REPO/.pre-commit-config.yaml"
}

@test "idempotent: a second -y run changes nothing" {
	migrate -y
	after="$(cat "$WF" "$REPO/.tool-versions" "$REPO/.pre-commit-config.yaml")"
	migrate -y
	[ "$status" -eq 0 ]
	[[ "$output" == *"up to date"* ]]
	[ "$after" = "$(cat "$WF" "$REPO/.tool-versions" "$REPO/.pre-commit-config.yaml")" ]
}

@test "a matrix with other keys is left alone with a warning" {
	cat >"$WF" <<-'EOF'
		jobs:
		  python:
		    runs-on: ubuntu-latest
		    strategy:
		      matrix:
		        os: [ubuntu-latest, macos-latest]
		        python-version: ["3.12", "3.13"]
		    steps:
		      - uses: actions/setup-python@v6
		        with:
		          python-version: ${{ matrix.python-version }}
	EOF
	migrate -y
	[ "$status" -eq 0 ]
	[[ "$output" == *"WARN"* ]]
	grep -q 'os: \[ubuntu-latest, macos-latest\]' "$WF"
}

@test "a non-repo path fails loudly" {
	run "$SCRIPT" -C "$BATS_TEST_TMPDIR"
	[ "$status" -ne 0 ]
	[[ "$output" == *"not a git repo"* ]]
}
