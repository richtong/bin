#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Set up git-crypt encryption for ~/ws/data (tne-ai/data).
##
## Run once per machine. Requires interactive terminal for 1Password biometric.
## NOT called from install-ai.sh — run manually after install-ai.sh completes.
##
## What it does:
##   1. Verifies git-crypt is installed and ~/ws/data is a git repo
##   2. Initializes git-crypt default keyring if not already done
##   3. Exports the key and stores it in Finance vault (tne.ai account) as
##      "TNE Data Git Crypt Private Key" / field "key" (base64-encoded)
##   4. Verifies the round-trip: retrieve key → unlock → git-crypt status
##
## Key locations (per dot_bash_profile unlock block):
##   Sensitive (default keyring): op://$OP_VAULT_FINANCE/$OP_ITEM/key
##   General   (future -k general): op://$OP_VAULT_DEVOPS/<general key item>/key
##
## Encrypted directories (from ~/ws/data/.gitattributes):
##   fin/**  legal/**  hr/**  hr/people/**  hr/comp/**  hr/offer-letters/**  hr/offer-terms/**  hr/employees/**
##
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

DATA_DIR="${DATA_DIR:-$HOME/ws/data}"
OP_ACCOUNT="${OP_ACCOUNT:?set OP_ACCOUNT (1Password account) in your .envrc}"
OP_VAULT="${OP_VAULT:-${OP_VAULT_FINANCE:?set OP_VAULT_FINANCE}}"
OP_ITEM="${OP_ITEM:-TNE Data Git Crypt Private Key}"
TMPKEY="/tmp/tne-data-git-crypt-$$.key"

OPTIND=1
while getopts "hdvf" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Set up git-crypt encryption for ~/ws/data
			usage: $SCRIPTNAME [ flags ]
			flags:
			       -h help
			       -d $($DEBUGGING && echo "no ")debugging
			       -v $($VERBOSE && echo "not ")verbose
			       -f $($FORCE && echo "do not ")force re-init even if key already in 1Password
			NOTE: Requires interactive terminal (Touch ID / 1Password biometric).
			      Run manually — NOT called from install-ai.sh.
		EOF
		exit 0
		;;
	d)
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;&
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	*)
		echo "Unknown flag -$opt" >&2
		exit 1
		;;
	esac
done

if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-git.sh lib-install.sh lib-util.sh

# ── Preflight ─────────────────────────────────────────────────────────────────

if ! command -v git-crypt &>/dev/null; then
	log_error "git-crypt not installed — run install-ai.sh first"
	exit 1
fi

if ! git -C "$DATA_DIR" rev-parse --git-dir &>/dev/null; then
	log_error "$DATA_DIR is not a git repo — clone tne-ai/data first"
	exit 1
fi

if ! command -v op &>/dev/null; then
	log_error "1Password CLI (op) not installed — run install-1password.sh first"
	exit 1
fi

# ── Check if key already in 1Password ─────────────────────────────────────────

log_verbose "Checking $OP_VAULT vault / $OP_ITEM in account $OP_ACCOUNT"

EXISTING_KEY=$(op item get "$OP_ITEM" \
	--vault "$OP_VAULT" \
	--account "$OP_ACCOUNT" \
	--fields label=key 2>/dev/null || true)

if [[ -n "$EXISTING_KEY" ]] && ! $FORCE; then
	log_verbose "$OP_ITEM already exists in $OP_VAULT vault — skipping (use -f to force)"
	echo "✅ git-crypt key already in 1Password."
	exit 0
fi

# ── Init git-crypt (idempotent) ────────────────────────────────────────────────

log_verbose "Initializing git-crypt in $DATA_DIR"
(cd "$DATA_DIR" && git-crypt init 2>/dev/null) || true # "already initialized" is OK

# ── Export key ────────────────────────────────────────────────────────────────

log_verbose "Exporting default keyring"
trap 'rm -f "$TMPKEY"' EXIT

(cd "$DATA_DIR" && git-crypt export-key "$TMPKEY")

if [[ ! -s "$TMPKEY" ]]; then
	log_error "export-key produced empty file — aborting"
	exit 1
fi

# ── Store in 1Password ────────────────────────────────────────────────────────

log_verbose "Storing key in $OP_ACCOUNT / $OP_VAULT / $OP_ITEM"

if [[ -n "$EXISTING_KEY" ]] && $FORCE; then
	op item edit "$OP_ITEM" \
		--vault "$OP_VAULT" \
		--account "$OP_ACCOUNT" \
		"key[password]=$(base64 <"$TMPKEY")"
else
	op item create \
		--category "API Credential" \
		--title "$OP_ITEM" \
		--vault "$OP_VAULT" \
		--account "$OP_ACCOUNT" \
		"key[password]=$(base64 <"$TMPKEY")"
fi

# trap removes TMPKEY

# ── Verify round-trip ─────────────────────────────────────────────────────────

log_verbose "Verifying round-trip unlock"

RETRIEVED=$(op item get "$OP_ITEM" \
	--vault "$OP_VAULT" \
	--account "$OP_ACCOUNT" \
	--fields label=key)

if [[ -z "$RETRIEVED" ]]; then
	log_error "Could not retrieve key from 1Password after storing"
	exit 1
fi

git-crypt -C "$DATA_DIR" lock 2>/dev/null || true

if printf '%s' "$RETRIEVED" | base64 -d | git-crypt -C "$DATA_DIR" unlock - 2>/dev/null; then
	echo "✅ git-crypt unlock verified"
else
	log_error "Round-trip unlock FAILED — key may be corrupt"
	exit 1
fi

ENCRYPTED_COUNT=$(git-crypt -C "$DATA_DIR" status 2>/dev/null | grep -c "^encrypted:" || true)
echo "✅ $ENCRYPTED_COUNT files currently tracked as encrypted"

# ── Done ──────────────────────────────────────────────────────────────────────
cat <<-EOF

	✅ git-crypt initialized for $DATA_DIR

	Key stored at: op://$OP_VAULT/$OP_ITEM/key  (account: $OP_ACCOUNT)

	Unlock runs automatically on login via dot_bash_profile.
	To unlock manually: source ~/.bash_profile

EOF
