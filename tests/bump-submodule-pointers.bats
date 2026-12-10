#!/usr/bin/env bats
## bump-submodule-pointers.bats -- tests for bump-submodule-pointers.sh
## Fixture: umbrella -> mid (submodule) -> leaf (submodule of mid), plus flat
## submodule "flat". Every repo has a bare origin under $ROOT/origin.

setup() {
	BIN_DIR="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	SCRIPT="$BIN_DIR/bump-submodule-pointers.sh"
	ROOT="$(mktemp -d)"
	export GIT_CONFIG_GLOBAL="$ROOT/gitconfig"
	git config --global user.email t@example.com
	git config --global user.name tester
	git config --global init.defaultBranch main
	git config --global protocol.file.allow always
	# stub gh so no network: records the call
	mkdir -p "$ROOT/stubs"
	cat >"$ROOT/stubs/gh" <<-'EOF'
		#!/usr/bin/env bash
		echo "gh $*" >>"$GH_LOG"
		echo "https://example.invalid/pr/1"
	EOF
	chmod +x "$ROOT/stubs/gh"
	export GH_LOG="$ROOT/gh.log"
	export PATH="$ROOT/stubs:$PATH"
	mkorigin leaf
	mkorigin mid
	mkorigin flat
	mkorigin umb
	# mid contains leaf
	git clone -q "$ROOT/origin/mid.git" "$ROOT/w/mid"
	git -C "$ROOT/w/mid" submodule add -q "$ROOT/origin/leaf.git" leaf
	git -C "$ROOT/w/mid" commit -qm "add leaf"
	git -C "$ROOT/w/mid" push -q origin main
	# umb contains mid and flat
	git clone -q "$ROOT/origin/umb.git" "$ROOT/umb"
	git -C "$ROOT/umb" submodule add -q "$ROOT/origin/mid.git" mid
	git -C "$ROOT/umb" submodule add -q "$ROOT/origin/flat.git" flat
	git -C "$ROOT/umb" submodule update -q --init --recursive
	git -C "$ROOT/umb" commit -qm "add submodules"
	git -C "$ROOT/umb" push -q origin main
}

teardown() {
	rm -rf "$ROOT"
}

mkorigin() {
	git init -q --bare "$ROOT/origin/$1.git"
	git clone -q "$ROOT/origin/$1.git" "$ROOT/seed-$1" 2>/dev/null
	echo "$1" >"$ROOT/seed-$1/README"
	git -C "$ROOT/seed-$1" add README
	git -C "$ROOT/seed-$1" commit -qm "init $1"
	git -C "$ROOT/seed-$1" push -q origin main
}

# advance an upstream by one commit (via a scratch clone)
advance() {
	local name="$1" msg="${2:-upstream change}"
	rm -rf "$ROOT/adv-$name"
	git clone -q "$ROOT/origin/$name.git" "$ROOT/adv-$name"
	echo "$msg" >>"$ROOT/adv-$name/CHANGE"
	git -C "$ROOT/adv-$name" add CHANGE
	git -C "$ROOT/adv-$name" commit -qm "$msg"
	git -C "$ROOT/adv-$name" push -q origin main
}

bump() {
	run "$SCRIPT" "$@" -C "$ROOT/umb"
}

@test "-h prints usage and exits 0" {
	run "$SCRIPT" -h
	[ "$status" -eq 0 ]
	[[ "$output" == *"usage"* ]]
}

@test "non-git directory fails" {
	run "$SCRIPT" -C "$ROOT"
	[ "$status" -ne 0 ]
}

@test "no drift is a no-op, exit 0, no worktree or branch" {
	bump -y
	[ "$status" -eq 0 ]
	[[ "$output" == *"no drift"* ]]
	[ -z "$(git -C "$ROOT/umb" branch --list 'chore/bump-submodule-pointers*')" ]
	[ ! -e "$GH_LOG" ]
}

@test "dry run is the default, reports drift and writes nothing" {
	advance flat "flat moved"
	before="$(
		git -C "$ROOT/umb" status --porcelain=v1
		git -C "$ROOT/umb" branch -a
		git -C "$ROOT/umb" worktree list
	)"
	bump
	[ "$status" -eq 0 ]
	[[ "$output" == *"DRY RUN"* ]]
	[[ "$output" == *"flat"* ]]
	[[ "$output" == *"flat moved"* ]]
	after="$(
		git -C "$ROOT/umb" status --porcelain=v1
		git -C "$ROOT/umb" branch -a
		git -C "$ROOT/umb" worktree list
	)"
	[ "$before" = "$after" ]
	[ ! -e "$GH_LOG" ]
}

@test "dry run prints the per-submodule log of commits it would bump" {
	advance flat "flat one"
	advance flat "flat two"
	bump
	[[ "$output" == *"flat one"* ]]
	[[ "$output" == *"flat two"* ]]
}

@test "chain order is depth-first: leaf, then mid, then flat" {
	advance leaf "leaf moved"
	advance flat "flat moved"
	bump
	leaf_line="$(echo "$output" | grep -n 'mid/leaf' | head -1 | cut -d: -f1)"
	mid_line="$(echo "$output" | grep -nE '^\S*\s*mid\b' | head -1 | cut -d: -f1)"
	[ -n "$leaf_line" ]
	[ -n "$mid_line" ]
	[ "$leaf_line" -lt "$mid_line" ]
}

@test "a leaf-only change also bumps its parent (mid) in the umbrella" {
	advance leaf "leaf moved"
	bump -y
	[ "$status" -eq 0 ]
	new_leaf="$(git -C "$ROOT/origin/leaf.git" rev-parse main)"
	# umbrella branch records a new mid pointer
	br="$(git -C "$ROOT/origin/umb.git" for-each-ref --format='%(refname:short)' 'refs/heads/chore/bump-submodule-pointers*' | head -1)"
	[ -n "$br" ]
	mid_ptr="$(git -C "$ROOT/origin/umb.git" rev-parse "$br:mid")"
	[ "$mid_ptr" != "$(git -C "$ROOT/umb" rev-parse HEAD:mid)" ]
	# and mid's new commit points at the new leaf
	[ "$(git -C "$ROOT/origin/mid.git" rev-parse "$mid_ptr:leaf")" = "$new_leaf" ]
}

@test "-y creates one worktree branch, one commit, pushes, opens one PR" {
	advance flat "flat moved"
	bump -y
	[ "$status" -eq 0 ]
	[ "$(git -C "$ROOT/origin/umb.git" for-each-ref 'refs/heads/chore/bump-submodule-pointers*' | wc -l | tr -d ' ')" -eq 1 ]
	[ "$(grep -c 'pr create' "$GH_LOG")" -eq 1 ]
	run grep -E 'pr merge|--admin|auto' "$GH_LOG"
	[ "$status" -ne 0 ]
}

@test "-y never touches the main checkout or its branch" {
	advance flat "flat moved"
	head_before="$(git -C "$ROOT/umb" rev-parse HEAD)"
	bump -y
	[ "$head_before" = "$(git -C "$ROOT/umb" rev-parse HEAD)" ]
	[ "$(git -C "$ROOT/umb" rev-parse --abbrev-ref HEAD)" = "main" ]
}

@test "commit and PR carry no AI attribution" {
	advance flat "flat moved"
	bump -y
	br="$(git -C "$ROOT/origin/umb.git" for-each-ref --format='%(refname:short)' 'refs/heads/chore/bump-submodule-pointers*' | head -1)"
	msg="$(git -C "$ROOT/origin/umb.git" log -1 --format=%B "$br")"
	[[ "$msg" != *"Co-Authored-By"* ]]
	[[ "$msg" != *"Claude"* ]]
	run grep -iE 'claude|generated with|co-authored' "$GH_LOG"
	[ "$status" -ne 0 ]
}

@test "idempotent: second -y run after bump branch exists opens no second PR" {
	advance flat "flat moved"
	bump -y
	: >"$GH_LOG"
	bump -y
	[ "$status" -eq 0 ]
	[ "$(git -C "$ROOT/origin/umb.git" for-each-ref 'refs/heads/chore/bump-submodule-pointers*' | wc -l | tr -d ' ')" -eq 1 ]
	[ "$(grep -c 'pr create' "$GH_LOG" || true)" -eq 0 ]
}

@test "dry run is idempotent: two runs print the same report" {
	advance flat "flat moved"
	bump
	first="$output"
	bump
	[ "$first" = "$output" ]
}
