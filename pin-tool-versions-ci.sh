#!/usr/bin/env bash
## pin-tool-versions-ci.sh: pin lint tools in .tool-versions and install them in CI
## with jdx/mise-action, so CI runs the same releases developers run locally.
## Dry-run by default, idempotent. Replaces pin-shellcheck-ci.sh (task #123, #126).
##
## CI installed shellcheck with apt (0.9.0 on ubuntu-24.04) while laptops run 0.11+,
## so the same file passed locally and failed pre-commit (bin PR #295, SC2015).
## bats (apt) and markdownlint-cli (npm) were equally unpinned.
##
## Per workflow it removes plain installs of shellcheck and bats (apt) and
## markdownlint-cli (npm -g), and adds one jdx/mise-action step in front of the first
## removed install. The action is pinned by commit SHA with the tag in a comment
## (r-cto-dev189 Law VIII). Versions go to .tool-versions, the single source, for each
## tool replaced; existing pins are kept. A tool mixed with other packages in one
## command is warned about and left alone. A workflow that targets macOS runners is
## skipped. hadolint keeps its own sha256-verified pin.
##
## Overlap: remove-homebrew-ci.sh (task #113) edits the same "Install hadolint and
## shellcheck" step. Run that one first; this script only touches the plain installs.
##
## Usage: pin-tool-versions-ci.sh [-h] [-d] [-v] [-y] [-C repo]
##   -h  help          -d  debug (set -x)      -v  verbose
##   -y  apply the changes (default is a dry run that prints a diff)
##   -C  repo to change (default: current directory)
## Env: SHELLCHECK_VERSION, BATS_VERSION, MARKDOWNLINT_CLI_VERSION (.tool-versions pins),
##      MISE_ACTION_SHA (40 hex chars), MISE_ACTION_TAG (comment beside the SHA),
##      WORKFLOW_PATH (default: every .github/workflows/*.y*ml)
set -ueo pipefail
SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
APPLY="${APPLY:-false}"
REPO="${REPO:-.}"
# Latest releases as of 2026-12-07; the weekly mise bump PR moves them after the cooldown
SHELLCHECK_VERSION="${SHELLCHECK_VERSION:-0.12.0}"
BATS_VERSION="${BATS_VERSION:-1.14.0}"
MARKDOWNLINT_CLI_VERSION="${MARKDOWNLINT_CLI_VERSION:-0.50.1}"
# jdx/mise-action v5.6.0 (commit, not tag object)
MISE_ACTION_SHA="${MISE_ACTION_SHA:-138657d3802327733c2c415677eb495ff96a46ca}"
MISE_ACTION_TAG="${MISE_ACTION_TAG:-v5.6.0}"
WORKFLOW_PATH="${WORKFLOW_PATH:-}"
export MISE_ACTION_SHA MISE_ACTION_TAG

OPTIND=1
while getopts "hdvyC:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			$SCRIPTNAME: pin lint tools in .tool-versions and install them with mise-action (dry run by default)
			usage: $SCRIPTNAME [-h] [-d] [-v] [-y] [-C repo]
			  -h  this help
			  -d  debug (set -x)
			  -v  verbose
			  -y  apply the changes (default: print a diff only)
			  -C  repo to change (default: current directory)
			env: SHELLCHECK_VERSION BATS_VERSION MARKDOWNLINT_CLI_VERSION
			     MISE_ACTION_SHA MISE_ACTION_TAG WORKFLOW_PATH
		EOF
		exit 0
		;;
	d) DEBUGGING=true ;;
	v) VERBOSE=true ;;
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

[[ $MISE_ACTION_SHA =~ ^[0-9a-f]{40}$ ]] || die "MISE_ACTION_SHA must be a 40-char commit SHA (Law VIII), got: $MISE_ACTION_SHA"
git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not a git repo: $REPO"
cd "$(git -C "$REPO" rev-parse --show-toplevel)"
NAME="$(basename "$PWD")"
command -v perl >/dev/null 2>&1 || die "perl is needed"
command -v ruby >/dev/null 2>&1 || die "ruby is needed (YAML check)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
CHANGED=()
: >"$TMP/tools.txt"

# Step-aware transform. A step whose run commands are all plain tool installs is replaced
# by the mise-action step (once per job); a step with other commands loses only the
# install lines and gets the mise-action step in front of it.
cat >"$TMP/transform.pl" <<'PERL'
use strict;
use warnings;
my ($sha, $tag) = ($ENV{MISE_ACTION_SHA}, $ENV{MISE_ACTION_TAG});
my $file = $ENV{WF_FILE};
my $apt = qr/^(?:sudo\s+)?apt(?:-get)?\s+install\s+(?:-\S+\s+)*(shellcheck|bats)\s*$/;
my $npm = qr/^(?:sudo\s+)?npm\s+(?:install|i)\s+(?:-g|--global)\s+(markdownlint-cli)\s*$/;
my $mixed = qr/\b(?:apt(?:-get)?\s+install|npm\s+(?:install|i))\b.*\b(?:shellcheck|bats|markdownlint-cli)\b/;
open(my $tools, '>>', $ENV{TOOLS_OUT}) or die "tools file: $!";

sub pure_tool {
	my ($c) = @_;
	return $1 if $c =~ $apt;
	return $1 if $c =~ $npm;
	return undef;
}
sub indent_of { my ($l) = @_; $l =~ /^(\s*)/; return length($1); }
sub mise_step {
	my ($ind) = @_;
	return "${ind}- name: Install tools from .tool-versions\n"
	  . "${ind}  uses: jdx/mise-action\@${sha} # ${tag}\n";
}

my @L = <STDIN>;
my @out;
my $inserted = 0;
my $i = 0;
while ($i < @L) {
	my $l = $L[$i];
	if ($l =~ /^\s*runs-on:/) { $inserted = 0; }
	if ($l =~ /uses:\s*jdx\/mise-action\b/) { $inserted = 1; }
	unless ($l =~ /^(\s*)-\s+(?:name|uses|run|id|if|with|env|shell|working-directory):/) {
		push @out, $l; $i++; next;
	}
	my $sind = length($1);
	my $j = $i + 1;
	while ($j < @L) {
		my $n = $L[$j];
		last if $n =~ /\S/ && indent_of($n) <= $sind;
		$j++;
	}
	my @blk = @L[$i .. $j - 1];
	if (grep { /uses:\s*jdx\/mise-action\b/ } @blk) { $inserted = 1; }

	# locate the run command(s) in this step
	my ($run_at, $block_scalar, @cmd_idx) = (-1, 0);
	for my $k (0 .. $#blk) {
		next unless $blk[$k] =~ /^(\s*)(?:-\s+)?run:\s*(.*?)\s*$/;
		my ($rind, $val) = (length($1), $2);
		$run_at = $k;
		if ($val =~ /^[|>][-+]?$/) {
			$block_scalar = 1;
			for my $m ($k + 1 .. $#blk) {
				next if $blk[$m] !~ /\S/;
				last if indent_of($blk[$m]) <= $rind + ($blk[$k] =~ /^\s*-\s/ ? 2 : 0);
				push @cmd_idx, $m;
			}
		}
		last;
	}
	if ($run_at < 0) { push @out, @blk; $i = $j; next; }

	my (@pure, @other);
	if ($block_scalar) {
		for my $m (@cmd_idx) {
			(my $c = $blk[$m]) =~ s/^\s+//; $c =~ s/\s+$//;
			next if $c eq '' || $c =~ /^#/;
			if (defined(pure_tool($c))) { push @pure, $m } else { push @other, $m }
		}
	} else {
		$blk[$run_at] =~ /run:\s*(.*?)\s*$/;
		my $c = $1;
		if (defined(pure_tool($c))) { push @pure, $run_at } else { push @other, $run_at }
	}

	if (!@pure) {
		for my $m (@other) {
			(my $c = $blk[$m]) =~ s/^\s*(?:-\s+)?(?:run:\s*)?//;
			print STDERR "WARN: $file: other tool install left alone: $c" if $c =~ $mixed;
		}
		push @out, @blk; $i = $j; next;
	}

	for my $m (@pure) {
		(my $c = $blk[$m]) =~ s/^\s*(?:-\s+)?(?:run:\s*)?//; $c =~ s/\s+$//;
		print $tools pure_tool($c), "\n";
	}
	push @out, mise_step(' ' x $sind) unless $inserted;
	$inserted = 1;
	if (!@other) { $i = $j; next; }    # whole step was plain installs
	my %drop = map { $_ => 1 } @pure;
	push @out, grep { defined } map { $drop{$_} ? undef : $blk[$_] } 0 .. $#blk;
	$i = $j;
}
print @out;
PERL

# plan <path>: build the new file, keep it only when it differs
plan() {
	local path="$1" out
	out="$TMP/$(echo "$path" | tr '/' '_').out"
	if grep -qE 'runs-on:.*macos' "$path"; then
		echo "WARN: $path targets macOS runners, skipped" >&2
		return 0
	fi
	# shellcheck disable=SC2094 # reads $path, writes $out: different files
	WF_FILE="$path" TOOLS_OUT="$TMP/tools.txt" perl "$TMP/transform.pl" <"$path" >"$out"
	cmp -s "$path" "$out" && return 0
	CHANGED+=("$path|$out")
	diff -u "$path" "$out" || true
}

if [[ -n $WORKFLOW_PATH ]]; then
	[[ -e $WORKFLOW_PATH ]] || die "no such workflow: $WORKFLOW_PATH"
	FILES=("$WORKFLOW_PATH")
else
	FILES=()
	for f in .github/workflows/*.yaml .github/workflows/*.yml; do
		[[ -e $f ]] && FILES+=("$f")
	done
fi

echo "repo: $NAME  mise-action: $MISE_ACTION_TAG  mode: $($APPLY && echo apply || echo dry-run)"
for f in "${FILES[@]+"${FILES[@]}"}"; do
	grep -qE 'shellcheck|bats|markdownlint' "$f" || continue
	$VERBOSE && echo "checking $f"
	plan "$f"
done

if ((${#CHANGED[@]} == 0)); then
	echo "up to date: $NAME"
	exit 0
fi

# never write what we cannot parse
for entry in "${CHANGED[@]}"; do
	IFS='|' read -r path out <<<"$entry"
	ruby -ryaml -e 'YAML.load_file(ARGV[0])' "$out" 2>/dev/null ||
		die "$path would produce invalid YAML; nothing written"
done

# .tool-versions entries for each tool replaced; existing pins are kept
version_of() {
	case "$1" in
	shellcheck) echo "$SHELLCHECK_VERSION" ;;
	bats) echo "$BATS_VERSION" ;;
	markdownlint-cli) echo "$MARKDOWNLINT_CLI_VERSION" ;;
	esac
}
ADD=()
while IFS= read -r tool; do
	[[ -n $tool ]] || continue
	if [[ -e .tool-versions ]] && grep -qE "^${tool}([[:space:]]|\$)" .tool-versions; then continue; fi
	ADD+=("$tool $(version_of "$tool")")
done < <(sort -u "$TMP/tools.txt")

if $APPLY; then
	for entry in "${CHANGED[@]}"; do
		IFS='|' read -r path out <<<"$entry"
		cp "$out" "$path"
		echo "wrote $path"
	done
	if ((${#ADD[@]} > 0)); then
		if [[ -s .tool-versions && -n "$(tail -c1 .tool-versions)" ]]; then echo >>.tool-versions; fi
		printf '%s\n' "${ADD[@]}" >>.tool-versions
		echo "wrote .tool-versions: ${ADD[*]}"
	fi
	echo "next: review 'git diff', commit on a branch and open a PR"
else
	((${#ADD[@]} == 0)) || echo ".tool-versions would gain: ${ADD[*]}"
	echo "DRY RUN: ${#CHANGED[@]} file(s) would change. Pass -y to apply."
fi
