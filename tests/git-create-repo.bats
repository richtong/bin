#!/usr/bin/env bats
# git-create-repo.bats — repo creation + delete_branch_on_merge defaults.
#
# Unit tests with a stub `gh` on PATH: no network, no real GitHub. The stub
# logs every call to $GH_LOG and returns the exit codes set in the
# GH_VIEW_RC / GH_CREATE_RC / GH_EDIT_RC environment variables. `gh repo view`
# is always called first, so $GH_LOG exists in every test that reaches gh and
# "was not called" assertions check the log exists (assert_not_logged) instead
# of passing just because nothing ran.
#
# Run: bats tests/git-create-repo.bats

setup() {
	SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
	T="$(mktemp -d)"
	export GH_LOG="$T/gh.log"
	mkdir -p "$T/bin"
	cat >"$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$GH_LOG"
case "$1 $2" in
"repo view") exit "${GH_VIEW_RC:-1}" ;; # default: repo does not exist
"repo create") exit "${GH_CREATE_RC:-0}" ;;
"repo edit") exit "${GH_EDIT_RC:-0}" ;;
esac
exit 0
STUB
	chmod +x "$T/bin/gh"
}

teardown() {
	rm -rf "$T"
}

run_create() {
	run env PATH="$T/bin:$PATH" "$SCRIPT_DIR/git-create-repo.sh" "$@"
}

# gh was called with a line matching $1
assert_logged() {
	grep -qE "$1" "$GH_LOG"
}

# gh was reached (log exists) but never called with a line matching $1
assert_not_logged() {
	[ -e "$GH_LOG" ]
	run grep -qE "$1" "$GH_LOG"
	[ "$status" -eq 1 ]
}

# bats test_tags=unit
@test "git-create-repo.sh is executable and parses" {
	[ -x "$SCRIPT_DIR/git-create-repo.sh" ]
	bash -n "$SCRIPT_DIR/git-create-repo.sh"
}

# bats test_tags=unit
@test "-h prints usage and exits 0 without calling gh" {
	run_create -h
	[ "$status" -eq 0 ]
	[[ "$output" == *"usage: git-create-repo.sh"* ]]
	[ ! -e "$GH_LOG" ]
}

# bats test_tags=unit
@test "an unknown flag is rejected before calling gh" {
	run_create -Z acme/widget
	[ "$status" -eq 1 ]
	[ ! -e "$GH_LOG" ]
}

# bats test_tags=unit
@test "creates a private repo, then turns on delete_branch_on_merge" {
	run_create acme/widget
	[ "$status" -eq 0 ]
	assert_logged '^repo create acme/widget --private$'
	assert_logged '^repo edit acme/widget --delete-branch-on-merge$'
	# create must come before edit
	[ "$(grep -n 'repo create' "$GH_LOG" | cut -d: -f1)" -lt "$(grep -n 'repo edit' "$GH_LOG" | cut -d: -f1)" ]
}

# bats test_tags=unit
@test "-u creates a public repo" {
	run_create -u acme/widget
	[ "$status" -eq 0 ]
	assert_logged '^repo create acme/widget --public$'
}

# bats test_tags=unit
@test "-s creates from a local source and pushes it" {
	run_create -s /tmp/src-dir -r upstream acme/widget
	[ "$status" -eq 0 ]
	assert_logged '^repo create acme/widget --private --source=/tmp/src-dir --remote=upstream --push$'
}

# bats test_tags=unit
@test "an existing repo is not re-created, only its settings are applied" {
	GH_VIEW_RC=0 run_create acme/widget
	[ "$status" -eq 0 ]
	assert_logged '^repo view acme/widget'
	assert_not_logged '^repo create'
	assert_logged '^repo edit acme/widget --delete-branch-on-merge$'
}

# bats test_tags=unit
@test "-n dry run changes nothing" {
	run_create -n acme/widget
	[ "$status" -eq 0 ]
	[[ "$output" == *"would run: gh repo create acme/widget --private"* ]]
	[[ "$output" == *"would run: gh repo edit acme/widget --delete-branch-on-merge"* ]]
	assert_logged '^repo view acme/widget'
	assert_not_logged '^repo (create|edit)'
}

# bats test_tags=unit
@test "a missing or malformed repo name is rejected before calling gh" {
	run_create
	[ "$status" -ne 0 ]
	[[ "$output" == *"owner/name"* ]]
	run_create justname
	[ "$status" -ne 0 ]
	[ ! -e "$GH_LOG" ]
}

# bats test_tags=unit
@test "a failed create exits 1 and stops before the settings step" {
	GH_CREATE_RC=1 run_create acme/widget
	[ "$status" -eq 1 ]
	[[ "$output" == *"repo create acme/widget failed"* ]]
	assert_logged '^repo create'
	assert_not_logged '^repo edit'
}

# bats test_tags=unit
@test "a failed settings step exits 3 (repo exists) with the manual command" {
	GH_EDIT_RC=1 run_create acme/widget
	[ "$status" -eq 3 ]
	[[ "$output" == *"needs repo admin"* ]]
	[[ "$output" == *"gh repo edit acme/widget --delete-branch-on-merge"* ]]
}

# bats test_tags=unit
@test "a hostile DRY_RUN_FLAG in the environment is never executed" {
	DRY_RUN_FLAG="touch $T/pwned" run_create acme/widget
	[ "$status" -eq 0 ]
	[ ! -e "$T/pwned" ]
	assert_logged '^repo create acme/widget --private$'
}

# bats test_tags=unit
@test "regression: SOURCE_DIR/REMOTE from the environment never become the repo source" {
	# the real environment exports SOURCE_DIR=<ws/git/src>; inheriting it pushed the wrong tree
	SOURCE_DIR=/tmp/should-not-leak REMOTE=leaky run_create acme/widget
	[ "$status" -eq 0 ]
	assert_logged '^repo create acme/widget --private$'
	assert_not_logged 'should-not-leak|leaky'
}

# --- the install-chezmoi.sh call site, extracted from the real file and run ---

# run the exact call-site block from install-chezmoi.sh under set -e in a subshell
run_call_site() {
	local block
	block="$(awk '/git-create-repo.sh" -s \./{f=1} f{print} f&&/^[[:space:]]+}$/{exit}' "$SCRIPT_DIR/install-chezmoi.sh")"
	[ -n "$block" ]
	{
		echo 'set -e'
		echo "SCRIPT_DIR='$SCRIPT_DIR' REPO_PREFIX=acme/widget REPO_OS_SUFFIX=''"
		echo 'log_warning() { echo "WARN: $*"; }'
		echo '('
		echo "$block"
		echo 'echo REACHED'
		echo ')'
	} >"$T/site.sh"
	run env PATH="$T/bin:$PATH" bash "$T/site.sh"
}

# bats test_tags=unit
@test "install-chezmoi.sh call site: success continues without a warning" {
	run_call_site
	[ "$status" -eq 0 ]
	[[ "$output" == *"REACHED"* ]]
	[[ "$output" != *"WARN:"* ]]
	assert_logged '^repo create acme/widget --private --source=\. --remote=origin --push$'
}

# bats test_tags=unit
@test "install-chezmoi.sh call site: only the settings step failing warns and continues" {
	GH_EDIT_RC=1 run_call_site
	[ "$status" -eq 0 ]
	[[ "$output" == *"WARN: delete_branch_on_merge not set on acme/widget"* ]]
	[[ "$output" == *"REACHED"* ]]
}

# bats test_tags=unit
@test "install-chezmoi.sh call site: a failed create still aborts like the old bare gh repo create" {
	GH_CREATE_RC=1 run_call_site
	[ "$status" -ne 0 ]
	[[ "$output" != *"REACHED"* ]]
}

# bats test_tags=unit
@test "install-chezmoi.sh no longer calls gh repo create directly" {
	run grep -n 'gh repo create' "$SCRIPT_DIR/install-chezmoi.sh"
	[ "$status" -ne 0 ]
}
