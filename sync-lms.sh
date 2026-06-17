#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Sync lms/* LiteLLM entries from LM Studio (lms ls).
## Removes all lms/* entries and re-adds as lms/<vendor>/<model>.
## Writes local-only fallbacks (smallest → largest) so local models
## never leak to cloud providers.
## Ported from lib/include.ai.mk lms-sync target.
##
## Usage: sync-lms.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
LITELLM_CFG="${LITELLM_CFG:-$HOME/.config/litellm/config.yaml}"

echo "==> Removing old lms/* entries from $LITELLM_CFG"
yq -i 'del(.model_list[] | select(.model_name | test("^lms/")))' "$LITELLM_CFG"

echo "==> Adding lms/<vendor>/<model> entries from lms ls"
lms ls 2>/dev/null | awk 'NF>=5 && $4~/^[0-9]/ {print $1}' | grep -v 'text-embedding' |
	while IFS= read -r id; do
		name="lms/$id"
		yq -i ".model_list += [{\"model_name\": \"$name\", \"litellm_params\": {\"model\": \"openai/$id\", \"api_base\": \"http://localhost:1234/v1\", \"api_key\": \"os.environ/LM_STUDIO_API_TOKEN\"}}]" "$LITELLM_CFG"
		echo "  + $name"
	done

echo "==> Writing local-only fallbacks (ordered smallest → largest)"
yq -i 'del(.router_settings.fallbacks)' "$LITELLM_CFG"
lms ls 2>/dev/null | awk 'NF>=5 && $4~/^[0-9]/ {print $4+0, $1}' | grep -v 'text-embedding' |
	sort -n | awk '{print $2}' >/tmp/lms-ordered.txt
mapfile -t models </tmp/lms-ordered.txt
count=${#models[@]}
for ((i = 0; i < count - 1; i++)); do
	src="lms/${models[$i]}"
	dst="lms/${models[$((i + 1))]}"
	yq -i ".router_settings.fallbacks += [{\"$src\": [\"$dst\"]}]" "$LITELLM_CFG"
done
echo "  fallback chain: $(sed 's|^|lms/|' /tmp/lms-ordered.txt | tr '\n' '→' | sed 's|→$||')"
echo "==> Done. Restart litellm: litellm-stop.sh && litellm-start.sh"
