#!/usr/bin/env bats
# git-submodule-hooks.bats — behavioral coverage for
# git-submodule.sh hooks: org-filter logic and .pre-commit-config.yaml
# detection, using fixture submodules under a bats temp dir (never the real
# ~/ws/git/src tree).

BIN_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
SCRIPT="$BIN_DIR/git-submodule.sh"

# git-submodule.sh hooks (like every git-submodule-*.sh script in this
# family) sources lib-git.sh/lib-util.sh from the sibling `lib` submodule via
# include.sh's source_lib(). A CI job that checks out only the `bin` repo
# standalone (no sibling `lib` submodule present) cannot resolve those
# functions — this is a pre-existing, fleet-wide constraint of the whole
# git-submodule-*.sh family, not something introduced here. Probe with a
# throwaway fixture and skip cleanly rather than failing on an environment
# gap outside this PR's scope.
_lib_git_available() {
	local probe_dir
	probe_dir="$(mktemp -d)"
	git init -q "$probe_dir"
	"$SCRIPT" hooks -n -p "$probe_dir" >/dev/null 2>"$probe_dir/.stderr"
	local rc=$?
	local unavailable=1
	if [[ $rc -eq 127 ]] || grep -q "git_validate_repo_path: command not found" "$probe_dir/.stderr" 2>/dev/null; then
		unavailable=0
	fi
	rm -rf "$probe_dir"
	[[ $unavailable -eq 1 ]]
}

setup() {
	if ! _lib_git_available; then
		skip "lib-git.sh not resolvable in this checkout (sibling lib submodule not present — known constraint of the git-submodule-*.sh family, out of scope for this PR)"
	fi
	FIXTURE_DIR="$(mktemp -d)"
	cd "$FIXTURE_DIR" || exit 1
	git init -q .

	# tne-ai-org submodule WITH a .pre-commit-config.yaml
	mkdir -p sub-tneai
	(cd sub-tneai && git init -q . && printf 'repos: []\n' >.pre-commit-config.yaml && git add -A && git -c user.email=t@t -c user.name=t commit -qm init)

	# tne-ai-org submodule WITHOUT a .pre-commit-config.yaml
	mkdir -p sub-tneai-noconfig
	(cd sub-tneai-noconfig && git init -q . && git -c user.email=t@t -c user.name=t commit -qm init --allow-empty)

	# extern-org submodule (should always be skipped regardless of config)
	mkdir -p sub-extern
	(cd sub-extern && git init -q . && printf 'repos: []\n' >.pre-commit-config.yaml && git -c user.email=t@t -c user.name=t commit -qm init --allow-empty)

	cat >.gitmodules <<-'EOF'
		[submodule "sub-tneai"]
			path = sub-tneai
			url = git@github.com:tne-ai/sub-tneai.git
		[submodule "sub-tneai-noconfig"]
			path = sub-tneai-noconfig
			url = https://github.com/tne-ai/sub-tneai-noconfig.git
		[submodule "sub-extern"]
			path = sub-extern
			url = git@github.com:extern-org/sub-extern.git
	EOF
}

teardown() {
	cd /
	if [[ -n "${FIXTURE_DIR:-}" ]]; then
		rm -rf "$FIXTURE_DIR"
	fi
}

# bats test_tags=unit
@test "org-filter: tne-ai submodule with config is targeted, extern-org submodule is skipped" {
	run "$SCRIPT" hooks -n -p "$FIXTURE_DIR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"would install: sub-tneai"* ]]
	[[ "$output" != *"would install: sub-extern"* ]]
	# extern-org submodule counted as skipped-other-org, not installed
	[[ "$output" == *"Skipped (not tne-ai org): 1"* ]]
}

# bats test_tags=unit
@test "org-filter: -o flag re-scopes to a different org" {
	run "$SCRIPT" hooks -n -o extern-org -p "$FIXTURE_DIR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"would install: sub-extern"* ]]
	[[ "$output" != *"would install: sub-tneai"* ]]
}

# bats test_tags=unit
@test "config detection: tne-ai submodule missing .pre-commit-config.yaml is skipped, not installed" {
	run "$SCRIPT" hooks -n -p "$FIXTURE_DIR"
	[ "$status" -eq 0 ]
	[[ "$output" != *"would install: sub-tneai-noconfig"* ]]
	[[ "$output" == *"Skipped (no .pre-commit-config.yaml): 1"* ]]
}

# bats test_tags=unit
@test "real (non-dry-run) install actually writes .git/hooks/pre-commit in the fixture submodule" {
	[ ! -f "$FIXTURE_DIR/sub-tneai/.git/hooks/pre-commit" ]
	run "$SCRIPT" hooks -p "$FIXTURE_DIR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"installed: sub-tneai"* ]]
	[ -f "$FIXTURE_DIR/sub-tneai/.git/hooks/pre-commit" ]
	grep -q "pre-commit.com" "$FIXTURE_DIR/sub-tneai/.git/hooks/pre-commit"
	# extern-org and no-config submodules must remain untouched
	[ ! -f "$FIXTURE_DIR/sub-extern/.git/hooks/pre-commit" ]
	[ ! -f "$FIXTURE_DIR/sub-tneai-noconfig/.git/hooks/pre-commit" ]
}

# bats test_tags=unit
@test "real install is idempotent — second run without -f reports already installed, does not fail" {
	"$SCRIPT" hooks -p "$FIXTURE_DIR" >/dev/null
	run "$SCRIPT" hooks -p "$FIXTURE_DIR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"already installed"* ]]
}
