#!/usr/bin/env bats
# shellcheck disable=SC2016
# Spotlight/AVG are disabled only by compass.sh (restored on --stop), never by install-ai.sh.

setup() { BIN="$BATS_TEST_DIRNAME/.."; }

@test "install-ai.sh does not call sys-optimize.sh" {
	run grep -n 'sys-optimize.sh"\? *optimize\|sys-optimize.sh" optimize' "$BIN/install-ai.sh"
	[ "$status" -ne 0 ]
}

@test "compass.sh sys_optimize/sys_restore call the configured script" {
	d="$(mktemp -d)"
	printf '#!/usr/bin/env bash\necho "$1" >> "%s/calls"\n' "$d" >"$d/so.sh"
	chmod +x "$d/so.sh"
	# Source only the sys_* helpers (never run --stop: it kills real service ports).
	awk '/^SYS_OPTIMIZE_SH=/{f=1} f{print} /^sys_restore\(\) \{/{r=1} r&&/^}/{exit}' "$BIN/compass.sh" >"$d/fn.sh"
	run bash -c '
		SCRIPT_DIR=/x; SYS_OPTIMIZE_SH="$1/so.sh"; log_warning() { :; }; sudo() { return 0; }
		source "$1/fn.sh"; sys_optimize; sys_restore; COMPASS_SYS_OPTIMIZE=false sys_optimize
	' _ "$d"
	[ "$status" -eq 0 ]
	[ "$(paste -sd, "$d/calls")" = "optimize,restore" ] || {
		cat "$d/calls"
		false
	}
}

@test "COMPASS_SYS_OPTIMIZE=false is honoured by the optimize path" {
	grep -q 'COMPASS_SYS_OPTIMIZE:-true' "$BIN/compass.sh"
	grep -q '"\$COMPASS_SYS_OPTIMIZE" == "true" \]\] || return 0' "$BIN/compass.sh"
}

@test "do_stop restores and startup optimizes" {
	run awk '/^do_stop\(\) \{/{f=1} f&&/^\tsys_restore$/{ok=1} f&&/^}/{exit} END{exit !ok}' "$BIN/compass.sh"
	[ "$status" -eq 0 ]
	grep -qx 'sys_optimize' "$BIN/compass.sh"
}
