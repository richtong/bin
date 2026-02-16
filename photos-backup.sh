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
DRYRUN="${DRYRUN:-false}"
YEAR="${YEAR:-""}"

BACKUP_DIR="${BACKUP_DIR:-"$HOME/Pictures/PhotosBackup"}"

declare -a FLAGS

OPTIND=1
while getopts "hdvny:" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Backup photos using osxphotos to a directory
			usage: $SCRIPTNAME [ flags ] [ directory ]
			flags:
				   -h help
				   -d $($DEBUGGING && echo "no ")debugging
				   -v $($VERBOSE && echo "not ")verbose
				   -n $($DRYRUN && echo "do not ")dry run
				   -y Year to extract (default: all years)

		EOF
		exit 0
		;;
	d)
		# invert the variable when flag is set
		DEBUGGING="$($DEBUGGING && echo false || echo true)"
		export DEBUGGING
		;&
	v)
		VERBOSE="$($VERBOSE && echo false || echo true)"
		export VERBOSE
		if $VERBOSE; then export FLAGS+=(-V -V -V --timestamp); fi
		;;
	n)
		DRYRUN="$($DRYRUN && echo false || echo true)"
		export DRYRUN
		FLAGS+=(--dry-run)
		;;
	y)
		YEAR="$OPTARG"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-util.sh lib-config.sh

if (($# > 0)); then
	BACKUP_DIR="$1"
fi
if [[ -n $YEAR ]]; then
	FLAGS+=(--year "$YEAR")
fi

# download-missing. Forces Mac Photos to download missing photos
# use-photokit. Experimental new api for download-missing
# retry. For network drives if copy fails then how many time to try again
# ramdb. Put the librlary info in RAM for network copies
# exiftool. Use this external utlity to get all the tags from iCloud Photos
# update. check for photos already loaded
# touch-file. update the time created to the actual date the photo was taken
# directory use the template tag to create a nested set of directories
# force-update: unlike --update will run if metadata only has changed
# update-errors: force an update even if --exiftool failed last time must be
# used with --update
# only-new: with --update ignore exported files even if missing from export folder
# overwrite: if file already exists, it will over write it
# ramdb: auto detected now for network drives
# shellcheck disable=SC2068
# --cleanup: deletes photos that were delted in iPHones
COMMAND=(osxphotos export "$BACKUP_DIR" "${FLAGS[@]}"
	--force-update
	--touch-file
	--overwrite
	--download-missing
	--fix-orientation
	--preview-if-missing
	--use-photokit
	--exiftool
	--retry 3
	--strip
	--report osxphotos-export-report.csv
	--append
	--directory "{created.year}/{created.year}-{created.mm}/{created.year}-{created.mm}-{created.dd}")

if $VERBOSE; then
	# https://unix.stackexchange.com/questions/356534/how-to-run-string-with-values-as-a-command-in-bash
	echo "${COMMAND[@]}"
fi

# https://www.shellcheck.net/wiki/SC2294
"${COMMAND[@]}"
