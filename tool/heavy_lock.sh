#!/bin/sh
# Usage: sh tool/heavy_lock.sh <target> <command> [args...]
set -eu
target=$1
shift
if [ "${HEAVY_LOCK:-1}" = 0 ] || [ -n "${CRITALARM_HEAVY_PID:-}" ]; then
  exec "$@"
fi

lock=/tmp/critalarm-app-heavy-$(id -u).lock
unlocked() {
  echo "$target: cannot use $lock, running unlocked" >&2
  exec "$@"
}

start_time() {
  LC_ALL=C TZ=UTC0 ps -p "$1" -o lstart= 2>/dev/null
}

# Remove only our file. A second waiter clearing a stale PID must never
# delete a new owner's file.
release() {
  rm -f "$lock/$$" 2>/dev/null || :
  rmdir "$lock" 2>/dev/null || :
}

acquire() {
  mkdir -m 700 "$lock" 2>/dev/null || return 1
  if printf '%s|%s\n' "$started" "$target" 2>/dev/null > "$lock/$$"; then
    # A waiter may have reclaimed an empty lock before we wrote our PID.
    set -- "$lock"/*
    [ "$#" = 1 ] && [ "$1" = "$lock/$$" ] && return 0
  fi
  release
  return 1
}

started=$(start_time "$$") || unlocked "$@"
next_notice=0
until acquire; do
  # Retry if the holder exited between mkdir and the directory check.
  if [ ! -d "$lock" ] && acquire; then break; fi
  [ -d "$lock" ] && [ ! -L "$lock" ] && [ -w "$lock" ] && [ -x "$lock" ] || unlocked "$@"
  for owner in "$lock"/*; do
    [ -f "$owner" ] || continue
    pid=${owner##*/}
    case $pid in *[!0-9]*) unlocked "$@" ;; esac
    if ! IFS='|' read -r since held 2>/dev/null < "$owner"; then
      [ -f "$owner" ] || continue
      since='' held='job'
    fi
    if ! current=$(start_time "$pid") || { [ -n "$since" ] && [ "$current" != "$since" ]; }; then
      rm -f "$owner" 2>/dev/null || unlocked "$@"
      rmdir "$lock" 2>/dev/null || :
      continue 2
    fi
    now=$(date +%s)
    if [ "$now" -ge "$next_notice" ]; then
      echo "$target: waiting for $held held by PID $pid" >&2
      next_notice=$((now + 30))
    fi
    sleep 1
    continue 2
  done
  # Allow time to publish the PID before reclaiming an abandoned directory.
  sleep 1
  rmdir "$lock" 2>/dev/null || :
done

trap release EXIT
trap 'exit 143' TERM
trap 'exit 129' HUP
# A shell command can start children that ignore Ctrl-C. Only signal a
# process group led by this helper, never the calling shell's group.
trap 'trap "" TERM; kill -TERM "-$$" 2>/dev/null || :; exit 130' INT

CRITALARM_HEAVY_PID=$$ "$@"
