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
# Which worktree next: fresh worktrees first, in `git worktree list` order,
# then worktrees whose last prep failed at their current HEAD and failed more
# than PREP_RETRY_AFTER seconds ago (default 300). The same rule picks inside a
# pass, in the last look before the runner exits, and in the hook call, so a
# prep that always fails does not run back to back, and a prep that failed
# because `git worktree add` was still checking out is tried again. A new
# commit counts as fresh. Deleting .worktree-ready asks for a new prep. The
# failure marker is <worktree git dir>/worktree-prep-failed; it holds the HEAD
# the prep failed at, and git deletes it with the worktree.
#
# Locks
# -----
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
# Its owner file reads: runner PID|runner start|leader PID|process group|
# leader start|prep start in epoch seconds. The runner writes the first two.
# Each prep runs in its own process group, and the group leader writes the
# rest, by rename, before the prep starts; the runner waits for it. So a runner
# that dies at any point leaves no prep, or a prep with a full record.
#
# A lock whose runner is gone is stale when its leader is gone too, or when
# the leader fields are still empty after 10 s. While a dead runner's leader is
# alive, no runner starts any prep, so there is still one prep at a time. A
# lock with no owner file comes from an older copy of this hook, or from a
# runner that died between mkdir and writing owner; it is stale once older than
# PREP_TIMEOUT. The runner removes stale locks and the hook names them.
#
# Signals
# -------
# A process group is signalled only while its recorded leader is alive with
# the recorded PID and the recorded `ps -o lstart=`. If the leader is gone or
# does not match, nothing is signalled and the group counts as gone, because
# its group ID may belong to some other process by now. A group with no record
# is never signalled.
#
# Time limit: a prep past PREP_TIMEOUT seconds (default 1800) gets TERM to its
# group, then KILL after 10 s while the leader still matches. It is marked
# failed and the runner moves on. A dead runner's group is stopped the same way
# once PREP_TIMEOUT has passed since its recorded start.
#
# Stop a stuck prep by hand: `kill <runner PID>`, after checking that
# `ps -o lstart= -p <runner PID>` prints the runner start in
# <worktree>/.worktree-prep.lock/owner. On TERM the runner stops the prep group
# under the same check and frees both locks. If the runner is gone, check that
# `ps -o lstart= -p <leader PID>` prints the leader start in owner, then
# `kill -s TERM -- -<process group>`.
#
# The runner and each prep run from a copy of this file under the git common
# dir, worktree-prep-run.<runner PID>.sh, so editing or removing the worktree
# the hook was called from does not touch a running queue. The runner deletes
# its copy when it exits, and removes copies of runners that are gone.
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

# The recorded leader is alive with the recorded PID and start time.
leader_matches() {
  [ -n "$1" ] && [ -n "$2" ] && [ "$(start_time "$1")" = "$2" ]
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

ctime_of() {
  stat -c %Z "$1" 2>/dev/null || stat -f %c "$1" 2>/dev/null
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
  git -C "$1" rev-parse --absolute-git-dir 2>/dev/null
}

head_of() {
  git -C "$1" rev-parse -q --verify HEAD 2>/dev/null
}

# True when the last prep of this worktree failed at its current HEAD.
failed_here() {
  failed_file="$(admin_dir "$1")/worktree-prep-failed"
  [ -f "$failed_file" ] && [ "$(cat "$failed_file" 2>/dev/null)" = "$(head_of "$1")" ]
}

mark_failed() {
  head_of "$1" > "$(admin_dir "$1")/worktree-prep-failed" 2>/dev/null
}

# What a runner remembers about a worktree: path, HEAD, the inode of its git
# dir and the change time of its .git file, so a worktree removed and added
# again at the same path is new.
key_of() {
  a=$(admin_dir "$1")
  # shellcheck disable=SC2012 # one path, only its inode is read
  inode=$(ls -di "$a" 2>/dev/null | awk '{print $1}')
  echo "$1|$(head_of "$1")|$inode|$(ctime_of "$1/.git")"
}

read_owner() {
  opid="" ostart="" olead="" ogroup="" olstart="" oepoch=""
  [ -f "$1/.worktree-prep.lock/owner" ] || return 1
  IFS='|' read -r opid ostart olead ogroup olstart oepoch < "$1/.worktree-prep.lock/owner" 2>/dev/null
  return 0
}

# Send a signal to a prep, only while its leader still matches the record.
signal_prep() {
  leader_matches "$2" "$4" || return 1
  if [ -n "$3" ] && [ "$3" = "$2" ]; then
    kill -s "$1" -- "-$3" 2>/dev/null
  else
    kill -s "$1" "$2" 2>/dev/null
  fi
  return 0
}

# Stop a prep: TERM, then KILL after 10 s, each only while the leader matches.
stop_prep() {
  signal_prep TERM "$1" "$2" "$3" || return 0
  n=0
  while leader_matches "$1" "$3" && [ "$n" -lt 10 ]; do sleep 1; n=$((n + 1)); done
  signal_prep KILL "$1" "$2" "$3" || :
}

# State of a worktree lock:
#   0 stale, remove it
#   1 live, absent, or a runner that may still publish its leader
#   2 a dead runner's prep, leader verified, past PREP_TIMEOUT: stop it
#   3 a dead runner's prep, leader verified, still within PREP_TIMEOUT
worktree_lock_state() {
  d="$1/.worktree-prep.lock"
  [ -d "$d" ] || return 1
  if ! read_owner "$1"; then
    older_than "$d" "$PREP_TIMEOUT" && return 0
    return 1
  fi
  case $opid in ''|*[!0-9]*) older_than "$d" "$PREP_TIMEOUT" && return 0; return 1 ;; esac
  [ "$opid" = "$$" ] && return 1
  stale "$opid" "$ostart" || return 1
  if [ -z "$olead" ]; then
    older_than "$d/owner" 10 && return 0
    return 1
  fi
  leader_matches "$olead" "$olstart" || return 0
  case $oepoch in ''|*[!0-9]*) return 3 ;; esac
  [ $(( $(date +%s) - oepoch )) -gt "$PREP_TIMEOUT" ] && return 2
  return 3
}

remove_worktree_lock() {
  rm -f "$1/.worktree-prep.lock/owner" "$1/.worktree-prep.lock"/owner.tmp* 2>/dev/null
  rmdir "$1/.worktree-prep.lock" 2>/dev/null
}

# Runner only. Remove a stale worktree lock, stopping a verified dead runner's
# prep that is past PREP_TIMEOUT first. Return 0 if the lock is gone.
reclaim_worktree_lock() {
  [ -d "$1/.worktree-prep.lock" ] || return 0
  state=0
  worktree_lock_state "$1" || state=$?
  case $state in
    1|3) return 1 ;;
    2) stop_prep "$olead" "$ogroup" "$olstart"
       echo "prep of dead runner $opid stopped after ${PREP_TIMEOUT}s (PREP_TIMEOUT)" >> "$1/.worktree-prep.log"
       mark_failed "$1" ;;
  esac
  remove_worktree_lock "$1"
}

# Runner only. Stop dead runners' preps that are past PREP_TIMEOUT. Return 0
# while a dead runner's verified prep is still within its time, which means no
# new prep may start.
orphan_running() {
  blocked=1
  for wt in $(worktrees); do
    [ -d "$wt/.worktree-prep.lock" ] || continue
    state=0
    worktree_lock_state "$wt" || state=$?
    case $state in
      2) reclaim_worktree_lock "$wt" ;;
      3) blocked=0 ;;
    esac
  done
  return "$blocked"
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

# The prep itself.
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

# `--prep-one <worktree> <runner PID>`, run as the leader of a new process
# group. Publish leader PID, group and start time, then prep.
lead_prep() {
  wt=$1
  d="$wt/.worktree-prep.lock"
  read_owner "$wt" && [ "$opid" = "$2" ] || exit 1
  group=$(ps -o pgid= -p "$$" 2>/dev/null | tr -d ' ')
  [ "$group" = "$$" ] || group=""
  printf '%s|%s|%s|%s|%s|%s\n' "$opid" "$ostart" "$$" "$group" "$(start_time "$$")" "$(date +%s)" \
    > "$d/owner.tmp.$$" 2>/dev/null && mv -f "$d/owner.tmp.$$" "$d/owner" || exit 1
  # A trapped signal is reset in children, so the prep commands still get it,
  # while the leader stays until its running command ends. That keeps the
  # group checkable for the KILL that may follow.
  trap 'exit 143' TERM INT
  prep_one "$wt"
  exit $?
}

# Start "$@" in the background as the leader of a new process group.
start_in_group() {
  if command -v setsid > /dev/null 2>&1; then
    setsid "$@" < /dev/null &
  elif command -v perl > /dev/null 2>&1; then
    perl -e 'setpgrp(0, 0); exec @ARGV or exit 127' "$@" < /dev/null &
  else
    "$@" < /dev/null &
  fi
  prep_pid=$!
}

prep_worktree() {
  wt=$1
  mkdir "$wt/.worktree-prep.lock" 2>/dev/null || return 0
  lead="" lgroup="" lstart=""
  current_wt=$wt
  printf '%s|%s||||\n' "$$" "$me" > "$wt/.worktree-prep.lock/owner.tmp" &&
    mv -f "$wt/.worktree-prep.lock/owner.tmp" "$wt/.worktree-prep.lock/owner"
  rm -f "$(admin_dir "$wt")/worktree-prep-announced" 2>/dev/null
  copy_local_files "$wt"
  start_in_group sh "$script" --prep-one "$wt" "$$"
  # Wait for the leader's record, up to 10 s.
  n=0
  while [ "$n" -lt 100 ]; do
    if read_owner "$wt" && [ "$olead" = "$prep_pid" ]; then
      lead=$olead lgroup=$ogroup lstart=$olstart
      break
    fi
    kill -0 "$prep_pid" 2>/dev/null || break
    sleep 0.1 2>/dev/null || sleep 1
    n=$((n + 1))
  done
  waited=0
  timed_out=0
  if [ -n "$lead" ]; then
    while leader_matches "$lead" "$lstart"; do
      if [ "$waited" -ge "$PREP_TIMEOUT" ]; then
        timed_out=1
        stop_prep "$lead" "$lgroup" "$lstart"
        break
      fi
      sleep 1
      waited=$((waited + 1))
    done
    wait "$prep_pid" 2>/dev/null
  elif kill -0 "$prep_pid" 2>/dev/null; then
    echo "prep leader $prep_pid published no record; left alone" >> "$wt/.worktree-prep.log"
  else
    wait "$prep_pid" 2>/dev/null
  fi
  if [ "$timed_out" = 1 ]; then
    echo "prep stopped after ${PREP_TIMEOUT}s (PREP_TIMEOUT)" >> "$wt/.worktree-prep.log"
  fi
  if [ -f "$wt/.worktree-ready" ]; then
    rm -f "$(admin_dir "$wt")/worktree-prep-failed" 2>/dev/null
  else
    mark_failed "$wt"
  fi
  remove_worktree_lock "$wt"
  current_wt=""
}

cleanup_runner() {
  [ -n "${script:-}" ] && rm -f "$script" 2>/dev/null
}

# shellcheck disable=SC2329 # called through trap
# On TERM or INT, stop the running prep under the leader check and free both
# locks.
on_signal() {
  if [ -n "${current_wt:-}" ]; then
    stop_prep "$lead" "$lgroup" "$lstart"
    echo "prep stopped: runner $$ was signalled" >> "$current_wt/.worktree-prep.log"
    remove_worktree_lock "$current_wt"
  fi
  release_runner_lock
  cleanup_runner
  exit 143
}

# A worktree a runner may take now: not ready, its lock absent or stale, fresh
# or a failed one due for a retry, and tried fewer than 3 times by this runner.
# Sets kind to fresh or failed.
takeable() {
  [ -f "$1/.worktree-ready" ] && return 1
  if [ -d "$1/.worktree-prep.lock" ]; then
    worktree_lock_state "$1" || [ "$?" = 2 ] || return 1
  fi
  if failed_here "$1"; then
    older_than "$failed_file" "$PREP_RETRY_AFTER" || return 1
    kind=failed
  else
    kind=fresh
  fi
  k=$(key_of "$1")
  [ "$(printf '%s\n' "$tried" | grep -c -F -x -e "$k")" -lt 3 ]
}

# Pick the next worktree into $next: fresh ones first, then due retries.
pick_next() {
  next=""
  for want in fresh failed; do
    for wt in $(worktrees); do
      takeable "$wt" || continue
      [ "$kind" = "$want" ] || continue
      tried="$tried
$k"
      if reclaim_worktree_lock "$wt"; then next=$wt; return 0; fi
    done
  done
}

any_takeable() {
  for wt in $(worktrees); do
    takeable "$wt" && return 0
  done
  return 1
}

# The detached part. Preps takeable worktrees one by one. Then it lets go of
# the lock and looks once more with the same rule, so a worktree a hook call
# skipped while we held the lock is never left behind.
run_queue() {
  # Run from a copy named after this runner, and remove copies of runners
  # that are gone.
  for f in "$common"/worktree-prep-run.*.sh; do
    [ -f "$f" ] || continue
    p=${f##*/worktree-prep-run.}
    p=${p%.sh}
    case $p in ''|*[!0-9]*) continue ;; esac
    kill -0 "$p" 2>/dev/null || rm -f "$f"
  done
  find "$common" -maxdepth 1 -name 'worktree-prep-new.*' -mmin +60 -exec rm -f {} + 2>/dev/null
  script="$common/worktree-prep-run.$$.sh"
  case "$self" in
    "$common"/worktree-prep-new.*) mv -f "$self" "$script" || script="" ;;
    *) cp "$self" "$script" || script="" ;;
  esac
  [ -n "$script" ] || exit 1

  acquire_runner_lock || { cleanup_runner; exit 0; }
  trap on_signal TERM INT
  tried=""
  while :; do
    while :; do
      if orphan_running; then
        any_takeable || break
        sleep 5
        continue
      fi
      pick_next
      [ -n "$next" ] || break
      prep_worktree "$next"
    done
    release_runner_lock
    if any_takeable && acquire_runner_lock; then continue; fi
    cleanup_runner
    exit 0
  done
}

case "$0" in /*) self=$0 ;; *) self="$(pwd)/$0" ;; esac

if [ "${1:-}" = "--prep-one" ]; then
  lead_prep "$2" "$3"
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
    # Lock means a prep is running, unless it is stale or past its time.
    state=0
    worktree_lock_state "$wt" || state=$?
    case $state in 0|2) ;; *) continue ;; esac
    reclaims="$reclaims $(basename "$wt")"
  elif failed_here "$wt"; then
    older_than "$failed_file" "$PREP_RETRY_AFTER" || continue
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
    # A runner may have taken it since the scan above.
    case " $reclaims " in
      *" $(basename "$wt") "*) ;;
      *) [ -d "$wt/.worktree-prep.lock" ] && continue ;;
    esac
    a="$(admin_dir "$wt")/worktree-prep-announced"
    [ -f "$a" ] && continue
    : > "$a" 2>/dev/null
    out="$out $(basename "$wt")"
  done
  echo "$out"
}

if reclaim_runner_lock; then
  copy=$(mktemp "$common/worktree-prep-new.XXXXXXXXXX" 2>/dev/null) && cp "$self" "$copy" || copy=$self
  nohup sh "$copy" --run-queue < /dev/null > /dev/null 2> /dev/null &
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
