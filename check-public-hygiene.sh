#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Pre-commit guard: fail if staged files hardcode a 1Password vault or a private
## address. Vault names and emails belong in the user's .envrc, never in the repo.
## Extra regexes come from PUBLIC_GUARD_PATTERN (set it in .envrc, not here).
##
##@author Rich Tong
##@returns 0 if clean, 1 if any file matches
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"

# op://<vault>/ where the vault is a literal name, not $VAR, ${VAR} or <placeholder>
OP_LITERAL='op://[A-Za-z0-9][A-Za-z0-9 _.-]*/'
PATTERN="${OP_LITERAL}${PUBLIC_GUARD_PATTERN:+|$PUBLIC_GUARD_PATTERN}"
status=0
for f in "$@"; do
	# the guard and its test describe the patterns, so they are exempt
	case "$f" in check-public-hygiene.sh | tests/public-hygiene.bats | tests/public-readiness.bats) continue ;; esac
	[[ -f "$f" ]] || continue
	if grep -nIE -- "$PATTERN" "$f" | grep -vE 'op://(example|vault|<)' >&2; then
		echo "$SCRIPTNAME: $f hardcodes a vault or private address; use an env var" >&2
		status=1
	fi
done
exit "$status"
