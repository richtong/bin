#!/usr/bin/env bash
## Launch LM Studio with GPU acceleration disabled.
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi

log_verbose "$SCRIPTNAME: launching LM Studio with GPU disabled"
open -a "LM Studio" --args --disable-gpu
