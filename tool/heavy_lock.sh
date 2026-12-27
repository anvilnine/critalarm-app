#!/bin/sh
# Usage: sh tool/heavy_lock.sh <target> <command> [args...]
set -eu
target=$1
shift
if [ "${HEAVY_LOCK:-1}" = 0 ] || [ -n "${CRITALARM_HEAVY_PID:-}" ]; then
  exec "$@"
fi

began=$(date +%s)
limit=${HEAVY_LOCK_WAIT:-1200}
if ! [ "$limit" -ge 0 ] 2>/dev/null; then
  echo "$target: invalid HEAVY_LOCK_WAIT, using 1200 seconds" >&2
  limit=1200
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

# Return 1 for a busy or unavailable directory, 2 for a failed record write.
acquire() {
  mkdir -m 700 "$lock" 2>/dev/null || return 1
  result=2
  # A late waiter must never remove a new record for a reused PID.
  if record=$(mktemp "$lock/$$.XXXXXXXXXX" 2>/dev/null); then
    if printf '%s|%s|%s\n' "$started" "$target" "$pgid" 2>/dev/null > "$record"; then
      # A waiter may have reclaimed an empty lock before we wrote our PID.
      set -- "$lock"/*
      [ "$#" = 1 ] && [ "$1" = "$record" ] && return 0
      result=1
    fi
    rm -f "$record" 2>/dev/null || :
  fi
  rmdir "$lock" 2>/dev/null || :
  return "$result"
}

find_owner() {
  for owner in "$lock"/*.?*; do
    [ -f "$owner" ] || continue
    pid=${owner##*/}
    pid=${pid%%.*}
    case $pid in ''|*[!0-9]*) continue ;; esac
    return 0
  done
  return 1
}

describe_holder() {
  command_name=$(ps -p "$pid" -o comm= 2>/dev/null) || command_name=$held
  reason="waiting for $held held by PID $pid (${command_name##*/}, group ${group:-unknown})"
  hint=". Stop it with Ctrl-C in its terminal"
  if [ -n "$pgid" ] && [ "$group" != "$pgid" ] && [ "$group" -gt 1 ] 2>/dev/null; then
    leader=$(ps -p "$group" -o comm= 2>/dev/null) || leader=''
    case ${leader##*/} in
      make|gmake|fvm|flutter|dart|dartvm)
        hint="$hint, or check ps -g $group before signalling the group" ;;
    esac
  fi
}

# Reclaim a dead owner's exact record. Give a new holder one poll to
# publish its record before trying to remove an empty directory.
reclaim() {
  if find_owner; then
    empty=0
    if ! IFS='|' read -r since held group 2>/dev/null < "$owner"; then
      since='' held='job' group=''
    fi
    if ! stale "$pid" "$since"; then
      waiting_for_holder=1
      return 1
    fi
    if ! rm -f "$owner" 2>/dev/null; then
      reason="cannot remove stale record $owner"
      return 1
    fi
  elif [ "$empty" -eq 0 ]; then
    empty=1
    reason="waiting for an owner record in $lock"
    return 1
  fi
  if ! rmdir "$lock" 2>/dev/null; then
    reason="cannot remove $lock after checking its owner"
    return 1
  fi
  empty=0
}

try_lock() {
  if [ -z "$started" ]; then
    if ! started=$(start_time "$$") || [ -z "$started" ]; then
      started=''
      reason="cannot read the start time of PID $$"
      return 1
    fi
  fi
  if [ -d "$lock" ]; then
    reclaim || return 1
  fi
  if acquire; then
    return 0
  elif [ "$?" -eq 2 ]; then
    reason="cannot write the owner record in $lock"
  else
    reason="cannot create $lock"
  fi
  return 1
}

# Every failed attempt shares one deadline, even if the blocker changes.
check_deadline() {
  now=$(date +%s)
  if [ "$((now - began))" -ge "$limit" ]; then
    if [ "$waiting_for_holder" = 1 ]; then describe_holder; fi
    echo "warning: $target: $reason. Wait limit of ${limit}s reached, running unlocked" >&2
    exec "$@"
  fi
}

pgid=$(ps -o pgid= -p "$$" 2>/dev/null | tr -d '[:space:]')
started=''
empty=0
next_notice=0
while :; do
  if [ -f "$lock" ] || [ -L "$lock" ]; then
    echo "warning: $target: cannot use $lock, running unlocked" >&2
    exec "$@"
  fi
  waiting_for_holder=0
  if try_lock; then
    # exec keeps our PID and start time. The next waiter reclaims the record.
    export CRITALARM_HEAVY_PID=$$
    exec "$@"
  fi

  check_deadline "$@"
  if [ "$now" -ge "$next_notice" ]; then
    hint=''
    if [ "$waiting_for_holder" = 1 ]; then describe_holder; fi
    echo "$target: $reason$hint" >&2
    next_notice=$((now + 30))
  fi
  sleep 1
  check_deadline "$@"
done
