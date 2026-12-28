#!/usr/bin/env sh
# Get every git worktree ready to compile, without being asked twice.
#
# A fresh worktree only gets tracked files. In this repo that is not enough to
# build: .dart_tool/ is missing, *.g.dart and *.freezed.dart are git-ignored, and
# lib/gen/locale_keys.g.dart comes from a separate generator. So a new worktree
# does not compile until pub get, `make gen` and `make l10n` have all run.
#
# This scans every worktree instead of reading the command that triggered it, so
# it also repairs worktrees made before the hook existed. Safe to run on every
# tool call: a worktree with a .worktree-ready marker is skipped.
#
# The slow part runs detached, because a hook has seconds and codegen has
# minutes. Progress lands in <worktree>/.worktree-prep.log.
#
# One worktree at a time
# ----------------------
# Each pub get, build_runner and l10n run takes a few CPU cores and over a GB of
# memory, so several worktrees made at once used to start that many preps side
# by side. Now a single detached runner preps the waiting worktrees in turn.
# A queued worktree's .worktree-prep.log starts when its turn comes.
#
# Order: fresh worktrees first, in `git worktree list` order, then worktrees
# whose last prep failed at their current HEAD. Each is tried at most once per
# runner pass. A failed worktree gets a new runner of its own only after
# PREP_RETRY_AFTER seconds (default 300), so a prep that always fails does not
# run back to back, and a prep that failed because `git worktree add` was still
# checking out is tried again. A new commit counts as fresh. The failure marker
# is <worktree git dir>/worktree-prep-failed and holds the HEAD it failed at;
# git deletes it with the worktree.
#
# The runner lock is <git common dir>/worktree-prep-runner.lock, a directory
# with one record named <runner PID>.<random> that holds the runner's start
# time. A hook call that finds a live runner copies the files below, says once
# per worktree that it is queued, and returns. The runner picks the worktree up
# before it exits, and if it misses it the next hook call does. The record is
# stale, and the next hook call removes it, when ps shows the PID gone or
# started at another time. An empty lock directory older than a minute is
# stale too. This lock is separate from the full test lock in
# tool/heavy_lock.sh: prep never waits behind a test run.
#
# <worktree>/.worktree-prep.lock still means that worktree is being prepped.
# The runner writes an owner file in it: runner PID|runner start|prep process
# group|prep start in epoch seconds. Each prep runs in its own process group.
# A lock is stale when its runner is gone and no process of its prep group is
# left. A lock with no owner file comes from an older copy of this hook, or
# from a runner that died between mkdir and writing the owner; it is stale once
# older than PREP_TIMEOUT. The runner removes stale locks and names them in the
# hook message.
#
# Time limit: a prep that runs longer than PREP_TIMEOUT seconds (default 1800)
# has its process group stopped (TERM, then KILL after 10 s) and is marked
# failed, and the runner moves on. A group left by a dead runner is stopped
# the same way once it passes PREP_TIMEOUT.
#
# Stop a stuck prep by hand: read <worktree>/.worktree-prep.lock/owner, check
# that `ps -o lstart= -p <runner PID>` prints the runner start it holds, then
# `kill <runner PID>`. On TERM the runner stops the prep group and frees both
# locks. If the runner is already gone, check `ps -axo pid,pgid,command | awk
# -v g=<prep group> '$2==g'` lists only the prep's processes, then
# `kill -s TERM -- -<prep group>`.
set -u
# Split $(worktrees) on newlines only, so a path with spaces stays one item.
IFS='
'

common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
main=$(dirname "$common")
lock="$common/worktree-prep-runner.lock"

number_or() {
  case ${1:-} in ''|*[!0-9]*) echo "$2" ;; *) echo "$1" ;; esac
}
PREP_TIMEOUT=$(number_or "${PREP_TIMEOUT:-}" 1800)
PREP_RETRY_AFTER=$(number_or "${PREP_RETRY_AFTER:-}" 300)

start_time() {
  LC_ALL=C TZ=UTC0 ps -p "$1" -o lstart= 2>/dev/null
}

# Same rule as tool/heavy_lock.sh. A lookup error is not evidence that the
# process exited: ps returns 1 with no rows for a missing PID, and a new start
# time means the PID was reused.
stale() {
  status=0
  current=$(start_time "$1") || status=$?
  case $status in
    0) [ -n "$current" ] && [ -n "$2" ] && [ "$current" != "$2" ] ;;
    1) [ -z "$current" ] && ! kill -0 "$1" 2>/dev/null ;;
    *) return 1 ;;
  esac
}

# Seconds since a file or directory last changed. GNU stat first: BSD stat
# rejects -c, while GNU stat accepts -f with another meaning.
age_of() {
  m=$(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null) || return 1
  echo $(( $(date +%s) - m ))
}

older_than() {
  a=$(age_of "$1") && [ "$a" -gt "$2" ]
}

group_alive() {
  [ -n "$1" ] && ps -axo pgid= 2>/dev/null | awk -v g="$1" '$1 == g { f = 1 } END { exit !f }'
}

# Every worktree this repo's tooling owns, i.e. under <main>/worktrees/, one per
# line. Worktrees somebody parked elsewhere are left alone.
worktrees() {
  git -C "$main" worktree list --porcelain 2>/dev/null |
    awk '/^worktree /{print substr($0,10)}' |
    while read -r wt; do
      case "$wt" in "$main/worktrees/"*) [ -d "$wt" ] && echo "$wt" ;; esac
    done
}

admin_dir() {
  sed -n 's/^gitdir: //p' "$1/.git" 2>/dev/null
}

head_of() {
  git -C "$1" rev-parse -q --verify HEAD 2>/dev/null
}

# True when the last prep of this worktree failed at its current HEAD.
failed_here() {
  f="$(admin_dir "$1")/worktree-prep-failed"
  [ -f "$f" ] && [ "$(cat "$f" 2>/dev/null)" = "$(head_of "$1")" ]
}

# What a runner pass remembers about a worktree: its path, HEAD and the inode
# of its git dir, so a worktree removed and added again at the same path is new.
key_of() {
  # shellcheck disable=SC2012 # one path, only its inode is read
  inode=$(ls -di "$(admin_dir "$1")" 2>/dev/null | awk '{print $1}')
  echo "$1|$(head_of "$1")|$inode"
}

# Return 0 when a worktree lock can be removed, 2 when it can be removed once
# its prep group is stopped, 1 when it is live or absent.
worktree_lock_state() {
  d="$1/.worktree-prep.lock"
  [ -d "$d" ] || return 1
  if [ ! -f "$d/owner" ]; then
    older_than "$d" "$PREP_TIMEOUT" && return 0
    return 1
  fi
  IFS='|' read -r opid ostart ogroup oepoch < "$d/owner" 2>/dev/null || return 1
  [ "$opid" = "$$" ] && return 1
  case $opid in ''|*[!0-9]*) return 1 ;; esac
  stale "$opid" "$ostart" || return 1
  group_alive "$ogroup" || return 0
  case $oepoch in ''|*[!0-9]*) return 1 ;; esac
  [ $(( $(date +%s) - oepoch )) -gt "$PREP_TIMEOUT" ] && return 2
  return 1
}

# Stop a prep: its whole process group when it has one, else its PID.
stop_prep() {
  if [ -n "$2" ]; then
    kill -s TERM -- "-$2" 2>/dev/null
    n=0
    while group_alive "$2" && [ "$n" -lt 10 ]; do sleep 1; n=$((n + 1)); done
    group_alive "$2" && kill -s KILL -- "-$2" 2>/dev/null
  elif [ -n "$1" ]; then
    kill -s TERM "$1" 2>/dev/null
  fi
}

# Runner only, while it holds the runner lock. Return 0 if the lock is gone.
reclaim_worktree_lock() {
  d="$1/.worktree-prep.lock"
  [ -d "$d" ] || return 0
  state=0
  worktree_lock_state "$1" || state=$?
  case $state in
    1) return 1 ;;
    2) stop_prep "" "$ogroup"
       echo "stopped prep group $ogroup left by runner $opid after ${PREP_TIMEOUT}s" >> "$1/.worktree-prep.log" ;;
  esac
  rm -f "$d/owner" "$d/owner.tmp" 2>/dev/null
  rmdir "$d" 2>/dev/null
}

# Remove the runner lock if its holder is gone. Return 1 while a live runner,
# or a runner that has not written its record yet, holds it.
reclaim_runner_lock() {
  [ -d "$lock" ] || return 0
  found=0
  for record in "$lock"/*.?*; do
    [ -f "$record" ] || continue
    found=1
    pid=${record##*/}
    pid=${pid%%.*}
    case $pid in ''|*[!0-9]*) continue ;; esac
    since=$(cat "$record" 2>/dev/null) || return 1
    stale "$pid" "$since" || return 1
    rm -f "$record" 2>/dev/null || return 1
  done
  if [ "$found" = 0 ] && ! older_than "$lock" 60; then
    return 1
  fi
  rmdir "$lock" 2>/dev/null
}

# Take the runner lock for this process. Return 1 if another runner has it.
acquire_runner_lock() {
  reclaim_runner_lock || return 1
  mkdir -m 700 "$lock" 2>/dev/null || return 1
  me=$(start_time "$$")
  if record=$(mktemp "$lock/$$.XXXXXXXXXX" 2>/dev/null) &&
     printf '%s\n' "$me" > "$record" 2>/dev/null; then
    # Another runner may have reclaimed the empty directory before our record.
    set -- "$lock"/*
    [ "$#" = 1 ] && [ "$1" = "$record" ] && return 0
  fi
  [ -n "${record:-}" ] && rm -f "$record" 2>/dev/null
  rmdir "$lock" 2>/dev/null
  return 1
}

release_runner_lock() {
  rm -f "$record" 2>/dev/null
  rmdir "$lock" 2>/dev/null
}

# Carry over the files git cannot: all git-ignored, all machine-local.
# google-services.json and GoogleService-Info.plist are kept out of this
# public repo on purpose. Android has one per store flavor: play's is placed
# below, and without it a play build fails at
# :app:processPlayReleaseGoogleServices. The galaxy and huawei ones are
# symlinks into secrets/ in the main checkout; cp copies what they point at.
# Google.xcconfig is generated, not tracked, and is regenerated below from
# the copied .env anyway; it is in this list only so a worktree made without
# a .env still inherits a working one.
copy_local_files() {
  wt="$1"
  for f in .env .env.local .claude/settings.local.json \
           android/app/src/galaxy/google-services.json \
           android/app/src/huawei/google-services.json \
           android/key.properties \
           ios/Runner/GoogleService-Info.plist \
           ios/Flutter/Google.xcconfig; do
    if [ -f "$main/$f" ] && [ ! -e "$wt/$f" ]; then
      mkdir -p "$(dirname "$wt/$f")"
      cp "$main/$f" "$wt/$f"
    fi
  done
  # The play file has two homes. A branch with the store flavors reads it from
  # android/app/src/play/ and refuses a copy at android/app/. A branch cut
  # before them reads it from android/app/. Either main checkout layout feeds
  # either branch.
  play_json=""
  for candidate in "$main/android/app/src/play/google-services.json" "$main/android/app/google-services.json"; do
    [ -f "$candidate" ] && play_json="$candidate" && break
  done
  if [ -n "$play_json" ]; then
    if grep -q 'flavorDimensions += "store"' "$wt/android/app/build.gradle.kts" 2>/dev/null; then
      play_to="$wt/android/app/src/play/google-services.json"
    else
      play_to="$wt/android/app/google-services.json"
    fi
    if [ ! -e "$play_to" ]; then
      mkdir -p "$(dirname "$play_to")"
      cp "$play_json" "$play_to"
    fi
  fi
}

# The prep itself, run by `sh <this file> --prep-one <worktree>` in its own
# process group.
prep_one() {
  cd "$1" || return 1
  {
    echo "prep started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    # iOS only. Info.plist reads GOOGLE_REVERSED_CLIENT_ID from this file to
    # register the URL scheme Google Sign-In needs, and it is gitignored, so a
    # fresh worktree has none. Regenerated from the .env copied above rather
    # than copied, so it always matches that worktree's .env.
    #
    # Not fatal: Dart work does not need it, and every Makefile target that
    # builds iOS depends on google-xcconfig, so an iOS build regenerates it
    # and fails loudly there if .env is short a value.
    if ! ./scripts/gen-google-xcconfig.sh; then
      echo "WARNING: gen-google-xcconfig failed. iOS Google sign-in will not work in this worktree until .env has GOOGLE_IOS_CLIENT_ID."
    fi
    fvm flutter pub get && make gen && make l10n && touch .worktree-ready
    rc=$?
    echo "prep finished $(date -u +%Y-%m-%dT%H:%M:%SZ) exit=$rc"
  } >> .worktree-prep.log 2>> .worktree-prep.err
}

# Start "$@" in the background in a new process group. Sets prep_pid, and
# prep_group when the group was made, so stop_prep never signals the group of
# the runner or of whatever started it.
start_in_group() {
  if command -v setsid > /dev/null 2>&1; then
    setsid "$@" < /dev/null &
  elif command -v perl > /dev/null 2>&1; then
    perl -e 'setpgrp(0, 0); exec @ARGV or exit 127' "$@" < /dev/null &
  else
    "$@" < /dev/null &
  fi
  prep_pid=$!
  prep_group=""
  n=0
  while [ "$n" -lt 20 ]; do
    g=$(ps -o pgid= -p "$prep_pid" 2>/dev/null | tr -d ' ')
    [ "$g" = "$prep_pid" ] && prep_group=$g && return 0
    [ -z "$g" ] && return 0
    sleep 0.1 2>/dev/null || sleep 1
    n=$((n + 1))
  done
}

write_owner() {
  printf '%s|%s|%s|%s\n' "$$" "$me" "$2" "$3" > "$1/.worktree-prep.lock/owner.tmp" &&
    mv -f "$1/.worktree-prep.lock/owner.tmp" "$1/.worktree-prep.lock/owner"
}

prep_worktree() {
  wt=$1
  mkdir "$wt/.worktree-prep.lock" 2>/dev/null || return 0
  current_wt=$wt
  prep_pid=""
  prep_group=""
  write_owner "$wt" "" ""
  rm -f "$(admin_dir "$wt")/worktree-prep-announced" 2>/dev/null
  copy_local_files "$wt"
  start_in_group sh "$self" --prep-one "$wt"
  write_owner "$wt" "$prep_group" "$(date +%s)"
  waited=0
  timed_out=0
  while kill -0 "$prep_pid" 2>/dev/null; do
    if [ "$waited" -ge "$PREP_TIMEOUT" ]; then
      timed_out=1
      stop_prep "$prep_pid" "$prep_group"
      break
    fi
    sleep 1
    waited=$((waited + 1))
  done
  wait "$prep_pid" 2>/dev/null
  if [ "$timed_out" = 1 ]; then
    echo "prep stopped after ${PREP_TIMEOUT}s (PREP_TIMEOUT)" >> "$wt/.worktree-prep.log"
  fi
  if [ -f "$wt/.worktree-ready" ]; then
    rm -f "$(admin_dir "$wt")/worktree-prep-failed" 2>/dev/null
  else
    head_of "$wt" > "$(admin_dir "$wt")/worktree-prep-failed" 2>/dev/null
  fi
  finish_worktree
}

finish_worktree() {
  [ -n "${current_wt:-}" ] || return 0
  rm -f "$current_wt/.worktree-prep.lock/owner" "$current_wt/.worktree-prep.lock/owner.tmp" 2>/dev/null
  rmdir "$current_wt/.worktree-prep.lock" 2>/dev/null
  current_wt=""
}

# shellcheck disable=SC2329 # called through trap
# On TERM or INT, stop the running prep group and free both locks.
on_signal() {
  if [ -n "${current_wt:-}" ]; then
    stop_prep "$prep_pid" "$prep_group"
    echo "prep stopped: runner $$ was signalled" >> "$current_wt/.worktree-prep.log"
    finish_worktree
  fi
  release_runner_lock
  exit 143
}

# A worktree a runner may take now: not ready, not live-locked, and not tried
# in this pass. Sets kind to fresh or failed.
takeable() {
  [ -f "$1/.worktree-ready" ] && return 1
  case "$tried" in *" $(key_of "$1") "*) return 1 ;; esac
  if [ -d "$1/.worktree-prep.lock" ]; then
    worktree_lock_state "$1" || [ "$?" = 2 ] || return 1
  fi
  if failed_here "$1"; then kind=failed; else kind=fresh; fi
}

# Pick the next worktree into $next: fresh ones first, then failed ones.
pick_next() {
  next=""
  for want in fresh failed; do
    for wt in $(worktrees); do
      takeable "$wt" || continue
      [ "$kind" = "$want" ] || continue
      k=$(key_of "$wt")
      tried="$tried$k "
      if reclaim_worktree_lock "$wt"; then next=$wt; return 0; fi
    done
  done
}

# The detached part. Each pass preps every takeable worktree once. Then it
# lets go of the lock and looks once more for fresh work, so a worktree a hook
# call skipped while we held the lock is never left behind.
run_queue() {
  acquire_runner_lock || exit 0
  trap on_signal TERM INT
  while :; do
    tried=" "
    while :; do
      pick_next
      [ -n "$next" ] || break
      prep_worktree "$next"
    done
    release_runner_lock
    more=""
    for wt in $(worktrees); do
      takeable "$wt" && [ "$kind" = fresh ] && more=1 && break
    done
    [ -n "$more" ] && acquire_runner_lock && continue
    exit 0
  done
}

case "$0" in /*) self=$0 ;; *) self="$(pwd)/$0" ;; esac

if [ "${1:-}" = "--prep-one" ]; then
  prep_one "$2"
  exit $?
fi

if [ "${1:-}" = "--run-queue" ]; then
  cd "$main" || exit 1
  run_queue
fi

# The hook call: copy files, decide what waits, start a runner if none is live.
waiting=""
reclaims=""
for wt in $(worktrees); do
  # Marker means finished.
  [ -f "$wt/.worktree-ready" ] && continue
  if [ -d "$wt/.worktree-prep.lock" ]; then
    # Lock means a prep is running, unless its owner is gone.
    worktree_lock_state "$wt" || [ "$?" = 2 ] || continue
    reclaims="$reclaims $(basename "$wt")"
  elif failed_here "$wt"; then
    f="$(admin_dir "$wt")/worktree-prep-failed"
    older_than "$f" "$PREP_RETRY_AFTER" || continue
  fi
  copy_local_files "$wt"
  waiting="$waiting
$wt"
done
[ -n "$waiting" ] || exit 0

# Say each queued worktree once, not on every tool call.
announce() {
  out=""
  for wt in $waiting; do
    [ -n "$wt" ] || continue
    a="$(admin_dir "$wt")/worktree-prep-announced"
    [ -f "$a" ] && continue
    : > "$a" 2>/dev/null
    out="$out $(basename "$wt")"
  done
  echo "$out"
}

if reclaim_runner_lock; then
  nohup sh "$self" --run-queue < /dev/null > /dev/null 2> /dev/null &
  names=$(announce)
  [ -n "$names$reclaims" ] || exit 0
  msg=""
  [ -n "$names" ] && msg="Preparing worktrees (pub get, gen, l10n) in the background, one at a time:$names."
  [ -n "$reclaims" ] && msg="$msg Taking over the stale prep lock of:$reclaims."
  printf '{"systemMessage": "%s Watch <worktree>/.worktree-prep.log; it starts when that worktree'"'"'s turn comes, and .worktree-ready appears when it can compile."}\n' "$msg"
else
  names=$(announce)
  [ -n "$names" ] || exit 0
  holder=""
  for r in "$lock"/*.?*; do [ -f "$r" ] && holder=$r && break; done
  hpid=${holder##*/}
  hpid=${hpid%%.*}
  hsince=$(sed 's/ *$//' "$holder" 2>/dev/null)
  printf '{"systemMessage": "Worktree prep queued:%s, behind prep runner PID %s since %s UTC."}\n' "$names" "${hpid:-unknown}" "${hsince:-unknown}"
fi
exit 0
