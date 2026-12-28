#!/bin/sh
# Usage: sh tool/heavy_lock.sh <target> <command> [args...]
# HEAVY_LOCK_NAME picks a separate lock (letters, digits, dashes; default heavy).
set -eu
target=$1
shift
name=${HEAVY_LOCK_NAME:-heavy}
case $name in
  *[!a-z0-9-]*) echo "$target: invalid HEAVY_LOCK_NAME, using heavy" >&2; name=heavy ;;
esac
# Skip only when this same lock is already held further up, so a worktree prep
# started inside a locked test run still takes the prep lock.
if [ "${HEAVY_LOCK:-1}" = 0 ] ||
   { [ -n "${CRITALARM_HEAVY_PID:-}" ] && [ "${CRITALARM_HEAVY_LOCK:-heavy}" = "$name" ]; }; then
  exec "$@"
fi

limit=${HEAVY_LOCK_WAIT:-1200}
if ! [ "$limit" -ge 0 ] 2>/dev/null; then
  echo "$target: invalid HEAVY_LOCK_WAIT, using 1200 seconds" >&2
  limit=1200
fi
lock=/tmp/critalarm-app-$name-$(id -u).lock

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
        hint="$hint, or check ps -eo pid,pgid,comm | awk -v g=$group '\$2==g' before signalling the group" ;;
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
  if [ -d "$lock" ]; then
    # A holder or a directory that disappears during reclaim is contention.
    setup_failures=0
    reclaim || return 1
  fi
  if [ -z "$started" ]; then
    if ! started=$(start_time "$$") || [ -z "$started" ]; then
      started=''
      setup_failures=$((setup_failures + 1))
      reason="cannot read the start time of PID $$"
      return 1
    fi
  fi
  if acquire; then
    return 0
  elif [ "$?" -eq 2 ]; then
    reason="cannot write the owner record in $lock"
  else
    reason="cannot create $lock"
  fi
  if [ -e "$lock" ]; then
    setup_failures=0
  else
    setup_failures=$((setup_failures + 1))
  fi
  return 1
}

pgid=$(ps -o pgid= -p "$$" 2>/dev/null | tr -d '[:space:]')
started=''
empty=0
waited=0
setup_failures=0
while :; do
  if [ -f "$lock" ] || [ -L "$lock" ]; then
    echo "warning: $target: cannot use $lock, running unlocked" >&2
    exec "$@"
  fi
  waiting_for_holder=0
  if try_lock; then
    # exec keeps our PID and start time. The next waiter reclaims the record.
    export CRITALARM_HEAVY_PID=$$ CRITALARM_HEAVY_LOCK="$name"
    exec "$@"
  fi

  # Count one-second sleeps so clock changes cannot extend the wait.
  if [ "$waited" -lt "$limit" ]; then
    if [ $((waited % 30)) -eq 0 ]; then
      hint=''
      if [ "$waiting_for_holder" = 1 ]; then describe_holder; fi
      echo "$target: $reason$hint" >&2
    fi
    sleep 1
    waited=$((waited + 1))
  fi

  if [ "$waited" -ge "$limit" ]; then
    if [ "$waiting_for_holder" = 1 ]; then describe_holder; fi
    warning="Wait limit of ${limit}s reached"
    break
  elif [ "$setup_failures" -ge 30 ]; then
    warning="30 consecutive lock setup failures"
    break
  fi
done

echo "warning: $target: $reason. $warning, running unlocked" >&2
exec "$@"
