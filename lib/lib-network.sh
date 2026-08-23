#!/usr/bin/env bash
# lib-network.sh — distilled from src/lib/lib-network.sh
# Synced by: plugins/tne/scripts/sync-lib.sh
# Do NOT edit directly — run sync-lib.sh to update from src/lib/
#
# Functions: port_open
# Same interface as src/lib/lib-network.sh — zero monorepo dependencies.

port_open() {
	local host="${2:+$1}"
	local port="${2:-$1}"
	host="${host:-localhost}"
	nc -z "$host" "$port" 2>/dev/null
}
