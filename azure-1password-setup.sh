#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Create or update the 1Password Azure item with subscription credentials.
## Stores AZ_SUBSCRIPTION and AZ_TENANT_ID so cdo4-add-azure-user can
## read them with: op read "op://$OP_VAULT_TNE/Azure/AZ_SUBSCRIPTION"
##
##@author Rich Tong
##@returns 0 on success
#
set -ueo pipefail && SCRIPTNAME=$(basename "${BASH_SOURCE[0]}")
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
VAULT="${VAULT:-"${OP_VAULT_TNE:?set OP_VAULT_TNE or pass -V}"}"
ITEM="${ITEM:-"Azure"}"
AZ_SUBSCRIPTION="${AZ_SUBSCRIPTION:-""}"
AZ_TENANT_ID="${AZ_TENANT_ID:-""}"
OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvs:t:V:i:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Create or update the 1Password Azure credentials item.
			    usage: $SCRIPTNAME [ flags ]
			    flags: -h help
			           -d debug $($DEBUGGING && echo "off" || echo "on")
			           -v verbose $($VERBOSE && echo "off" || echo "on")
			           -V vault name (default: $VAULT)
			           -i item name (default: $ITEM)
			           -s Azure subscription ID (default: from az account show)
			           -t Azure tenant ID (default: from az account show)
		EOF
		exit 0
		;;
	d)
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	V) VAULT="$OPTARG" ;;
	i) ITEM="$OPTARG" ;;
	s) AZ_SUBSCRIPTION="$OPTARG" ;;
	t) AZ_TENANT_ID="$OPTARG" ;;
	*)
		echo "no -$opt" >&2
		;;
	esac
done
# shellcheck source=./include.sh
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
shift $((OPTIND - 1))

# Require 1Password CLI
if ! command -v op >/dev/null 2>&1; then
	echo "Error: 1Password CLI (op) not installed. Run: brew install 1password-cli" >&2
	exit 1
fi

# Require Azure CLI
if ! command -v az >/dev/null 2>&1; then
	echo "Error: Azure CLI (az) not installed. Run: $SCRIPT_DIR/install-azure.sh" >&2
	exit 1
fi

# Auto-detect subscription and tenant from current az login if not provided
if [[ -z "$AZ_SUBSCRIPTION" || -z "$AZ_TENANT_ID" ]]; then
	echo "Detecting Azure subscription from 'az account show'..."
	ACCOUNT_JSON=$(az account show 2>/dev/null) || {
		echo "Error: Not logged in to Azure. Run: az login" >&2
		exit 1
	}
	AZ_SUBSCRIPTION="${AZ_SUBSCRIPTION:-$(echo "$ACCOUNT_JSON" | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")}"
	AZ_TENANT_ID="${AZ_TENANT_ID:-$(echo "$ACCOUNT_JSON" | python3 -c "import sys,json; print(json.load(sys.stdin)['tenantId'])")}"
fi

echo "Subscription: $AZ_SUBSCRIPTION"
echo "Tenant:       $AZ_TENANT_ID"
echo "Vault:        $VAULT"
echo "Item:         $ITEM"

# Create or update the 1Password item
if op item get "$ITEM" --vault "$VAULT" >/dev/null 2>&1; then
	echo "Updating existing 1Password item '$ITEM' in vault '$VAULT'..."
	op item edit "$ITEM" \
		--vault "$VAULT" \
		"AZ_SUBSCRIPTION=$AZ_SUBSCRIPTION" \
		"AZ_TENANT_ID=$AZ_TENANT_ID"
else
	echo "Creating 1Password item '$ITEM' in vault '$VAULT'..."
	op item create \
		--category Login \
		--title "$ITEM" \
		--vault "$VAULT" \
		"AZ_SUBSCRIPTION=$AZ_SUBSCRIPTION" \
		"AZ_TENANT_ID=$AZ_TENANT_ID"
fi

echo "Done. Read with:"
echo "  op read \"op://$VAULT/$ITEM/AZ_SUBSCRIPTION\""
echo "  op read \"op://$VAULT/$ITEM/AZ_TENANT_ID\""
