#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Sync lls/* LiteLLM entries + llama-presets.ini from LM Studio GGUF models.
## Discovers GGUF models via lms ls --json, sorted largest → smallest.
## lls/auto points to the largest (most capable) model.
## Safe to re-run — idempotent. Run after downloading new models in LM Studio.
## Ported from lib/include.ai.mk lls-sync target.
##
## Usage: sync-lls.sh [-v]
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
LITELLM_CFG="${LITELLM_CFG:-$HOME/.config/litellm/config.yaml}"
LLS_PRESETS="${LLS_PRESETS:-$HOME/.config/litellm/llama-presets.ini}"
LLS_PORT="${LLS_PORT:-8081}"
LLS_CTX="${LLS_CTX:-100000}"

command -v lms >/dev/null 2>&1 || {
	echo "lms CLI not found — install LM Studio first" >&2
	exit 1
}
command -v jq >/dev/null 2>&1 || {
	echo "jq not found — brew install jq" >&2
	exit 1
}
mkdir -p "$(dirname "$LLS_PRESETS")"

echo "==> Removing old lls/* entries from $LITELLM_CFG"
yq -i 'del(.model_list[] | select(.model_name | test("^lls/")))' "$LITELLM_CFG"

echo "==> Discovering GGUF models via lms ls --json (sorted largest → smallest)"
_lls_index=/tmp/lls-index-$$.tsv
lms ls --json 2>/dev/null |
	jq -r '[.[] | select(.type=="llm" and .format=="gguf")] | .[] | [.modelKey, .quantization.name] | @tsv' |
	while IFS=$'\t' read -r model_key quant; do
		model_leaf=$(basename "$model_key")
		gguf=$(find "$HOME/.cache/lm-studio/models" -name "*${quant}*.gguf" \
			! -name "mmproj*" -ipath "*${model_leaf}*" 2>/dev/null | head -1)
		[[ -z "$gguf" ]] && {
			echo "  skip $model_key (no GGUF found)"
			continue
		}
		base=$(basename "$gguf" .gguf)
		size=$(stat -f%z "$gguf" 2>/dev/null || stat -c%s "$gguf" 2>/dev/null || echo 0)
		echo "$size	$model_key	$base	$gguf"
	done | sort -rn >"$_lls_index"

while IFS=$'\t' read -r _sz model_key base gguf; do
	lls_name="lls/$model_key"
	grep -qF "[$base]" "$LLS_PRESETS" 2>/dev/null ||
		printf '\n[%s]\nmodel = %s\nctx-size = %s\nflash-attn = on\ncache-type-k = q8_0\ncache-type-v = q8_0\n' \
			"$base" "$gguf" "$LLS_CTX" >>"$LLS_PRESETS"
	yq -i ".model_list += [{\"model_name\": \"$lls_name\", \"litellm_params\": {\"model\": \"openai/$base\", \"api_base\": \"http://localhost:$LLS_PORT/v1\", \"api_key\": \"none\", \"extra_body\": {\"cache_prompt\": true}}}]" "$LITELLM_CFG"
	echo "  + $lls_name → $base ($((_sz / 1024 / 1024 / 1024))GB)"
done <"$_lls_index"

echo "==> Setting lls/auto (largest GGUF) + fallback chain"
first_base=$(head -1 "$_lls_index" | cut -f3)
yq -i ".model_list += [{\"model_name\": \"lls/auto\", \"litellm_params\": {\"model\": \"openai/$first_base\", \"api_base\": \"http://localhost:$LLS_PORT/v1\", \"api_key\": \"none\", \"extra_body\": {\"cache_prompt\": true}}}]" "$LITELLM_CFG"
fallbacks=$(awk -F'\t' 'BEGIN{s=""} {s=s (s?",":"") "\"lls/" $2 "\""} END{print s}' "$_lls_index")
yq -i ".router_settings.routing_strategy = \"simple-shuffle\"" "$LITELLM_CFG"
yq -i ".router_settings.fallbacks = [{\"lls/auto\": [$fallbacks]}]" "$LITELLM_CFG"
echo "  lls/auto → $first_base"
rm -f "$_lls_index"
echo "==> Done. Restart litellm: litellm-stop.sh && litellm-start.sh"
