#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Allocate maximum RAM to Apple Silicon GPU for large local models.
## Ported from lib/include.ai.mk set-gpu-max-memory target.
##
## Usage: set-gpu-max-memory.sh
## Requires: sudo (adds sudoers entry on first run if missing)
## @author Rich Tong
#
set -ueo pipefail
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}

MEMORY="$(("$(sysctl -n hw.memsize)" / 2 ** 30))"
if ((MEMORY <= 16)); then
	MEMORY_GPU=2
elif ((MEMORY <= 32)); then
	MEMORY_GPU=4
elif ((MEMORY <= 64)); then
	MEMORY_GPU=5
elif ((MEMORY <= 128)); then
	MEMORY_GPU=9
else
	MEMORY_GPU=10
fi

# shellcheck disable=SC2004
LIMIT_MB=$(bc -l <<<"($MEMORY - $MEMORY_GPU)*1024" | cut -d. -f1)
echo "RAM: ${MEMORY}GB → GPU wired limit: ${LIMIT_MB}MB (reserve ${MEMORY_GPU}GB for system)"
sudo sysctl "iogpu.wired_limit_mb=$LIMIT_MB" ||
	echo "set-gpu-max-memory: sudo failed — run manually or add to sudoers"
