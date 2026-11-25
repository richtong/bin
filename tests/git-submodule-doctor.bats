#!/usr/bin/env bats
# git-submodule-doctor.bats — AUTODELETE check (delete_branch_on_merge).
#
# Behavioral unit tests: a throwaway parent repo with one submodule whose origin
# is a github.com URL, and a stub `gh` on PATH. No network, no real GitHub.
# The stub answers the metadata call from $GH_TSV, logs EVERY api call to
# $GH_CALLS and the PATCH calls also to $GH_LOG. Every "nothing happened" test
# first proves the stub was reached (assert_looked_up) so it cannot pass
# vacuously just because the doctor never called gh.
#
# GH_TSV is the '|'-joined row the doctor's jq produces:
#   archived|fork|delete_branch_on_merge|admin|parent_name|parent_archived
#
# Run: bats tests/git-submodule-doctor.bats

# The doctor sources lib-util.sh / lib-git.sh from the separate lib repo, which
# include.sh finds by searching under WS_DIR and the script's parent dirs. CI
# checks out only bin, so there the doctor cannot run at all (is_command is
# undefined, exit 127): skip rather than fail. Runs wherever the lib repo is
# reachable (a developer's ~/ws/git/src tree).
setup_file() {
	local dir ws
	dir="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
	ws="${WS_DIR:-$HOME/ws}"
	if ! find "$ws" "$dir"/{.,..,../..,../../..} -maxdepth 7 -name mnt -prune -o -name lib-util.sh -print -quit 2>/dev/null | grep -q .; then
		skip "lib-util.sh (the lib repo) is not reachable from WS_DIR or the script dir"
	fi
}

setup() {
	SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
	T="$(mktemp -d)"
	export GH_LOG="$T/gh.log" GH_CALLS="$T/gh.calls"
	git init -q -b main "$T/sub"
	git -C "$T/sub" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
	git init -q -b main "$T/parent"
	git -C "$T/parent" -c protocol.file.allow=always -c user.name=t -c user.email=t@t \
		submodule add -q "$T/sub" widget
	git -C "$T/parent" -c user.name=t -c user.email=t@t commit -q -m submodule
	set_remote git@github.com:acme/widget.git
	mkdir -p "$T/bin"
	cat >"$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == api ]]; then
	echo "$*" >>"$GH_CALLS"
	if [[ "$*" == *"-X PATCH"* ]]; then
		echo "$*" >>"$GH_LOG"
		exit "${GH_PATCH_RC:-0}"
	fi
	[[ -n "${GH_API_FAIL:-}" ]] && exit 1
	printf '%s\n' "$GH_TSV"
	exit 0
fi
exit 0
STUB
	chmod +x "$T/bin/gh"
}

teardown() {
	rm -rf "$T"
}

set_remote() {
	git -C "$T/parent/widget" remote set-url origin "$1"
}

# usage: run_doctor ROW [doctor flags...]
run_doctor() {
	export GH_TSV="$1"
	shift
	run env PATH="$T/bin:$PATH" "$SCRIPT_DIR/git-submodule-doctor.sh" "$@" -p "$T/parent"
}

# the stub was actually asked about repos/$1
assert_looked_up() {
	[ -e "$GH_CALLS" ]
	grep -q "api repos/$1 --jq" "$GH_CALLS"
}

# no PATCH happened (the log is only created by a PATCH)
assert_no_patch() {
	[ ! -e "$GH_LOG" ]
}

# bats test_tags=unit
@test "AUTODELETE: non-fork admin repo with the setting off is fixed by default" {
	run_doctor 'false|false|false|true||false'
	[ "$status" -eq 0 ]
	[[ "$output" == *"AUTODELETE: widget"* ]]
	[[ "$output" == *"FIXED"* ]]
	grep -q 'repos/acme/widget -X PATCH -F delete_branch_on_merge=true' "$GH_LOG"
}

# bats test_tags=unit
@test "AUTODELETE: setting already on makes no PATCH and reports nothing" {
	run_doctor 'false|false|true|true||false'
	[ "$status" -eq 0 ]
	assert_looked_up acme/widget
	assert_no_patch
	[[ "$output" != *"AUTODELETE"* ]]
}

# bats test_tags=unit
@test "AUTODELETE: forks are left alone" {
	run_doctor 'false|true|false|true|upstream/widget|false'
	[ "$status" -eq 0 ]
	assert_looked_up acme/widget
	assert_no_patch
	[[ "$output" != *"AUTODELETE"* ]]
}

# bats test_tags=unit
@test "AUTODELETE: archived repos get no AUTODELETE action" {
	run_doctor 'true|false|false|true||false'
	assert_looked_up acme/widget
	assert_no_patch
	[[ "$output" != *"AUTODELETE"* ]]
}

# bats test_tags=unit
@test "AUTODELETE: no admin rights is reported, not patched, and exits 1" {
	run_doctor 'false|false|false|false||false'
	[ "$status" -eq 1 ]
	assert_looked_up acme/widget
	[[ "$output" == *"AUTODELETE: widget"*"no admin rights"* ]]
	[[ "$output" == *"gh api repos/<owner>/<repo> -X PATCH -F delete_branch_on_merge=true"* ]]
	assert_no_patch
}

# bats test_tags=unit
@test "AUTODELETE: dry run reports what it would do and makes no PATCH" {
	run_doctor 'false|false|false|true||false' -n
	assert_looked_up acme/widget
	[[ "$output" == *"would run: enabling delete_branch_on_merge on acme/widget"* ]]
	assert_no_patch
}

# bats test_tags=unit
@test "AUTODELETE: a failing PATCH is reported as FAILED with a hint and exits 1" {
	GH_PATCH_RC=1 run_doctor 'false|false|false|true||false'
	[ "$status" -eq 1 ]
	[[ "$output" == *"FAILED (may lack admin permissions)"* ]]
}

# bats test_tags=unit
@test "AUTODELETE: a failed metadata lookup changes nothing" {
	GH_API_FAIL=1 run_doctor 'false|false|false|true||false'
	[ "$status" -eq 0 ]
	assert_looked_up acme/widget
	assert_no_patch
	[[ "$output" != *"AUTODELETE"* ]]
}

# bats test_tags=unit
@test "AUTODELETE: field omitted by GitHub (no push access) is not acted on or reported" {
	# the doctor's jq maps a missing delete_branch_on_merge to "unknown"
	run_doctor 'false|false|unknown|false||false'
	[ "$status" -eq 0 ]
	assert_looked_up acme/widget
	assert_no_patch
	[[ "$output" != *"AUTODELETE"* ]]
}

# bats test_tags=unit
@test "regression: an empty setting column cannot shift fields into a bogus no-admin report" {
	# old tab-separated parsing collapsed empty fields and shifted every column
	run_doctor 'false|false||false||false'
	[ "$status" -eq 0 ]
	assert_looked_up acme/widget
	assert_no_patch
	[[ "$output" != *"AUTODELETE"* ]]
}

# bats test_tags=unit
@test "regression: a dotted repo name is not truncated at the first dot" {
	set_remote git@github.com:acme/my.app.git
	run_doctor 'false|false|false|true||false'
	[ "$status" -eq 0 ]
	assert_looked_up acme/my.app
	grep -q 'repos/acme/my.app -X PATCH' "$GH_LOG"
	run grep -E 'repos/acme/my( |$)' "$GH_CALLS"
	[ "$status" -eq 1 ]
}

# bats test_tags=unit
@test "https remotes with or without .git resolve to owner/repo" {
	set_remote https://github.com/acme/widget.git
	run_doctor 'false|false|false|true||false'
	grep -q 'repos/acme/widget -X PATCH' "$GH_LOG"
	rm -f "$GH_LOG"
	set_remote https://github.com/acme/widget
	run_doctor 'false|false|false|true||false'
	grep -q 'repos/acme/widget -X PATCH' "$GH_LOG"
}

# bats test_tags=unit
@test "a path-traversal owner in the remote URL is rejected before any API call" {
	set_remote 'git@github.com:../x.git'
	run_doctor 'false|false|false|true||false'
	[ ! -e "$GH_CALLS" ]
	assert_no_patch
}
