#!/usr/bin/env bash
# lib-debug.sh — distilled from src/lib/lib-debug.sh
# Synced by: plugins/tne/scripts/sync-lib.sh
# Do NOT edit directly — run sync-lib.sh to update from src/lib/
#
# Functions: log_message, log_verbose, log_debug, log_warning, die
# Same interface as src/lib/lib-debug.sh — zero monorepo dependencies.

VERBOSE="${VERBOSE:-false}"
DEBUGGING="${DEBUGGING:-false}"
SCRIPTNAME="${SCRIPTNAME:-$(basename "$0")}"

log_message() {
	# if localization exists use it
	if command -v gettext >/dev/null; then
		echo "$(gettext -s "$SCRIPTNAME"): $(gettext -s "$@")"
	else
		echo "$SCRIPTNAME: $*"
	fi
}

log_verbose() {
	if $VERBOSE; then
		# bashism to redirect to stderr (fd 2)
		log_message >&2 "$*"
	fi
}

log_debug() {
	if $DEBUGGING; then
		log_message >&2 "$*"
	fi
}

log_warning() {
	log_message "WARNING: $*" >&2
}
die() {
	log_message "ERROR: $*" >&2
	exit 1
}
