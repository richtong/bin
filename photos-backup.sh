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

BACKUP_DIR="${BACKUP_DIR:-"$HOME/Pictures/PhotosBackup"}"

declare -a FLAGS

OPTIND=1
while getopts "hdvn" opt; do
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
		if $VERBOSE; then export FLAGS+=(-V); fi
		;;
	n)
		DRYRUN="$($DRYRUN && echo false || echo true)"
		export DRYRUN
		FLAGS+=(--dry-run)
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

if $VERBOSE; then
	# shellcheck disable=SC2068
	echo \
		osxphotos export "$BACKUP_DIR" ${FLAGS[@]} \
		--download-missing --use-photokit \
		--retry 3 --ramdb \
		--exiftool --update --touch-file \
		--directory "{created.year}/{created.year}-{created.mm}/{created.year}-{created.mm}-{created.dd}"
fi

# download-missing. Forces Mac Photos to download missing photos
# use-photokit. Experimental new api for download-missing
# retry. For network drives if copy fails then how many time to try again
# ramdb. Put the librlary info in RAM for network copies
# exiftool. Use this external utlity to get all the tags from iCloud Photos
# update. check for photos already loaded
# touch-file. update the time created to the actual date the photo was taken
# directory use the template tag to create a nested set of directories
# shellcheck disable=SC2068
osxphotos export "$BACKUP_DIR" ${FLAGS[@]} \
	--download-missing --use-photokit \
	--retry 3 --ramdb \
	--exiftool --update --touch-file \
	--directory "{created.year}/{created.year}-{created.mm}/{created.year}-{created.mm}-{created.dd}"
