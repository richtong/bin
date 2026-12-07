#!/usr/bin/env bash
## vim: set noet ts=4 sw=4:
##
## Move a repo to the Python 3.13-only standard (r-cto-dev195-tool-versions).
## The same four edits are applied to every repo, so they live here and not in
## hand edits (r-cto-dev192-automation-first):
##
##   1. .tool-versions            python 3.13 (created, or the python line replaced)
##   2. lint.workflow.yaml        the python-version matrix and its comments removed
##   3. every setup-python step   python-version-file: .tool-versions
##   4. checkout options          lfs: true removed (a with: left empty is dropped,
##                                one left holding only comments is commented out)
##   5. .pre-commit-config.yaml   default_language_version python: python3.13
##
## Default is a dry run that prints the diff. Nothing changes without -y.
## Idempotent: a repo that already conforms reports "up to date".
## A matrix with keys other than python-version (os, fail-fast...) is left
## alone with a warning, since it is not a Python matrix.
##
## Fleet use:  for r in app/app-*; do bin/migrate-python-pin.sh -y -C "$r"; done
##
##@author Rich Tong
##@returns 0 on success
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
APPLY="${APPLY:-false}"
REPO="${REPO:-.}"
PYTHON_VERSION="${PYTHON_VERSION:-3.13}"
WORKFLOW_PATH="${WORKFLOW_PATH:-.github/workflows/lint.workflow.yaml}"

OPTIND=1
export FLAGS="${FLAGS:-""}"
while getopts "hdvyC:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Move a repo to the Python $PYTHON_VERSION-only standard
			    usage: $SCRIPTNAME [ flags ]
			    flags: -h help
			           -d $($DEBUGGING && echo "no ")debugging
			           -v $($VERBOSE && echo "not ")verbose
			           -y apply the change (default: dry run, show the diff only)
			           -C repo path (default: current directory)
			    env:   PYTHON_VERSION (default $PYTHON_VERSION)
			           WORKFLOW_PATH  (default $WORKFLOW_PATH)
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
	y) APPLY=true ;;
	C) REPO="$OPTARG" ;;
	*) echo "no flag -$opt" >&2 && exit 1 ;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
$DEBUGGING && set -x

die() {
	echo "$SCRIPTNAME: $*" >&2
	exit 1
}

git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not a git repo: $REPO"
cd "$(git -C "$REPO" rev-parse --show-toplevel)"
NAME="$(basename "$PWD")"
command -v perl >/dev/null 2>&1 || die "perl is needed"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
CHANGED=()

# transform_workflow <in> <out>: the workflow edits, line oriented so comments survive
transform_workflow() {
	PYTHON_VERSION="$PYTHON_VERSION" perl -0pe '
		# 1. drop a strategy: matrix: that holds only python-version, with its comments
		s{^([ ]*)strategy:[ ]*\n((?:\1[ ]+.*\n|[ ]*\n)+)}{
			my ($indent, $body) = ($1, $2);
			my @keys = $body =~ /^\Q$indent\E[ ]+([A-Za-z_-]+):/mg;
			my @other = grep { $_ ne "matrix" && $_ ne "python-version" } @keys;
			if (@other) {
				print STDERR "WARN: strategy has non-python keys (@other), left alone\n";
				"${indent}strategy:\n$body";
			} else { "" }
		}gme;
		# 2. every setup-python version goes through .tool-versions
		s{^([ ]*)python-version:[ ]*.*$}{$1python-version-file: .tool-versions}gm;
		# 3. lfs is retired
		s{^[ ]*lfs:[ ]*(?:true|"true"|\x27true\x27)[ ]*\n}{}gm;
		# 4a. a with: left with nothing under it goes
		s{^([ ]*)with:[ ]*\n(?![ ]*\n*\1[ ]+\S)(?!\1[ ]+#)}{}gm;
		# 4b. a with: left with only comments is commented out too
		s{^([ ]*)with:[ ]*\n((?:\1[ ]+#.*\n)+)(?!\1[ ]+[^ #\n])}{$1\# with:\n$2}gm;
	' "$1" >"$2"
}

# transform_precommit <in> <out>
transform_precommit() {
	PYTHON_VERSION="$PYTHON_VERSION" perl -0pe '
		s{(default_language_version:[ ]*\n[ ]+python:[ ]*)python3(?:\.\d+)?}{$1python$ENV{PYTHON_VERSION}}
	' "$1" >"$2"
}

# transform_toolversions <in-or-missing> <out>
transform_toolversions() {
	if [[ -e $1 ]]; then
		if grep -qE '^python([[:space:]]|$)' "$1"; then
			sed -E "s/^python([[:space:]].*)?$/python $PYTHON_VERSION/" "$1" >"$2"
		else
			{
				cat "$1"
				[[ -z "$(tail -c1 "$1")" ]] || echo
				echo "python $PYTHON_VERSION"
			} >"$2"
		fi
	else
		echo "python $PYTHON_VERSION" >"$2"
	fi
}

# plan <label> <path> <fn>: build the new file, keep it only when it differs
plan() {
	local label="$1" path="$2" fn="$3" out="$TMP/${3}.out"
	[[ $fn == transform_toolversions || -e $path ]] || return 0
	"$fn" "$path" "$out"
	if [[ -e $path ]] && cmp -s "$path" "$out"; then
		return 0
	fi
	CHANGED+=("$label|$path|$out")
	if [[ -e $path ]]; then
		diff -u "$path" "$out" || true
	else
		diff -u /dev/null "$out" | sed "s|^+++ $out|+++ $path|" || true
	fi
}

echo "repo: $NAME  target: python $PYTHON_VERSION  mode: $($APPLY && echo apply || echo dry-run)"
plan tool-versions .tool-versions transform_toolversions
plan workflow "$WORKFLOW_PATH" transform_workflow
plan pre-commit .pre-commit-config.yaml transform_precommit

if ((${#CHANGED[@]} == 0)); then
	echo "up to date: $NAME"
	exit 0
fi

# never write what we cannot parse
for entry in "${CHANGED[@]}"; do
	IFS='|' read -r label path out <<<"$entry"
	case "$path" in
	*.yaml | *.yml)
		ruby -ryaml -e 'YAML.load_file(ARGV[0])' "$out" 2>/dev/null ||
			die "$label would produce invalid YAML ($path); nothing written"
		;;
	esac
done

if $APPLY; then
	for entry in "${CHANGED[@]}"; do
		IFS='|' read -r label path out <<<"$entry"
		mkdir -p "$(dirname "$path")"
		cp "$out" "$path"
		echo "wrote $path"
	done
	if command -v yamllint >/dev/null 2>&1; then
		for entry in "${CHANGED[@]}"; do
			IFS='|' read -r _ path _ <<<"$entry"
			case "$path" in *.yaml | *.yml) yamllint "$path" || echo "WARN: yamllint findings in $path" ;; esac
		done
	fi
	echo "next: review 'git diff', commit on a branch and open a PR"
else
	echo "DRY RUN: ${#CHANGED[@]} file(s) would change. Pass -y to apply."
fi
