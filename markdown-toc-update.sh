#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
## Update markdown TOC for large files (>2000 lines) that carry <!-- toc --> markers.
## Skips files below the line threshold or without the markers.
## Used as the pre-commit hook entry point.
##
##@author Rich Tong
##@returns 0 on success

set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}

LINE_THRESHOLD="${MARKDOWN_TOC_LINES:-2000}"
MAXDEPTH="${MARKDOWN_TOC_DEPTH:-4}"

for file in "$@"; do
	[[ -f "$file" ]] || continue
	line_count=$(wc -l <"$file")
	if ((line_count < LINE_THRESHOLD)); then
		continue
	fi
	if ! grep -q '<!-- toc -->' "$file"; then
		continue
	fi
	markdown-toc -i --maxdepth "$MAXDEPTH" "$file"
done
