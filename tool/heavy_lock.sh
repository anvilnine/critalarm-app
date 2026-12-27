#!/bin/sh
# Usage: sh tool/heavy_lock.sh <target> <command> [args...]
set -eu
target=$1
shift
# The release scripts call make test under the same lock.
if [ "${HEAVY_LOCK:-1}" = 0 ] || [ -n "${CRITALARM_HEAVY_PID:-}" ]; then
  exec "$@"
fi

case $(uname -s) in
  Darwin) cache=$HOME/Library/Caches ;;
  *) cache=$HOME/.cache ;;
esac
lock=$cache/critalarm-app/heavy.lock
mkdir -p "${lock%/*}"

# Name the file after its owner. Two waiters clearing a dead PID cannot
# delete a new owner's file, and rmdir only removes an empty lock.
release() {
  rm -f "$lock/$$"
  rmdir "$lock" 2>/dev/null || :
}

acquire() {
  if ! mkdir "$lock" 2>/dev/null; then
    [ -d "$lock" ] && return 1
    # It may have disappeared between mkdir and the directory check.
    mkdir "$lock" || { [ -d "$lock" ] && return 1; exit 1; }
  fi
  trap release EXIT
  if ! printf '%s\n' "$target" > "$lock/$$"; then
    [ ! -d "$lock" ] || exit 1
    return 1
  fi
  # A waiter may have removed an empty directory before we wrote our PID.
  set -- "$lock"/*
  [ "$#" = 1 ] && [ "$1" = "$lock/$$" ] && return 0
  release
  return 1
}

stop() {
  if [ -n "${child:-}" ]; then
    kill "$child" 2>/dev/null || :
    wait "$child" || :
  fi
  exit "$1"
}
trap 'stop 130' INT
trap 'stop 143' TERM
trap 'stop 129' HUP
next_notice=0
until acquire; do
  empty=true
  for owner in "$lock"/*; do
    [ -f "$owner" ] || continue
    empty=false
    pid=${owner##*/}
    if ! kill -0 "$pid" 2>/dev/null; then
      rm -f "$owner"
      rmdir "$lock" 2>/dev/null && continue 2
      continue
    fi
    now=$(date +%s)
    if [ "$now" -ge "$next_notice" ] && IFS= read -r held < "$owner"; then
      echo "$target: waiting for $held held by PID $pid" >&2
      next_notice=$((now + 30))
    fi
  done
  sleep 1
  if "$empty"; then
    rmdir "$lock" 2>/dev/null || :
  fi
done

CRITALARM_HEAVY_PID=$$ "$@" <&0 &
child=$!
wait "$child"
