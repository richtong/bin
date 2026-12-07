#!/usr/bin/env bash
## remove-homebrew-ci.sh: take Homebrew out of a repo's GitHub Actions workflows
## (r-cai-arch184-no-homebrew-in-gha). Dry-run by default, idempotent.
##
## Per workflow it:
##   - drops Homebrew/actions/setup-homebrew steps
##   - replaces tecolicom/actions-use-homebrew-tools and "brew install hadolint"
##     with a pinned, sha256-verified hadolint release download
##   - turns "brew install shellcheck" into a plain "shellcheck --version"
##     (shellcheck is preinstalled on the runner)
##   - removes commented-out brew install lines
## Any other brew use is warned about and left alone. A workflow that targets
## macOS runners is skipped with a warning.
##
## Usage: remove-homebrew-ci.sh [-h] [-d] [-v] [-y] [-C repo]
##   -h  help          -d  debug (set -x)      -v  verbose
##   -y  apply the changes (default is a dry run that prints a diff)
##   -C  repo to change (default: current directory)
## Env: HADOLINT_VERSION, HADOLINT_SHA256 (default: the pinned values below),
##      WORKFLOW_PATH (default: every .github/workflows/*.y*ml)
set -ueo pipefail
SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
APPLY="${APPLY:-false}"
REPO="${REPO:-.}"
HADOLINT_VERSION="${HADOLINT_VERSION:-v2.14.0}"
HADOLINT_SHA256="${HADOLINT_SHA256:-6bf226944684f56c84dd014e8b979d27425c0148f61b3bd99bcc6f39e9dc5a47}"
WORKFLOW_PATH="${WORKFLOW_PATH:-}"
export HADOLINT_VERSION HADOLINT_SHA256

OPTIND=1
while getopts "hdvyC:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			$SCRIPTNAME: remove Homebrew from GitHub Actions workflows (dry run by default)
			usage: $SCRIPTNAME [-h] [-d] [-v] [-y] [-C repo]
			  -h  this help
			  -d  debug (set -x)
			  -v  verbose
			  -y  apply the changes (default: print a diff only)
			  -C  repo to change (default: current directory)
			env: HADOLINT_VERSION HADOLINT_SHA256 WORKFLOW_PATH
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

git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not a git repo: $REPO"
cd "$(git -C "$REPO" rev-parse --show-toplevel)"
NAME="$(basename "$PWD")"
command -v perl >/dev/null 2>&1 || die "perl is needed"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
CHANGED=()

# the transform works on whole steps (a "- " line plus its more-indented body)
cat >"$TMP/transform.pl" <<'PERL'
use strict;
use warnings;
my ($ver, $sha) = ($ENV{HADOLINT_VERSION}, $ENV{HADOLINT_SHA256});
my $file = $ENV{WF_FILE};
local $/;
my $text  = <STDIN>;
my @lines = split /^/, $text;
my $has_pin = $text =~ /HADOLINT_SHA256/ ? 1 : 0;

sub pin {
	my ($ind) = @_;
	return join '',
	  map { "$ind$_\n" }
	  '# r-cai-arch184: no Homebrew in CI. shellcheck is preinstalled on the runner;',
	  '# hadolint is a pinned release binary with its sha256 verified.',
	  '- name: Install hadolint (pinned, sha256-verified)',
	  '  env:',
	  "    HADOLINT_VERSION: $ver",
	  "    HADOLINT_SHA256: $sha",
	  '  run: |',
	  '    curl -fsSLo hadolint "https://github.com/hadolint/hadolint/releases/download/${HADOLINT_VERSION}/hadolint-linux-x86_64"',
	  '    echo "${HADOLINT_SHA256}  hadolint" | sha256sum -c -',
	  '    sudo install -m 0755 hadolint /usr/local/bin/hadolint',
	  '    rm hadolint';
}

my @out;
my $i = 0;
while ($i < @lines) {
	my $l = $lines[$i];
	if ($l !~ /^(\s*)- /) { push @out, $l; $i++; next; }
	my $ind = $1;
	my $j   = $i + 1;
	while ($j < @lines && $lines[$j] !~ /^\s*$/) {
		my ($lead) = $lines[$j] =~ /^(\s*)/;
		last unless length($lead) > length($ind);
		$j++;
	}
	my @blk = @lines[ $i .. $j - 1 ];
	my $b   = join '', @blk;
	my $nc  = join '', grep { !/^\s*#/ } @blk;
	$i = $j;
	if ($nc =~ m{Homebrew/actions/setup-homebrew}) {
		next;
	}
	if ($nc =~ m{tecolicom/actions-use-homebrew-tools} || $nc =~ /^\s*run:\s*brew install hadolint\s*$/m) {
		if ($nc =~ /hadolint/ && !$has_pin) { push @out, pin($ind); $has_pin = 1; }
		next;
	}
	if ($b =~ s/(run:\s*)shellcheck --version && brew install shellcheck && shellcheck --version/${1}shellcheck --version/) {
		push @out, $b;
		next;
	}
	print STDERR "WARN: $file: other brew use left alone: " . (split /\n/, $nc)[0] . "\n"
	  if $nc =~ /(^|[\s;&|])brew\s/m;
	push @out, $b;
}
# commented-out brew leftovers
@out = grep {
	!/^\s*#\s*-?\s*name:\s*Install (hadolint|shellcheck)\s*$/
	  && !/^\s*#\s*run:.*brew install/
} @out;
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
	WF_FILE="$path" perl "$TMP/transform.pl" <"$path" >"$out"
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

echo "repo: $NAME  hadolint: $HADOLINT_VERSION  mode: $($APPLY && echo apply || echo dry-run)"
for f in "${FILES[@]+"${FILES[@]}"}"; do
	grep -qiE 'setup-homebrew|actions-use-homebrew-tools|brew install' "$f" || continue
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

if $APPLY; then
	for entry in "${CHANGED[@]}"; do
		IFS='|' read -r path out <<<"$entry"
		cp "$out" "$path"
		echo "wrote $path"
	done
	echo "next: review 'git diff', commit on a branch and open a PR"
else
	echo "DRY RUN: ${#CHANGED[@]} file(s) would change. Pass -y to apply."
fi
