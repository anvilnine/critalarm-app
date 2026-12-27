#!/bin/sh
# Usage: sh tool/heavy_lock.sh <target> <command> [args...]
set -eu
target=$1
shift
if [ "${HEAVY_LOCK:-1}" = 0 ] || [ -n "${CRITALARM_HEAVY_PID:-}" ]; then
  exec "$@"
fi

lock=/tmp/critalarm-app-heavy-$(id -u).lock

start_time() {
  LC_ALL=C TZ=UTC0 ps -p "$1" -o lstart= 2>/dev/null
}

# A lookup error is not evidence that the job exited. ps returns 1 with
# no rows for a missing PID. A new start time means the PID was reused.
stale() {
  status=0
  current=$(start_time "$1") || status=$?
  case $status in
    0) [ -n "$current" ] && [ -n "$2" ] && [ "$current" != "$2" ] ;;
    # Keep waiting if the process is reachable despite an empty result.
    1) [ -z "$current" ] && ! kill -0 "$1" 2>/dev/null ;;
    *) return 1 ;;
  esac
}

# Bound failures in the helper, never the time spent waiting for a job.
retry() {
  reason=$1
  shift
  failures=$((failures + 1))
  if [ "$failures" -eq 1 ]; then
    echo "$target: $reason, retrying" >&2
  elif [ "$failures" -ge 30 ]; then
    echo "$target: $reason after 30 tries, running unlocked" >&2
    exec "$@"
  fi
  sleep 1
}

acquire() {
  mkdir -m 700 "$lock" 2>/dev/null || return 1
  # A late waiter must never remove a new record for a reused PID.
  if record=$(mktemp "$lock/$$.XXXXXXXXXX" 2>/dev/null); then
    if printf '%s|%s|%s\n' "$started" "$target" "$pgid" 2>/dev/null > "$record"; then
      # A waiter may have reclaimed an empty lock before we wrote our PID.
      set -- "$lock"/*
      [ "$#" = 1 ] && [ "$1" = "$record" ] && return 0
    fi
    rm -f "$record" 2>/dev/null || :
  fi
  rmdir "$lock" 2>/dev/null || :
  return 1
}

failures=0
until started=$(start_time "$$") && [ -n "$started" ]; do
  retry "cannot read the start time of PID $$" "$@"
done
pgid=$(ps -o pgid= -p "$$" 2>/dev/null | tr -d '[:space:]')
failures=0
next_notice=0
until acquire; do
  if [ ! -w /tmp ] || [ -f "$lock" ] || [ -L "$lock" ]; then
    echo "$target: cannot use $lock, running unlocked" >&2
    exec "$@"
  fi
  # Another waiter can reclaim the directory between any two checks.
  if [ ! -d "$lock" ]; then
    retry "cannot create $lock" "$@"
    continue
  fi
  failures=0
  for owner in "$lock"/*; do
    [ -f "$owner" ] || continue
    pid=${owner##*/}
    pid=${pid%%.*}
    case $pid in ''|*[!0-9]*) continue ;; esac
    if ! IFS='|' read -r since held group 2>/dev/null < "$owner"; then
      [ -f "$owner" ] || continue
      since='' held='job' group=''
    fi
    if stale "$pid" "$since"; then
      # Concurrent waiters can only remove the dead owner's file.
      rm -f "$owner" 2>/dev/null || sleep 1
      rmdir "$lock" 2>/dev/null || :
      continue 2
    fi
    now=$(date +%s)
    if [ "$now" -ge "$next_notice" ]; then
      stop="To stop it, press Ctrl-C in its terminal"
      if [ -n "$pgid" ] && [ "$group" != "$pgid" ] && [ "$group" -gt 1 ] 2>/dev/null; then
        stop="$stop or run kill -TERM -$group"
      fi
      echo "$target: waiting for $held held by PID $pid. $stop" >&2
      next_notice=$((now + 30))
    fi
    sleep 1
    continue 2
  done
  # Allow time to publish the PID before reclaiming an abandoned directory.
  sleep 1
  rmdir "$lock" 2>/dev/null || :
done

# exec preserves the recorded PID and start time. The next waiter reclaims
# the record when the job exits, including after SIGKILL.
export CRITALARM_HEAVY_PID=$$
exec "$@"
