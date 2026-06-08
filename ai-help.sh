#!/usr/bin/env bash
# ai-help.sh — print available models from litellm config + live local servers
# Called by: make ai-help
# Env: LITELLM_CFG, LLS_PORT (passed from Makefile or defaults below)

set -euo pipefail
LITELLM_CFG="${LITELLM_CFG:-$HOME/.config/litellm/config.yaml}"
LLS_PORT="${LLS_PORT:-8081}"

tag_for_model() {
	local name="$1"
	case "$name" in
	claude*)        echo "PLAN -- Anthropic Max" ;;
	kimi*)          echo "PLAN -- Kimi Coding Plan" ;;
	glm*)           echo "PLAN -- Z.AI coding plan" ;;
	qwen*)          echo "PLAN -- Alibaba plan (ALIBABA_PLAN_KEY)" ;;
	minimax*)       echo "PLAN -- MiniMax token plan" ;;
	gemini*)        echo "PLAN -- Google CLI sub" ;;
	deepseek-v3*)   echo "PLAN -- SambaNova (SAMBANOVA_API_KEY)" ;;
	deepseek*)      echo "PAYG -- DeepSeek API" ;;
	routellm*)      echo "PLAN+PLAN -- auto-router" ;;
	ollama*)        echo "FREE -- local Ollama" ;;
	*)              echo "PAYG" ;;
	esac
}

echo ""
echo "  Stack ready. Run your AI harness (MODEL= optional):"
echo ""
echo "  ── Cloud (API keys — refresh: make ai-refresh-models) ───────────────────"
echo "    make ai-run                               # claude Max plan (default)"

if yq '.model_list[].model_name' "$LITELLM_CFG" 2>/dev/null | grep -v '^lms/\|^lls/' | sort -u > /tmp/ai-models-cloud.txt 2>/dev/null; then
	while IFS= read -r name; do
		tag=$(tag_for_model "$name")
		printf "    make ai-run MODEL=%-36s# %s\n" "$name" "$tag"
	done < /tmp/ai-models-cloud.txt
else
	echo "    (litellm config not found — run make ai-install)"
fi

echo ""
echo "  ── Local GPU (llama-server) ─────────────────────────────────────────────"
if nc -z localhost "$LLS_PORT" 2>/dev/null; then
	curl -sf "http://localhost:${LLS_PORT}/v1/models" 2>/dev/null \
		| yq -p json '.data[].id' 2>/dev/null \
		| while IFS= read -r id; do printf '    make ai-run MODEL=lls/%-28s # FREE\n' "$id"; done \
		|| echo "    (lls running but models unavailable)"
else
	yq '.model_list[].model_name' "$LITELLM_CFG" 2>/dev/null | grep '^lls' | sort \
		| while IFS= read -r name; do printf '    make ai-run MODEL=%-36s # FREE (lls offline)\n' "$name"; done || true
	echo "    (lls not running — start with: make lls-start)"
fi

echo ""
echo "  ── Ollama ───────────────────────────────────────────────────────────────"
if nc -z localhost 11434 2>/dev/null; then
	curl -sf http://localhost:11434/api/tags 2>/dev/null \
		| yq -p json '.models[].name' 2>/dev/null \
		| while IFS= read -r name; do printf '    make ai-run MODEL=ollama/%-28s # FREE\n' "$name"; done \
		|| echo "    (ollama running — run: ollama list)"
else
	echo "    (ollama not running — start with: ollama serve)"
fi

echo ""
echo "  ── Batch (claude -p) ────────────────────────────────────────────────────"
echo "    make ai-p MODEL=<model> PROMPT='<prompt>'   # single batch invocation"
echo "    make ai-run HARNESS=aider                   # swap harness"
echo ""

rm -f /tmp/ai-models-cloud.txt
