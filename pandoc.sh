#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## @author Rich Tong
## @returns 0 on success
#
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
export FLAGS="${FLAGS:-""}"

OPTIND=1
OUTPUT_FORMATS=()
while getopts "hdvfpw" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Generates output files from input documents using pandoc.
			usage: $SCRIPTNAME [ flags ] <input_file>...
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -f $($FORCE && echo "do not ")force
				   -p generate PDF output
				   -w generate DOCX output
			Default output is docx and pdf. If -p or -w is specified, only the specified formats are generated.
		EOF
		exit 0
		;;
	d)
		# invert the variable when flag is set
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;;
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		# add the -v which works for many commands
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	p)
		OUTPUT_FORMATS+=("pdf")
		;;
	w)
		OUTPUT_FORMATS+=("docx")
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-install.sh lib-util.sh

if [ ${#OUTPUT_FORMATS[@]} -eq 0 ]; then
	OUTPUT_FORMATS=("pdf" "docx")
fi

declare -A PDF_FONT+=(
	[family]="DejaVu"
	[mainfont]="DejaVu Sans"
	[monofont]="DejaVu Sans Mono"
	[fallback]="Noto Emoji"          # Primary fallback for emoji characters
	[cjkfallback]="Arial Unicode MS" # Secondary fallback for CJK and other Unicode characters
	# LuaLaTeX has better Unicode support than XeLaTeX
	# It can automatically find fallback fonts for missing glyphs
)

# should be done with install-latex.sh
# package_install pandoc font-dejavu font-noto-emoji

# Fallback font configuration for missing glyphs (e.g., emojis, CJK characters)
# This uses LuaLaTeX's luaotfload to handle fonts that don't contain all Unicode characters
#
# How it works:
# 1. luaotfload.add_fallback() creates a named fallback group "emojifallback"
#    that references multiple fallback fonts with HarfBuzz shaping (mode=harf):
#    - Noto Emoji: Provides emoji characters (❌, ✅, 🚀, etc.)
#    - Arial Unicode MS: Provides extensive Unicode coverage including CJK characters (｜, 中文, etc.)
# 2. \setmainfont applies this fallback chain to the main font via RawFeature
# 3. When LuaLaTeX encounters a glyph missing from DejaVu Sans:
#    - It first tries Noto Emoji for the missing character
#    - If not found there, it tries Arial Unicode MS
#    - This ensures both emoji and CJK characters render correctly
#
# Note: The fallback is applied via header-includes which overrides pandoc's
# default font setup, ensuring the fallback mechanism is properly configured
declare -A OUTPUT_FLAG=(
	[pdf]="--pdf-engine=lualatex \
		-V mainfont='${PDF_FONT[mainfont]}' \
		-V monofont='${PDF_FONT[monofont]}' \
		-V header-includes='\directlua{luaotfload.add_fallback(\"emojifallback\", {\"${PDF_FONT[fallback]}:mode=harf\", \"${PDF_FONT[cjkfallback]}:mode=harf\"})}' \
		-V header-includes='\setmainfont{${PDF_FONT[mainfont]}}[RawFeature={fallback=emojifallback}]'"
	[docx]=""
)

for INPUT_FILE in "$@"; do
	if [ ! -f "$INPUT_FILE" ]; then
		log_verbose "Input file not found: $INPUT_FILE"
		continue
	fi

	# Strip any extension from the input file
	OUTPUT_FILE_BASE="${INPUT_FILE%.*}"
	OUTPUT_FILE_BASE=$(basename "$OUTPUT_FILE_BASE")

	for FORMAT in "${OUTPUT_FORMATS[@]}"; do
		# shellcheck disable=SC2086
		log_verbose pandoc "$INPUT_FILE" -o "$OUTPUT_FILE_BASE.$FORMAT" ${OUTPUT_FLAG[$FORMAT]}
		# eval is needed because OUTPUT_FLAG contains embedded quotes that need re-parsing
		# Without eval: pandoc receives mainfont='DejaVu Sans' as a single malformed argument
		# With eval: shell re-parses, correctly interpreting mainfont="DejaVu Sans" as separate args
		# The embedded quotes in line 77 protect font names with spaces during final expansion
		# shellcheck disable=SC2086
		eval pandoc "\"$INPUT_FILE\"" -o "\"$OUTPUT_FILE_BASE.$FORMAT\"" ${OUTPUT_FLAG[$FORMAT]}
		log_verbose "Done: $OUTPUT_FILE_BASE.$FORMAT"
	done
done
