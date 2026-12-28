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
# One worktree at a time. Each pub get, build_runner and l10n run takes a few
# CPU cores and over a GB of memory, so several worktrees made at once used to
# start that many preps side by side. Now a single detached runner preps the
# waiting worktrees in `git worktree list` order. It holds
# <git common dir>/worktree-prep-runner.lock, a directory with one record named
# <runner PID>.<random> that holds the runner's start time. A hook call that
# finds a live runner still copies the files below and returns at once; the
# runner picks the new worktree up before it exits, and if it misses it the
# next hook call does. The record is stale, and the next hook call removes it,
# when ps shows the PID gone or started at another time, so a crashed runner
# blocks nothing. An empty lock directory older than a minute is stale too.
# This lock is separate from the full test lock in tool/heavy_lock.sh: prep
# never waits behind a test run.
#
# <worktree>/.worktree-prep.lock still means that worktree is being prepped.
# The runner writes its own PID and start time to an owner file in it, and
# removes the lock of a runner that died.
set -u
# Split $(worktrees) on newlines only, so a path with spaces stays one item.
IFS='
'

common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
main=$(dirname "$common")
lock="$common/worktree-prep-runner.lock"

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

# Every worktree this repo's tooling owns, i.e. under <main>/worktrees/, one per
# line. Worktrees somebody parked elsewhere are left alone.
worktrees() {
  git -C "$main" worktree list --porcelain 2>/dev/null |
    awk '/^worktree /{print substr($0,10)}' |
    while read -r wt; do
      case "$wt" in "$main/worktrees/"*) [ -d "$wt" ] && echo "$wt" ;; esac
    done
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
  if [ "$found" = 0 ] && [ -z "$(find "$lock" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then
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

# Remove a worktree lock whose owner runner died. Only the runner calls this,
# while it holds the runner lock. A lock with no owner file came from an older
# copy of this hook and is left alone, as before.
reclaim_worktree_lock() {
  owner="$1/.worktree-prep.lock/owner"
  [ -f "$owner" ] || return 0
  IFS='|' read -r opid osince < "$owner" 2>/dev/null || return 0
  [ "$opid" = "$$" ] && return 0
  stale "$opid" "$osince" || return 0
  rm -f "$owner" && rmdir "$1/.worktree-prep.lock" 2>/dev/null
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
    echo "prep finished $(date -u +%Y-%m-%dT%H:%M:%SZ) exit=$?"
  } >> .worktree-prep.log 2>> .worktree-prep.err
}

# The detached part. Preps waiting worktrees one by one, then lets go of the
# lock and looks once more, so a worktree a hook call skipped while we held the
# lock is never left behind. Each worktree is tried once per runner; a failed
# one waits for the next hook call, as before.
run_queue() {
  acquire_runner_lock || exit 0
  tried=" "
  while :; do
    while :; do
      next=""
      for wt in $(worktrees); do
        case "$tried" in *" $wt "*) continue ;; esac
        [ -f "$wt/.worktree-ready" ] && continue
        reclaim_worktree_lock "$wt"
        [ -d "$wt/.worktree-prep.lock" ] && continue
        next="$wt" && break
      done
      [ -n "$next" ] || break
      tried="$tried$next "
      mkdir "$next/.worktree-prep.lock" 2>/dev/null || continue
      printf '%s|%s\n' "$$" "$me" > "$next/.worktree-prep.lock/owner"
      copy_local_files "$next"
      (prep_one "$next")
      rm -f "$next/.worktree-prep.lock/owner"
      rmdir "$next/.worktree-prep.lock" 2>/dev/null
    done
    release_runner_lock
    waiting=""
    for wt in $(worktrees); do
      case "$tried" in *" $wt "*) continue ;; esac
      [ -f "$wt/.worktree-ready" ] || [ -d "$wt/.worktree-prep.lock" ] || waiting=1
    done
    [ -n "$waiting" ] && acquire_runner_lock && continue
    exit 0
  done
}

if [ "${1:-}" = "--run-queue" ]; then
  cd "$main" || exit 1
  run_queue
fi

waiting=""
for wt in $(worktrees); do
  # Marker means finished. Lock means a prep is already running.
  [ -f "$wt/.worktree-ready" ] && continue
  [ -d "$wt/.worktree-prep.lock" ] && continue
  copy_local_files "$wt"
  waiting="$waiting $(basename "$wt")"
done
[ -n "$waiting" ] || exit 0

# A live runner will reach these worktrees. Otherwise start one.
reclaim_runner_lock || exit 0
nohup sh "$0" --run-queue < /dev/null > /dev/null 2> /dev/null &

printf '{"systemMessage": "Preparing worktree (pub get, gen, l10n) in background, one at a time:%s. Watch <worktree>/.worktree-prep.log; .worktree-ready appears when it can compile."}\n' "$waiting"
exit 0
