#!/usr/bin/env bash
##
## install-apple-codesigning.sh — provision Apple Developer codesigning secrets
##
## Populates the "Apple Developer Codesigning Dev" item in the 1Password DevOps
## vault with the 5 secrets required by electron-builder (yarn build:mwl):
##
##   APPLE_ID                    — Apple ID email
##   APPLE_APP_SPECIFIC_PASSWORD — app-specific password from appleid.apple.com
##   APPLE_TEAM_ID               — 10-char Team ID (OU in cert subject)
##   CSC_LINK                    — base64-encoded PKCS#12 export of Developer ID cert
##   CSC_KEY_PASSWORD            — password chosen when exporting the p12
##
## Prerequisites:
##   - op CLI (1Password CLI v2+) installed and authenticated
##   - Valid "Developer ID Application" cert in macOS Keychain (not expired)
##   - Apple account with App-Specific Passwords enabled (2FA required)
##   - Enrolled in Apple Developer Program ($99/yr) at developer.apple.com
##
## Usage:
##   bash install-apple-codesigning.sh              # interactive provisioning
##   bash install-apple-codesigning.sh --check      # audit only — no writes
##   bash install-apple-codesigning.sh --ci         # CI mode — read from env vars
##   bash install-apple-codesigning.sh --renew-cert # print cert renewal walkthrough
##
## ── CERT RENEWAL WALKTHROUGH ─────────────────────────────────────────────────
##
## Run once when your Developer ID Application cert is expired or missing.
## Requires: macOS + Safari/Chrome, Keychain Access, developer.apple.com login.
## Takes about 10 minutes.
##
## STEP 1 — Create a Certificate Signing Request (CSR) via Terminal
##
##   openssl req -new -newkey rsa:2048 -nodes \
##     -keyout ~/Desktop/apple-dev-id.key \
##     -out    ~/Desktop/apple-dev-id.csr \
##     -subj "/emailAddress=YOUR_APPLE_ID/CN=YOUR NAME/C=US"
##
##   (Replace YOUR_APPLE_ID and YOUR NAME. The key stays local — never upload it.)
##   Alternatively use Keychain Access GUI:
##     Keychain Access → Certificate Assistant → Request a Certificate From a CA
##     → Saved to disk → Common Name: your name, CA Email: blank → Save to Desktop
##
## STEP 2 — Submit the CSR to Apple
##
##   1. Go to: https://developer.apple.com/account/resources/certificates/add
##   2. Under "Software", choose "Developer ID Application"
##      (NOT "Apple Distribution" — that is App Store only)
##   3. Click Continue
##   4. Upload the .csr file from your Desktop
##   5. Click Continue → Download the resulting .cer file (save to Desktop)
##
## STEP 3 — Install the cert into your login Keychain
##
##   # Double-click the .cer file, OR run:
##   security import ~/Desktop/developerID_application.cer \
##     -k ~/Library/Keychains/login.keychain-db
##
##   # Verify it appears (should show SHA-1 hash + "Developer ID Application: Name (TEAMID)"):
##   security find-identity -v -p codesigning | grep "Developer ID"
##
## STEP 4 — (If you used openssl) Import the private key
##
##   # If you used Keychain Access GUI in Step 1, skip this — key is already there.
##   # If you used the openssl command above, import the key:
##   security import ~/Desktop/apple-dev-id.key \
##     -k ~/Library/Keychains/login.keychain-db \
##     -A   # allow all apps to access (needed for security export later)
##
##   # Confirm private key is paired with cert:
##   security find-identity -v -p codesigning | grep "Developer ID"
##   # Must show "1 valid identity" — if it says "(CSSMERR_TP_NOT_TRUSTED)" the
##   # cert and key are not paired; re-import the key with -A flag.
##
## STEP 5 — Clean up Desktop files
##
##   rm ~/Desktop/apple-dev-id.key  # private key — do not keep lying around
##   rm ~/Desktop/apple-dev-id.csr
##   rm ~/Desktop/developerID_application.cer
##
## STEP 6 — Enable App-Specific Password for notarization
##
##   1. Go to: https://appleid.apple.com
##   2. Sign in → Sign-In & Security → App-Specific Passwords → Generate
##   3. Label it "pomatez-notarization" (or similar)
##   4. Copy the xxxx-xxxx-xxxx-xxxx password — you will enter it below
##
## STEP 7 — Run this script to store everything in 1Password
##
##   bash install-apple-codesigning.sh
##
##   The script will:
##     a) Pull APPLE_ID from the existing "Apple" 1Password item automatically
##     b) Prompt for the app-specific password from Step 6
##     c) Auto-detect your APPLE_TEAM_ID from the cert OU field
##     d) Export the cert as a base64 p12 (prompts for an export password)
##     e) Write all 5 secrets to "Apple Developer Codesigning Dev" in DevOps vault
##
## STEP 8 — Push secrets to GitHub Actions (for CI DMG builds)
##
##   cd $WS_DIR/git/src/extern/pomatez
##   bash $WS_DIR/git/src/bin/install-apple-codesigning.sh --check  # verify first
##   # Then follow the op run / gh secret set one-liner printed at end of --check
##
## ── END CERT RENEWAL WALKTHROUGH ─────────────────────────────────────────────
##
## r-cto-dev125: no manual drag-and-drop; all steps are scriptable.
##
set -euo pipefail

ITEM_NAME="Apple Developer Codesigning Dev"
VAULT="DevOps"
CHECK_ONLY=false
CI_MODE=false
RENEW_CERT=false

for arg in "$@"; do
	case "$arg" in
	--check) CHECK_ONLY=true ;;
	--ci) CI_MODE=true ;;
	--renew-cert) RENEW_CERT=true ;;
	esac
done

# Print the renewal walkthrough and exit
if $RENEW_CERT; then
	sed -n '/── CERT RENEWAL WALKTHROUGH/,/── END CERT RENEWAL WALKTHROUGH/p' "$0" |
		sed 's/^## \{0,3\}//' | sed 's/^##$//'
	exit 0
fi

log() { echo "▶ $*" >&2; }
warn() { echo "⚠ $*" >&2; }
die() {
	echo "✗ $*" >&2
	exit 1
}

require_op() {
	command -v op >/dev/null 2>&1 || die "1Password CLI (op) not found. Install: brew install 1password-cli"
	op account list >/dev/null 2>&1 || die "Not signed in to 1Password. Run: op signin"
}

op_get_field() {
	op item get "$ITEM_NAME" --vault "$VAULT" --fields "$1" --reveal 2>/dev/null || true
}

prompt_secret() {
	local value
	read -r -s -p "$1: " value
	echo >&2
	echo "$value"
}

cert_identity() {
	security find-identity -v -p codesigning 2>/dev/null |
		grep "Developer ID Application" |
		head -1
}

require_op

log "Checking for item '$ITEM_NAME' in 1Password vault '$VAULT'..."

ITEM_EXISTS=false
op item get "$ITEM_NAME" --vault "$VAULT" >/dev/null 2>&1 && ITEM_EXISTS=true

MISSING_APPLE_ID=false
MISSING_APP_SPECIFIC_PASSWORD=false
MISSING_TEAM_ID=false
MISSING_CSC_LINK=false
MISSING_CSC_KEY_PASSWORD=false
ALL_PRESENT=true

check_field() {
	local label="$1" env_name="$2" var_name="$3" val
	if $ITEM_EXISTS; then
		val=$(op_get_field "$label")
		if [[ -n "$val" ]]; then
			log "  ✓ $env_name ($label) — present"
		else
			warn "  ✗ $env_name ($label) — missing"
			eval "$var_name=true"
			ALL_PRESENT=false
		fi
	else
		warn "  ✗ $env_name ($label) — item not created yet"
		eval "$var_name=true"
		ALL_PRESENT=false
	fi
}

check_field "apple id" "APPLE_ID" "MISSING_APPLE_ID"
check_field "app specific password" "APPLE_APP_SPECIFIC_PASSWORD" "MISSING_APP_SPECIFIC_PASSWORD"
check_field "team id" "APPLE_TEAM_ID" "MISSING_TEAM_ID"
check_field "certificate p12 base64" "CSC_LINK" "MISSING_CSC_LINK"
check_field "certificate password" "CSC_KEY_PASSWORD" "MISSING_CSC_KEY_PASSWORD"

if $ALL_PRESENT; then
	log "All 5 Apple codesigning secrets are present in 1Password. Nothing to do."
	exit 0
fi

if $CHECK_ONLY; then
	warn "Missing secrets detected. Re-run without --check to provision."
	exit 1
fi

log ""
log "Gathering values to populate missing secrets..."

# APPLE_ID
if $MISSING_APPLE_ID; then
	if $CI_MODE; then
		APPLE_ID="${APPLE_ID:-}"
		[[ -n "$APPLE_ID" ]] || die "CI mode: APPLE_ID env var required"
	else
		EXISTING=$(op item get "Apple" --fields appleId --reveal 2>/dev/null || true)
		if [[ -n "$EXISTING" ]]; then
			log "  Found Apple ID from 'Apple' item: $EXISTING"
			APPLE_ID="$EXISTING"
		else
			read -r -p "  Apple ID email: " APPLE_ID
		fi
	fi
else
	APPLE_ID=$(op_get_field "apple id")
fi

# APPLE_APP_SPECIFIC_PASSWORD
if $MISSING_APP_SPECIFIC_PASSWORD; then
	if $CI_MODE; then
		APP_SPECIFIC_PASSWORD="${APPLE_APP_SPECIFIC_PASSWORD:-}"
		[[ -n "$APP_SPECIFIC_PASSWORD" ]] || die "CI mode: APPLE_APP_SPECIFIC_PASSWORD env var required"
	else
		log "  Generate at: https://appleid.apple.com > Sign-In & Security > App-Specific Passwords"
		APP_SPECIFIC_PASSWORD=$(prompt_secret "  App-specific password (xxxx-xxxx-xxxx-xxxx)")
	fi
else
	APP_SPECIFIC_PASSWORD=$(op_get_field "app specific password")
fi

# APPLE_TEAM_ID — auto-detect from keychain cert subject OU
if $MISSING_TEAM_ID; then
	CERT_LINE=$(cert_identity)
	TEAM_ID_FROM_CERT=""
	if [[ -n "$CERT_LINE" ]]; then
		TEAM_ID_FROM_CERT=$(echo "$CERT_LINE" | grep -oE '\([A-Z0-9]{10}\)' | tr -d '()')
	fi

	if $CI_MODE; then
		APPLE_TEAM_ID="${APPLE_TEAM_ID:-$TEAM_ID_FROM_CERT}"
		[[ -n "$APPLE_TEAM_ID" ]] || die "CI mode: APPLE_TEAM_ID env var required"
	elif [[ -n "$TEAM_ID_FROM_CERT" ]]; then
		log "  Detected Team ID from keychain cert: $TEAM_ID_FROM_CERT"
		read -r -p "  Team ID [$TEAM_ID_FROM_CERT]: " APPLE_TEAM_ID
		APPLE_TEAM_ID="${APPLE_TEAM_ID:-$TEAM_ID_FROM_CERT}"
	else
		warn "  No 'Developer ID Application' cert found. Renew at developer.apple.com."
		read -r -p "  Apple Team ID (10 chars, e.g. ABCDE12345): " APPLE_TEAM_ID
	fi
else
	APPLE_TEAM_ID=$(op_get_field "team id")
fi

# CSC_LINK + CSC_KEY_PASSWORD — export cert from Keychain as base64-encoded p12
if $MISSING_CSC_LINK; then
	if $CI_MODE; then
		CSC_LINK="${CSC_LINK:-}"
		CSC_KEY_PASSWORD="${CSC_KEY_PASSWORD:-}"
		[[ -n "$CSC_LINK" ]] || die "CI mode: CSC_LINK env var required"
		[[ -n "$CSC_KEY_PASSWORD" ]] || die "CI mode: CSC_KEY_PASSWORD env var required"
	else
		CERT_LINE=$(cert_identity)
		[[ -n "$CERT_LINE" ]] || die "No valid 'Developer ID Application' cert in keychain. Renew at developer.apple.com."
		log "  Cert found: $CERT_LINE"
		log "  Exporting certificate as PKCS#12..."
		P12_PASSWORD=$(prompt_secret "  Choose a p12 export password (needed for CI)")
		P12_TMP=$(mktemp /tmp/apple-cert-XXXXXX.p12)
		security export \
			-k ~/Library/Keychains/login.keychain-db \
			-t identities \
			-f pkcs12 \
			-P "$P12_PASSWORD" \
			-o "$P12_TMP" 2>/dev/null ||
			die "Failed to export cert. Ensure cert is in login.keychain-db."
		CSC_LINK=$(base64 <"$P12_TMP")
		CSC_KEY_PASSWORD="$P12_PASSWORD"
		rm -f "$P12_TMP"
		log "  Certificate exported and base64-encoded."
	fi
else
	CSC_LINK=$(op_get_field "certificate p12 base64")
	CSC_KEY_PASSWORD=$(op_get_field "certificate password")
fi

log ""
log "Writing secrets to 1Password..."

if $ITEM_EXISTS; then
	$MISSING_APPLE_ID && op item edit "$ITEM_NAME" --vault "$VAULT" "apple id[text]=$APPLE_ID" >/dev/null
	$MISSING_APP_SPECIFIC_PASSWORD && op item edit "$ITEM_NAME" --vault "$VAULT" "app specific password[concealed]=$APP_SPECIFIC_PASSWORD" >/dev/null
	$MISSING_TEAM_ID && op item edit "$ITEM_NAME" --vault "$VAULT" "team id[text]=$APPLE_TEAM_ID" >/dev/null
	$MISSING_CSC_LINK && op item edit "$ITEM_NAME" --vault "$VAULT" "certificate p12 base64[concealed]=$CSC_LINK" >/dev/null
	$MISSING_CSC_KEY_PASSWORD && op item edit "$ITEM_NAME" --vault "$VAULT" "certificate password[concealed]=$CSC_KEY_PASSWORD" >/dev/null
	log "Item updated."
else
	op item create \
		--category login \
		--title "$ITEM_NAME" \
		--vault "$VAULT" \
		"apple id[text]=$APPLE_ID" \
		"app specific password[concealed]=$APP_SPECIFIC_PASSWORD" \
		"team id[text]=$APPLE_TEAM_ID" \
		"certificate p12 base64[concealed]=$CSC_LINK" \
		"certificate password[concealed]=$CSC_KEY_PASSWORD" >/dev/null
	log "Item created."
fi

log ""
log "✓ All 5 Apple codesigning secrets are now in 1Password ($VAULT vault)."
log "  install-1password.sh will inject them into the shell via op:// references."
log ""
log "  To populate GitHub Actions secrets in richtong/pomatez:"
log "    bash install-apple-codesigning.sh --check && \\"
log "    op run --env-file <(printf '%s\n' \\"
log "      'APPLE_ID=op://<vault>/Apple Developer Codesigning Dev/apple id' \\"
log "      'APPLE_APP_SPECIFIC_PASSWORD=op://<vault>/Apple Developer Codesigning Dev/app specific password' \\"
log "      'APPLE_TEAM_ID=op://<vault>/Apple Developer Codesigning Dev/team id' \\"
log "      'CSC_LINK=op://<vault>/Apple Developer Codesigning Dev/certificate p12 base64' \\"
log "      'CSC_KEY_PASSWORD=op://<vault>/Apple Developer Codesigning Dev/certificate password') \\"
log "    -- bash -c 'gh secret set APPLE_ID <<< \"\$APPLE_ID\" && \\"
log "      gh secret set APPLE_APP_SPECIFIC_PASSWORD <<< \"\$APPLE_APP_SPECIFIC_PASSWORD\" && \\"
log "      gh secret set APPLE_TEAM_ID <<< \"\$APPLE_TEAM_ID\" && \\"
log "      gh secret set CSC_LINK <<< \"\$CSC_LINK\" && \\"
log "      gh secret set CSC_KEY_PASSWORD <<< \"\$CSC_KEY_PASSWORD\"'"
