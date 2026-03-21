#!/usr/bin/env bash
# vim: set noet ts=4 sw=4:
#
## Clean up orphaned Claude Code processes
## Kills leaked node, bash, and zombie processes left by Claude Code sessions
## @author Rich Tong
## @returns 0 on success
#
set -ueo pipefail && SCRIPTNAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR=${SCRIPT_DIR:=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}
DEBUGGING="${DEBUGGING:-false}"
VERBOSE="${VERBOSE:-false}"
FORCE="${FORCE:-false}"
DRY_RUN="${DRY_RUN:-false}"
KILL_SIGNAL="${KILL_SIGNAL:-TERM}"

OPTIND=1
export FLAGS="${FLAGS:-""}"

while getopts "hdvfn9" opt; do
	case "$opt" in
	h)
		cat <<-EOF
			Clean up orphaned Claude Code processes
			    usage: $SCRIPTNAME [ flags ]
			    flags:
			        -h help
			        -d $($DEBUGGING && echo "no ")debugging
			        -v $($VERBOSE && echo "not ")verbose
			        -f $($FORCE && echo "do not ")force kill all claude processes
			        -n $($DRY_RUN && echo "no ")dry run (show what would be killed)
			        -9 use SIGKILL instead of SIGTERM (default: $KILL_SIGNAL)

			Cleans up orphaned processes left by Claude Code sessions.
			Without -f, only kills orphaned/zombie processes.
			With -f, kills all Claude-related processes.

			Process count before and after is displayed.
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
		if $VERBOSE; then export FLAGS+=" -v "; fi
		;;
	f)
		FORCE="$($FORCE && echo false || echo true)"
		export FORCE
		;;
	n)
		DRY_RUN="$($DRY_RUN && echo false || echo true)"
		export DRY_RUN
		;;
	9)
		KILL_SIGNAL="KILL"
		;;
	*)
		echo "no flag -$opt"
		;;
	esac
done
shift $((OPTIND - 1))
# shellcheck disable=SC1091
if [[ -e "$SCRIPT_DIR/include.sh" ]]; then source "$SCRIPT_DIR/include.sh"; fi
source_lib lib-util.sh

# --- Before summary ---

log_verbose "Claude Code process cleanup"
before_total=$(ps -U "$USER" | wc -l | tr -d ' ')
# shellcheck disable=SC2009,SC2126 # pgrep lacks -E regex; grep -c won't exclude self
before_claude=$(ps aux | grep -i -E "claude|anthropic" | grep -v grep | wc -l | tr -d ' ')
before_zombies=$(ps aux | awk '$8 ~ /Z/' | wc -l | tr -d ' ')

cat <<-EOF
	Before:
	  Total user processes: $before_total
	  Claude-related:       $before_claude
	  Zombies:              $before_zombies
EOF

if $VERBOSE; then
	echo ""
	echo "Top process consumers:"
	ps -U "$USER" -o comm= | sort | uniq -c | sort -rn | head -10
fi

# --- Show targets ---

# shellcheck disable=SC2009 # pgrep lacks -E regex matching needed here
targets=$(ps aux | grep -i -E "claude|anthropic" | grep -v grep || true)
if $VERBOSE || $DRY_RUN; then
	echo ""
	if [[ -z $targets ]]; then
		echo "No Claude-related processes found"
	else
		cat <<-EOF
			Target processes:
			$targets
		EOF
	fi
fi

if $DRY_RUN; then
	log_warning "Dry run mode - no processes killed"
	exit 0
fi

# --- Kill ---

if $FORCE; then
	log_warning "Force mode: killing all Claude-related processes with SIG$KILL_SIGNAL"

	pkill "-$KILL_SIGNAL" -f "claude" 2>/dev/null || true
	pkill "-$KILL_SIGNAL" -f "node.*anthropic" 2>/dev/null || true

	if [[ $KILL_SIGNAL == "TERM" ]]; then
		sleep 2
		# shellcheck disable=SC2009,SC2126 # pgrep lacks -E regex; grep -c won't exclude self
		survived=$(ps aux | grep -i -E "claude|anthropic" | grep -v grep | wc -l | tr -d ' ')
		if [[ $survived -gt 0 ]]; then
			log_warning "$survived processes survived SIGTERM, sending SIGKILL"
			pkill -KILL -f "claude" 2>/dev/null || true
			pkill -KILL -f "node.*anthropic" 2>/dev/null || true
			sleep 1
		fi
	fi
else
	log_verbose "Cleaning orphaned processes (use -f to kill all)"

	zombie_pids=$(ps aux | awk '$8 ~ /Z/ {print $2}' || true)
	if [[ -n $zombie_pids ]]; then
		log_verbose "Killing zombie processes by signaling their parents"
		for zpid in $zombie_pids; do
			ppid=$(ps -o ppid= -p "$zpid" 2>/dev/null | tr -d ' ' || true)
			if [[ -n $ppid && $ppid -ne 1 ]]; then
				log_verbose "Killing parent $ppid of zombie $zpid"
				kill "-$KILL_SIGNAL" "$ppid" 2>/dev/null || true
			fi
		done
	fi

	orphan_pids=$(ps -eo pid,ppid,comm | awk '$2 == 1 && $3 ~ /node/ {print $1}' || true)
	if [[ -n $orphan_pids ]]; then
		log_verbose "Killing orphaned node processes reparented to PID 1"
		for opid in $orphan_pids; do
			if ps -p "$opid" -o args= 2>/dev/null | grep -qi -E "claude|anthropic"; then
				log_verbose "Killing orphaned process $opid"
				kill "-$KILL_SIGNAL" "$opid" 2>/dev/null || true
			fi
		done
	fi
fi

# --- After summary ---

sleep 1
after_total=$(ps -U "$USER" | wc -l | tr -d ' ')
# shellcheck disable=SC2009,SC2126 # pgrep lacks -E regex; grep -c won't exclude self
after_claude=$(ps aux | grep -i -E "claude|anthropic" | grep -v grep | wc -l | tr -d ' ')
after_zombies=$(ps aux | awk '$8 ~ /Z/' | wc -l | tr -d ' ')

cat <<-EOF

	After:
	  Total user processes: $after_total
	  Claude-related:       $after_claude
	  Zombies:              $after_zombies
EOF

if [[ $after_claude -eq 0 ]]; then
	echo "Clean: no Claude-related processes remaining"
else
	log_warning "$after_claude Claude-related processes still running"
	if ! $FORCE; then
		log_warning "Try: $SCRIPTNAME -f (force) or $SCRIPTNAME -f -9 (SIGKILL)"
	fi
fi
