#!/usr/bin/env bats
bats_require_minimum_version 1.5.0

# sync-model.bats — behavioral test suite for sync-model.sh.
# Per r-cto-dev91: static (shellcheck, in pre-commit) + behavioral (bats) coverage.
#
# sync-model.sh (merged in bin#211) consolidated litellm-sync.sh, sync-lms.sh,
# sync-lls.sh, and install-lmstudio-model.sh into one entry point. Only generic
# blanket coverage existed before this file (tests/scripts-static.bats).
#
# These are UNIT tests — no real network, no real `lms`/`op`/live provider APIs.
# We mock external commands via PATH-prepended fake scripts (see setup()) and
# override SCRIPT_DIR to a fixture directory whose include.sh stubs out
# source_lib and every lib-*.sh function sync-model.sh calls (log_verbose,
# util_gpu_memory, config_upsert_yaml, ai_resolve_model_names, ...). Because
# sync-model.sh has no keys/api-keys.yaml/live services in this harness, the
# cloud-provider-discovery code paths all take their "key not set"/"not
# reachable" early-return branches — safe by construction, not something this
# suite has to police test-by-test.
#
# Run:  bats tests/sync-model.bats --filter-tags unit
# Make: make test

setup() {
	SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
	MODEL_SYNC="$SCRIPT_DIR/sync-model.sh"

	TEST_TMP="$(mktemp -d)"
	FIXTURE_DIR="$TEST_TMP/fixture"
	MOCK_BIN="$TEST_TMP/mockbin"
	mkdir -p "$FIXTURE_DIR" "$MOCK_BIN"

	# Fake LITELLM_CFG — sync-model.sh exits 1 immediately if this is missing.
	LITELLM_CFG="$TEST_TMP/config.yaml"
	cat >"$LITELLM_CFG" <<-'EOF'
		model_list: []
	EOF

	MODEL_CACHE="$TEST_TMP/model-cache.env"

	# ── fixture include.sh: stubs source_lib + every lib-*.sh function
	#    sync-model.sh calls, so the real ~/ws/git/src/lib libraries are never
	#    touched. util_gpu_memory/util_disk_used are overridable per-test via
	#    MOCK_GPU_MEMORY / MOCK_DISK_USED env vars.
	cat >"$FIXTURE_DIR/include.sh" <<-'EOF'
		source_lib() { :; }
		log_verbose() { if [[ "${VERBOSE:-false}" == "true" ]]; then echo "[verbose] $*" >&2; fi; }
		log_warning() { echo "[warning] $*" >&2; }
		log_debug() { :; }
		log_error() { echo "[error] $*" >&2; }
		util_gpu_memory() { echo "${MOCK_GPU_MEMORY:-16}"; }
		util_disk_used() { echo "${MOCK_DISK_USED:-10}"; }
		config_upsert_yaml() { :; }
		ai_resolve_model_names() { :; }
	EOF

	export SCRIPT_DIR="$FIXTURE_DIR"
	export LITELLM_CFG MODEL_CACHE
	export PATH="$MOCK_BIN:$PATH"
	# Hermetic disk gate: sync-model.sh skips downloads when the real disk has
	# less than DISK_FREE_MIN_GB (default 20) free, so results would depend on
	# the machine running the suite. Pin the floor to 0; tests of the guard
	# itself override it.
	export DISK_FREE_MIN_GB=0
	# no cloud provider keys set anywhere in this suite — cloud discovery
	# functions all take their "key not set" early-return branch.

	# Baseline `lms` mock — this machine may have a real LM Studio CLI on
	# PATH; without a mock ahead of it, tests would drive the developer's
	# actual local model store. Individual tests overwrite $MOCK_BIN/lms
	# with more specific behavior where needed.
	cat >"$MOCK_BIN/lms" <<-'EOF'
		#!/usr/bin/env bash
		case "$1" in
		ls) if [[ "$2" == "--json" ]]; then echo "[]"; else printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'; fi ;;
		get) exit 0 ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"
}

teardown() {
	rm -rf "$TEST_TMP"
}

# ── static hygiene ────────────────────────────────────────────────────────────

# bats test_tags=unit
@test "sync-model.sh is executable" {
	[ -x "$MODEL_SYNC" ]
}

# bats test_tags=unit
@test "sync-model.sh has a bash shebang" {
	head -1 "$MODEL_SYNC" | grep -qE 'env bash|/bin/bash'
}

# bats test_tags=unit
@test "sync-model.sh parses (bash -n)" {
	run bash -n "$MODEL_SYNC"
	[ "$status" -eq 0 ]
}

# ── -h help ───────────────────────────────────────────────────────────────────

# bats test_tags=unit
@test "-h prints usage and exits 0" {
	run "$MODEL_SYNC" -h
	[ "$status" -eq 0 ]
	[[ "$output" == *"Sync LiteLLM"* ]]
	[[ "$output" == *"usage:"* ]]
}

# bats test_tags=unit
@test "-h documents -L local-only and -n no-download flags" {
	run "$MODEL_SYNC" -h
	[ "$status" -eq 0 ]
	[[ "$output" == *"-L"* ]]
	[[ "$output" == *"-n"* ]]
}

# bats test_tags=unit
@test "-h documents -e evict-to-free-space flag next to DISK_FREE_MIN_GB/-k" {
	run "$MODEL_SYNC" -h
	[ "$status" -eq 0 ]
	[[ "$output" == *"-e"* ]]
	[[ "$output" == *"evict"* ]]
}

# ── sanity: sources cleanly against a fully-mocked environment ────────────────

# bats test_tags=unit
@test "sync-model.sh sources libs without error against mocked include.sh" {
	# -L -n (local-only, no-download) is the cheapest full run that exercises
	# the local-provider sync path end to end against a fully-mocked lms CLI.
	run "$MODEL_SYNC" -L -n
	[ "$status" -eq 0 ]
}

# ── -L (local-only) flag parsing ───────────────────────────────────────────────

# bats test_tags=unit
@test "-L skips cloud sync: MODEL_CACHE is not written" {
	run "$MODEL_SYNC" -L -n
	[ "$status" -eq 0 ]
	[ ! -e "$MODEL_CACHE" ]
}

# bats test_tags=unit
@test "without -L, cloud sync runs: MODEL_CACHE is written" {
	run "$MODEL_SYNC" -n
	[ "$status" -eq 0 ]
	[ -e "$MODEL_CACHE" ]
	grep -q "AI_MODEL_DASHSCOPE_LATEST" "$MODEL_CACHE"
}

# ── no-download flag (-n) prevents `lms get` ──────────────────────────────────

# bats test_tags=unit
@test "-n prevents lms get from being invoked" {
	MARKER="$TEST_TMP/lms-get-called"
	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls) if [[ "\$2" == "--json" ]]; then echo "[]"; else printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'; fi ;;
		get) echo called >>"$MARKER" ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -n
	[ "$status" -eq 0 ]
	[ ! -e "$MARKER" ]
}

# bats test_tags=unit
@test "download enabled (default) invokes lms get" {
	MARKER="$TEST_TMP/lms-get-called"
	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls) if [[ "\$2" == "--json" ]]; then echo "[]"; else printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'; fi ;;
		get) echo called >>"$MARKER" ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L
	[ "$status" -eq 0 ]
	[ -e "$MARKER" ]
}

# bats test_tags=unit
@test "free-disk floor above available space skips lms get" {
	MARKER="$TEST_TMP/lms-get-called"
	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls) if [[ "\$2" == "--json" ]]; then echo "[]"; else printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'; fi ;;
		get) echo called >>"$MARKER" ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	# No machine has 99999 GB free, so the guard must trip on any host.
	DISK_FREE_MIN_GB=99999 MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L
	[ "$status" -eq 0 ]
	[ ! -e "$MARKER" ]
}

# ── _lms_fits verdict parsing (via lms load --estimate-only) ──────────────────
# sync-model.sh's _lms_fits parses the last non-blank line of `lms load
# --estimate-only` output into a fit/no-fit verdict. There are exactly three
# known verdict strings (see the comment above _lms_fits in sync-model.sh);
# exercise all three through the real _lms_action/_download_local_lms call
# path and assert on the verbose trace it leaves behind.

_run_with_verdict() {
	local verdict="$1"
	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls) if [[ "\$2" == "--json" ]]; then echo "[]"; else printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'; fi ;;
		get) exit 0 ;;
		load) echo "$verdict" ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"
	MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -v
}

# bats test_tags=unit
@test "_lms_fits: 'may be loaded' verdict is treated as fitting" {
	_run_with_verdict "Estimate: This model may be loaded based on your resource guardrails settings."
	[ "$status" -eq 0 ]
	[[ "$output" == *"fits at context"* ]]
	[[ "$output" != *"does not fit"* ]]
}

# bats test_tags=unit
@test "_lms_fits: 'will be loaded' verdict is treated as fitting" {
	_run_with_verdict "Estimate: This model will be loaded based on your resource guardrails settings."
	[ "$status" -eq 0 ]
	[[ "$output" == *"fits at context"* ]]
	[[ "$output" != *"does not fit"* ]]
}

# bats test_tags=unit
@test "_lms_fits: 'will fail to load' verdict is treated as not fitting" {
	_run_with_verdict "Estimate: This model will fail to load based on your resource guardrails settings."
	[ "$status" -eq 0 ]
	[[ "$output" == *"does not fit"* ]]
}

# ── tier selection via util_gpu_memory (-a automatic-by-memory, default on) ───
# NOTE: per-tier INCLUDE_XSMALL/SMALL/MEDIUM/LARGE/XLARGE pre-filtering was
# removed in 1e8a7e6 (replaced hardcoded LM Studio model tiers with live
# catalog autodiscovery). AUTOMATIC_BY_MEMORY is now only a coarse
# skip-everything guard for machines under 8GB — see the guard test below.

# bats test_tags=unit
@test "tier selection: machines with >=8GB do not trigger the skip-everything guard" {
	MOCK_GPU_MEMORY=15 run "$MODEL_SYNC" -L -v
	[ "$status" -eq 0 ]
	[[ "$output" != *"skipping all local LM Studio families"* ]]
}

# bats test_tags=unit
@test "tier selection: machines under 8GB trigger the skip-everything guard" {
	MOCK_GPU_MEMORY=7 run "$MODEL_SYNC" -L -v
	[ "$status" -eq 0 ]
	[[ "$output" == *"skipping all local LM Studio families"* ]]
}

# ── evict-to-free-space (_lms_free_space_for_download) ────────────────────────
# MOCK_DISK_USED is a static env var read by the fixture's util_disk_used
# stub, so it never reflects the mock `lms unload` calls below — these tests
# assert on *what gets evicted and in what order* (via the unload-call log),
# not on the cap actually clearing, since that would require a stateful disk
# mock. The "still over cap after one pass -> falls back to skip" behavior is
# exactly what a static MOCK_DISK_USED exercises for free.

# bats test_tags=unit
@test "over cap: evicts non-canonical family model before skipping (default EVICT_TO_FREE_SPACE=true)" {
	UNLOAD_LOG="$TEST_TMP/unload-calls"
	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls)
			if [[ "\$2" == "--json" ]]; then
				cat <<-JSON
					[
					  {"modelKey":"zai-org/glm-legacy","path":"zai-org/glm-legacy","sizeBytes":5000000000},
					  {"modelKey":"qwen/qwen2.5","path":"qwen/qwen2.5","sizeBytes":3000000000}
					]
				JSON
			else
				printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'
			fi
			;;
		get) exit 0 ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) echo "unload \$2" >>"$UNLOAD_LOG"; exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_DISK_USED=95 MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -v
	[ "$status" -eq 0 ]
	[[ "$output" == *"attempting proactive eviction"* ]]
	[[ "$output" == *"evicting non-canonical model zai-org/glm-legacy"* ]]
	[ -e "$UNLOAD_LOG" ]
	grep -q "zai-org/glm-legacy" "$UNLOAD_LOG"
	# still over cap after the (static-mock) pass -> falls back to skip, no loop
	[[ "$output" == *"still over cap"* ]]
	[[ "$output" == *"falling back to skip"* ]]
}

# bats test_tags=unit
@test "over cap: tier (b) keeps the higher-value MoE/QAT/20-40B variant, not just the newest mtime" {
	UNLOAD_LOG="$TEST_TMP/unload-calls"
	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls)
			if [[ "\$2" == "--json" ]]; then
				cat <<-JSON
					[
					  {"modelKey":"qwen/qwen3.6-27b","path":"qwen/qwen3.6-27b","sizeBytes":15000000000},
					  {"modelKey":"qwen/qwen3.6-35b-a3b","path":"qwen/qwen3.6-35b-a3b","sizeBytes":19000000000}
					]
				JSON
			else
				printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'
			fi
			;;
		get) exit 0 ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) echo "unload \$2" >>"$UNLOAD_LOG"; exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_DISK_USED=95 MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -v
	[ "$status" -eq 0 ]
	# 35b-a3b is MoE (+2) and in the 20-40B sweet spot (+4) = score 6, beating
	# the plain dense 27b's score of 4 — kept even though it isn't older/newer
	# by any mtime signal (both paths are absent in the sandbox, mtime=0 tie).
	[[ "$output" == *"evicting redundant 'qwen' variant qwen/qwen3.6-27b"* ]]
	[[ "$output" == *"keeping best-value qwen/qwen3.6-35b-a3b (score=6)"* ]]
	grep -q "qwen/qwen3.6-27b" "$UNLOAD_LOG"
	run ! grep -q "qwen/qwen3.6-35b-a3b" "$UNLOAD_LOG"
}

# bats test_tags=unit
@test "over cap with -e: eviction is skipped entirely, old skip-only behavior preserved" {
	UNLOAD_LOG="$TEST_TMP/unload-calls"
	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls)
			if [[ "\$2" == "--json" ]]; then
				echo '[{"modelKey":"zai-org/glm-legacy","path":"zai-org/glm-legacy","sizeBytes":5000000000}]'
			else
				printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'
			fi
			;;
		get) exit 0 ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) echo "unload \$2" >>"$UNLOAD_LOG"; exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_DISK_USED=95 MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -v -e
	[ "$status" -eq 0 ]
	[[ "$output" != *"attempting proactive eviction"* ]]
	[ ! -e "$UNLOAD_LOG" ]
	[[ "$output" == *"skipping"* ]]
}

# ── -D actually deletes evicted models from disk (not just unload) ──────────

# bats test_tags=unit
@test "over cap with default -D: evicted model's on-disk weights are actually rm -rf'd" {
	FAKE_MODELS_DIR="$TEST_TMP/lms-models"
	mkdir -p "$FAKE_MODELS_DIR/zai-org/glm-legacy"
	echo "fake weight bytes" >"$FAKE_MODELS_DIR/zai-org/glm-legacy/model.gguf"

	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls)
			if [[ "\$2" == "--json" ]]; then
				echo '[{"modelKey":"zai-org/glm-legacy","path":"zai-org/glm-legacy","sizeBytes":5000000000}]'
			else
				printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'
			fi
			;;
		get) exit 0 ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_DISK_USED=95 MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -v -x "$FAKE_MODELS_DIR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"zai-org/glm-legacy: deleted"* ]]
	[[ "$output" == *"/zai-org/glm-legacy from disk"* ]]
	[ ! -e "$FAKE_MODELS_DIR/zai-org/glm-legacy" ]
}

# bats test_tags=unit
@test "over cap with default -D: falls back to size-fingerprint match when .path is just a copy of modelKey (real-world lms bug)" {
	FAKE_MODELS_DIR="$TEST_TMP/lms-models"
	# Real on-disk layout: publisher-folder + HuggingFace-repo-style name that
	# bears no naming relationship to modelKey — this is what real LM Studio
	# installs actually look like, unlike the .path-matches-modelKey fixture
	# used in the fast-path test above.
	mkdir -p "$FAKE_MODELS_DIR/lmstudio-community/GLM-Legacy-Real-GGUF"
	head -c 5000000000 /dev/zero >"$FAKE_MODELS_DIR/lmstudio-community/GLM-Legacy-Real-GGUF/model.gguf"

	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls)
			if [[ "\$2" == "--json" ]]; then
				# .path here mirrors real-world lms behavior: identical to
				# .modelKey, NOT a real relative directory.
				echo '[{"modelKey":"zai-org/glm-legacy","path":"zai-org/glm-legacy","sizeBytes":5000000000}]'
			else
				printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'
			fi
			;;
		get) exit 0 ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_DISK_USED=95 MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -v -x "$FAKE_MODELS_DIR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"zai-org/glm-legacy: deleted"* ]]
	[ ! -e "$FAKE_MODELS_DIR/lmstudio-community/GLM-Legacy-Real-GGUF" ]
}

# bats test_tags=unit
@test "over cap with -D: evicted model is unloaded but left on disk" {
	FAKE_MODELS_DIR="$TEST_TMP/lms-models"
	mkdir -p "$FAKE_MODELS_DIR/zai-org/glm-legacy"
	echo "fake weight bytes" >"$FAKE_MODELS_DIR/zai-org/glm-legacy/model.gguf"

	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls)
			if [[ "\$2" == "--json" ]]; then
				echo '[{"modelKey":"zai-org/glm-legacy","path":"zai-org/glm-legacy","sizeBytes":5000000000}]'
			else
				printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'
			fi
			;;
		get) exit 0 ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_DISK_USED=95 MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -v -x "$FAKE_MODELS_DIR" -D
	[ "$status" -eq 0 ]
	[[ "$output" == *"unloaded but not deleted from disk (-D disabled)"* ]]
	[ -e "$FAKE_MODELS_DIR/zai-org/glm-legacy/model.gguf" ]
}

# bats test_tags=unit
@test "_lms_delete_from_disk refuses to delete a path that escapes LMS_MODELS_DIR" {
	FAKE_MODELS_DIR="$TEST_TMP/lms-models"
	OUTSIDE_DIR="$TEST_TMP/outside-victim"
	mkdir -p "$FAKE_MODELS_DIR" "$OUTSIDE_DIR"
	echo "do not delete me" >"$OUTSIDE_DIR/precious.txt"

	cat >"$MOCK_BIN/lms" <<-EOF
		#!/usr/bin/env bash
		case "\$1" in
		ls)
			if [[ "\$2" == "--json" ]]; then
				echo '[{"modelKey":"evil/traversal","path":"../outside-victim","sizeBytes":5000000000}]'
			else
				printf 'vendor/mock-model  1.0  GGUF  4.20  GB\n'
			fi
			;;
		get) exit 0 ;;
		load) echo "Estimate: This model may be loaded based on your resource guardrails settings." ;;
		unload) exit 0 ;;
		*) exit 0 ;;
		esac
	EOF
	chmod +x "$MOCK_BIN/lms"

	MOCK_DISK_USED=95 MOCK_GPU_MEMORY=8 run "$MODEL_SYNC" -L -v -x "$FAKE_MODELS_DIR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"refusing to delete"* ]]
	[ -e "$OUTSIDE_DIR/precious.txt" ]
}

# ── CLIProxyAPI sync: custom_llm_provider pin ──────────────────────────────────
# Regression coverage for the litellm reroute-to-real-OpenAI bug: without
# custom_llm_provider: openai pinned in litellm_params, litellm silently
# ignores our api_base for model names it recognises (e.g. gpt-5.x) and
# 404s against the real OpenAI endpoint instead of cliproxyapi.

# bats test_tags=unit
@test "CLIProxyAPI sync pins custom_llm_provider: openai on new model entries" {
	# shellcheck disable=SC2030,SC2031  # each @test runs in its own bats subshell
	export CLIPROXYAPI_KEY="mock-cliproxy-key"

	cat >"$MOCK_BIN/nc" <<-'EOF'
		#!/usr/bin/env bash
		# -z localhost <port>: report the CLIProxyAPI port as open.
		exit 0
	EOF
	chmod +x "$MOCK_BIN/nc"

	cat >"$MOCK_BIN/curl" <<-'EOF'
		#!/usr/bin/env bash
		for a in "$@"; do
			if [[ "$a" == *"/v1/models" ]]; then
				printf '%s\n' '{"data":[{"id":"gpt-5.5"}]}'
				echo "200"
				exit 0
			fi
		done
		exit 1
	EOF
	chmod +x "$MOCK_BIN/curl"

	run "$MODEL_SYNC" -n
	[ "$status" -eq 0 ]

	run yq -r '.model_list[] | select(.model_name == "gpt-5.5") | .litellm_params.custom_llm_provider' "$LITELLM_CFG"
	[ "$status" -eq 0 ]
	[ "$output" = "openai" ]
}

# bats test_tags=unit
@test "CLIProxyAPI sync is skipped when CLIPROXYAPI_KEY is unset" {
	unset CLIPROXYAPI_KEY

	cat >"$MOCK_BIN/nc" <<-'EOF'
		#!/usr/bin/env bash
		exit 0
	EOF
	chmod +x "$MOCK_BIN/nc"

	run "$MODEL_SYNC" -n -v
	[ "$status" -eq 0 ]
	[[ "$output" == *"CLIProxyAPI not running or key not set"* ]]

	run yq -r '[.model_list[].litellm_params.api_base | select(. == "http://localhost:8317")] | length' "$LITELLM_CFG"
	[ "$status" -eq 0 ]
	[ "$output" = "0" ]
}

# bats test_tags=unit
@test "CLIProxyAPI sync prunes entries no longer in the live catalog" {
	# shellcheck disable=SC2030,SC2031  # each @test runs in its own bats subshell
	export CLIPROXYAPI_KEY="mock-cliproxy-key"

	# Seed a stale entry (gpt-5.5) that the live /v1/models below no longer
	# reports — the add-only upsert loop never removed it, so before this fix
	# it would survive syncs forever.
	yq -i '.model_list += [{"model_name":"gpt-5.5","litellm_params":{"model":"openai/gpt-5.5","api_base":"http://localhost:8317","api_key":"os.environ/CLIPROXYAPI_KEY","custom_llm_provider":"openai"}}]' "$LITELLM_CFG"

	cat >"$MOCK_BIN/nc" <<-'EOF'
		#!/usr/bin/env bash
		exit 0
	EOF
	chmod +x "$MOCK_BIN/nc"

	cat >"$MOCK_BIN/curl" <<-'EOF'
		#!/usr/bin/env bash
		for a in "$@"; do
			if [[ "$a" == *"/v1/models" ]]; then
				printf '%s\n' '{"data":[{"id":"gpt-5.6-sol"}]}'
				echo "200"
				exit 0
			fi
		done
		exit 1
	EOF
	chmod +x "$MOCK_BIN/curl"

	run "$MODEL_SYNC" -n
	[ "$status" -eq 0 ]

	run yq -r '[.model_list[] | select(.model_name == "gpt-5.5")] | length' "$LITELLM_CFG"
	[ "$status" -eq 0 ]
	[ "$output" = "0" ]

	run yq -r '.model_list[] | select(.model_name == "gpt-5.6-sol") | .litellm_params.custom_llm_provider' "$LITELLM_CFG"
	[ "$status" -eq 0 ]
	[ "$output" = "openai" ]
}

# ── self-start local backends ──────────────────────────────────────────────

# bats test_tags=unit
@test "cliproxyapi self-start: sync-model.sh invokes start-cliproxyapi.sh when the port is closed" {
	# shellcheck disable=SC2030,SC2031  # each @test runs in its own bats subshell
	export CLIPROXYAPI_KEY="mock-cliproxy-key"

	MARKER="$TEST_TMP/cliproxyapi-started"
	cat >"$MOCK_BIN/start-cliproxyapi.sh" <<-EOF
		#!/usr/bin/env bash
		touch "$MARKER"
	EOF
	chmod +x "$MOCK_BIN/start-cliproxyapi.sh"
	export START_CLIPROXYAPI="$MOCK_BIN/start-cliproxyapi.sh"

	cat >"$MOCK_BIN/nc" <<-'EOF'
		#!/usr/bin/env bash
		# Always report the port closed — proves sync-model.sh doesn't just
		# skip cliproxyapi sync when it isn't already running.
		exit 1
	EOF
	chmod +x "$MOCK_BIN/nc"

	# Avoid a real 15s wait: the port never opens in this test (mock start
	# script is a no-op), so the poll loop always runs to its cap.
	cat >"$MOCK_BIN/sleep" <<-'EOF'
		#!/usr/bin/env bash
		exit 0
	EOF
	chmod +x "$MOCK_BIN/sleep"

	run "$MODEL_SYNC" -n -v
	[ "$status" -eq 0 ]
	[ -e "$MARKER" ]
}

# bats test_tags=unit
@test "Ollama discovery is skipped by default (OLLAMA_ENABLED unset)" {
	LIB_DIR="$TEST_TMP/lib"
	mkdir -p "$LIB_DIR"
	cat >"$LIB_DIR/api-keys.yaml" <<-'EOF'
		OLLAMA_BASE_URL:
		  models_url: http://localhost:11434/v1/models
		  models_auth: none
		  litellm_model_prefix: "ollama/"
		  litellm_name_prefix: "lls/"
		  litellm_base: http://localhost:11434
		  optional: true
		  discover_all: true
	EOF
	export LIB_DIR

	run "$MODEL_SYNC" -n -v
	[ "$status" -eq 0 ]
	[[ "$output" == *"Ollama disabled by default"* ]]
	[[ "$output" != *"OLLAMA_BASE_URL — not reachable, skipping"* ]]
}

# bats test_tags=unit
@test "Ollama discovery runs when OLLAMA_ENABLED=true" {
	LIB_DIR="$TEST_TMP/lib"
	mkdir -p "$LIB_DIR"
	cat >"$LIB_DIR/api-keys.yaml" <<-'EOF'
		OLLAMA_BASE_URL:
		  models_url: http://localhost:11434/v1/models
		  models_auth: none
		  litellm_model_prefix: "ollama/"
		  litellm_name_prefix: "lls/"
		  litellm_base: http://localhost:11434
		  optional: true
		  discover_all: true
	EOF
	export LIB_DIR
	export OLLAMA_ENABLED=true

	cat >"$MOCK_BIN/curl" <<-'EOF'
		#!/usr/bin/env bash
		exit 1
	EOF
	chmod +x "$MOCK_BIN/curl"

	run "$MODEL_SYNC" -n -v
	[ "$status" -eq 0 ]
	[[ "$output" == *"OLLAMA_BASE_URL — not reachable, skipping"* ]]
}
