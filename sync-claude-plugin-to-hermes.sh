#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## sync-claude-plugin-to-hermes.sh
## Convert a Claude Code plugin directory into a Hermes-compatible shared skill layout.
##
## @author Rich Tong
## @returns 0 on success

set -euo pipefail

usage() {
	cat <<'EOF'
Usage: sync-claude-plugin-to-hermes.sh <claude-plugin-dir> [shared-skills-dir]

claude-plugin-dir  Path to a Claude Code plugin checkout
shared-skills-dir  Optional output dir; defaults to <plugin-dir>/../shared-skills/<name>
EOF
	exit 1
}

die() {
	echo "ERROR: $*" >&2
	exit 2
}

[[ $# -lt 1 ]] && usage
SRC="${1:-}"
[[ -d "$SRC" ]] || die "source plugin dir not found: $SRC"
PLUGIN_JSON="$SRC/.claude-plugin/plugin.json"
[[ -f "$PLUGIN_JSON" ]] || die "missing $PLUGIN_JSON — not a Claude plugin"

NAME=$(python3 -c "import json,sys; print(json.load(open('$PLUGIN_JSON'))['name'])")
DEST="${2:-$(dirname "$SRC")/shared-skills/$NAME}"
SKILL_DIR="$DEST/$NAME"

mkdir -p "$SKILL_DIR"

# 1) SKILL.md is the single source of truth for Hermes.
#    Prefer an existing Claude skill markdown; otherwise synthesize from plugin.json.
if [[ -f "$SRC/skills/$NAME.md" ]]; then
	cp "$SRC/skills/$NAME.md" "$SKILL_DIR/SKILL.md"
else
	cat >"$SKILL_DIR/SKILL.md" <<EOF
---
name: $NAME
description: $(python3 -c "import json,sys; d=json.load(open('$PLUGIN_JSON')); print(d.get('description',''))" 2>/dev/null || true)
version: $(python3 -c "import json,sys; d=json.load(open('$PLUGIN_JSON')); print(d.get('version','0.0.0'))" 2>/dev/null || true)
---
# $NAME

Auto-generated from .claude-plugin/plugin.json. Edit SKILL.md directly; this file is the shared source of truth.
EOF
fi

# 2) Preserve Claude-specific assets without polluting the shared skill.
mkdir -p "$SKILL_DIR/.claude"
[[ -d "$SRC/agents" ]] && cp -R "$SRC/agents" "$SKILL_DIR/.claude/"
[[ -d "$SRC/hooks" ]] && cp -R "$SRC/hooks" "$SKILL_DIR/.claude/"
[[ -d "$SRC/mcp" ]] && cp -R "$SRC/mcp" "$SKILL_DIR/.claude/"
[[ -f "$SRC/.claude-plugin/plugin.json" ]] && cp "$SRC/.claude-plugin/plugin.json" "$SKILL_DIR/.claude/plugin.json"

# 3) Shared conventions doc.
cat >"$DEST/README.shared.md" <<EOF
# Shared layout: $NAME

Primary source: Hermes skill at \`$NAME/SKILL.md\`
Canonical plugin manifest: \`$NAME/.claude/plugin.json\`

## Sync rules

- Edit \`SKILL.md\` only.
- Do not edit Hermes adapter output directly.
- Re-run \`sync-claude-plugin-to-hermes.sh\` after Claude plugin changes.
EOF

echo "Synced $NAME -> $SKILL_DIR"
