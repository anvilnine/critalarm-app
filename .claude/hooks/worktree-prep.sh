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
# Each prep takes a few CPU cores and over a GB of memory, so a single detached
# runner preps waiting worktrees in turn. A queued worktree's
# .worktree-prep.log starts when its turn comes. A hook call that finds a live
# runner copies the files below, says once per worktree that it is queued, and
# returns. The runner looks once more after it lets go of its lock, so it does
# not miss a worktree queued while it held the lock.
#
# Which worktree next: fresh ones first, in `git worktree list` order, then ones
# whose last prep failed at their current HEAD more than PREP_RETRY_AFTER
# seconds ago (default 300). A new commit counts as fresh. Deleting
# .worktree-ready asks for a new prep. The failure marker is
# <worktree git dir>/worktree-prep-failed, holding the failed HEAD; git deletes
# it with the worktree.
#
# This hook never sends a signal to any process
# ---------------------------------------------
# A prep still running after PREP_TIMEOUT seconds (default 1800) is left
# running. The runner logs it, marks the worktree failed and moves on. The
# worktree keeps its lock until that prep ends, so no second prep starts in it.
#
# Locks
# -----
# Runner lock: <git common dir>/worktree-prep-runner.lock, a directory with one
# record named <runner PID>.<random> holding the runner's start time. It is
# stale, and the next hook call removes it, when ps shows the PID gone or
# started at another time, or when the directory is empty and over a minute
# old. It is separate from the full test lock in tool/heavy_lock.sh.
#
# Worktree lock: <worktree>/.worktree-prep.lock, with an owner file:
# runner PID|runner start|leader PID|process group|leader start|prep start
# (epoch seconds)|worktree key. The runner writes its fields and the key
# (path|git dir inode|.git change time|HEAD). The prep runs as the leader of
# its own process group and fills in its fields by rename before the prep
# starts. Start times are `LC_ALL=C TZ=UTC0 ps -o lstart=`.
#
# A leader counts as alive while ps shows its PID with the recorded start
# time, or while ps fails to answer. When a dead runner's leader is alive, no
# runner starts a prep until PREP_TIMEOUT has passed since the recorded start;
# after that the prep is left running and skipped. A lock is stale when its
# runner and leader are both gone, or the leader fields are still empty 10 s
# after the runner died. A lock with no owner file (an older copy of this hook,
# or a runner that died at mkdir) is stale once older than PREP_TIMEOUT.
# The runner writes a failure marker or removes its own lock only while the
# worktree key still matches the one recorded at prep start, so a worktree
# replaced during its prep keeps its new state.
#
# Stop a hung prep by hand: from <worktree>/.worktree-prep.lock/owner, check
# that `LC_ALL=C TZ=UTC0 ps -o lstart= -p <leader PID>` prints the leader start,
# then `kill -s TERM -- -<process group>`. The next hook call clears the lock.
#
# The runner and each prep run from a copy of this file in the git common dir,
# worktree-prep-run.<runner PID>.sh, so editing or removing the worktree the
# hook was called from does not touch a running queue.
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

# A recorded leader is alive: its PID exists and ps shows the recorded start
# time, or ps cannot answer.
leader_alive() {
  [ -n "$1" ] && kill -0 "$1" 2>/dev/null || return 1
  status=0
  current=$(start_time "$1") || status=$?
  [ "$status" = 0 ] && [ -n "$current" ] && [ "$current" != "$2" ] && return 1
  return 0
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

# path|git dir inode|.git change time|HEAD. A worktree removed and added again
# at the same path gets a new key.
key_of() {
  # shellcheck disable=SC2012 # one path, only its inode is read
  inode=$(ls -di "$(admin_dir "$1")" 2>/dev/null | awk '{print $1}')
  ctime=$(stat -c %Z "$1/.git" 2>/dev/null || stat -f %c "$1/.git" 2>/dev/null)
  echo "$1|$inode|$ctime|$(head_of "$1")"
}

# True when the last prep of this worktree failed at its current HEAD.
failed_here() {
  failed_file="$(admin_dir "$1")/worktree-prep-failed"
  [ -f "$failed_file" ] && [ "$(cat "$failed_file" 2>/dev/null)" = "$(head_of "$1")" ]
}

# Write or clear the failure marker, only if the worktree is the one the key
# was taken from.
set_failed() {
  [ "$(key_of "$1")" = "$2" ] || return 1
  head_of "$1" > "$(admin_dir "$1")/worktree-prep-failed" 2>/dev/null
}

clear_failed() {
  [ "$(key_of "$1")" = "$2" ] || return 0
  rm -f "$(admin_dir "$1")/worktree-prep-failed" 2>/dev/null
}

read_owner() {
  opid="" ostart="" olead="" olstart="" oepoch="" okey=""
  [ -f "$1/.worktree-prep.lock/owner" ] || return 1
  IFS='|' read -r opid ostart olead _group olstart oepoch okey < "$1/.worktree-prep.lock/owner" 2>/dev/null
  return 0
}

remove_worktree_lock() {
  rm -f "$1/.worktree-prep.lock/owner" "$1/.worktree-prep.lock"/owner.tmp* 2>/dev/null
  rmdir "$1/.worktree-prep.lock" 2>/dev/null
}

past_timeout() {
  case $oepoch in ''|*[!0-9]*) return 1 ;; esac
  [ $(( $(date +%s) - oepoch )) -gt "$PREP_TIMEOUT" ]
}

# State of a worktree lock, after read_owner:
#   0 stale: remove it
#   1 live, absent, or a runner whose leader may still publish
#   2 a prep left running past PREP_TIMEOUT: skip it, do not wait for it
#   3 a dead runner's prep, still within PREP_TIMEOUT: start no prep
worktree_lock_state() {
  d="$1/.worktree-prep.lock"
  [ -d "$d" ] || return 1
  if ! read_owner "$1"; then
    older_than "$d" "$PREP_TIMEOUT" && return 0
    return 1
  fi
  case $opid in ''|*[!0-9]*) older_than "$d" "$PREP_TIMEOUT" && return 0; return 1 ;; esac
  if [ "$opid" != "$$" ]; then
    stale "$opid" "$ostart" || return 1
    if [ -z "$olead" ]; then
      older_than "$d/owner" 10 && return 0
      return 1
    fi
  fi
  [ -n "$olead" ] || return 1
  leader_alive "$olead" "$olstart" || return 0
  past_timeout && return 2
  [ "$opid" = "$$" ] && return 1
  return 3
}

# Runner only. Clear stale locks, mark preps left past PREP_TIMEOUT as failed
# once, and return 0 while a dead runner's prep blocks new preps.
scan_locks() {
  blocked=1
  for wt in $(worktrees); do
    [ -d "$wt/.worktree-prep.lock" ] || continue
    state=0
    worktree_lock_state "$wt" || state=$?
    case $state in
      0) remove_worktree_lock "$wt" ;;
      2) if [ -n "$okey" ] && ! failed_here "$wt" && set_failed "$wt" "$okey"; then
           echo "prep of $wt still running after ${PREP_TIMEOUT}s as PID $olead; left running, moving on" >> "$wt/.worktree-prep.log"
         fi ;;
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
  d="$1/.worktree-prep.lock"
  read_owner "$1" && [ "$opid" = "$2" ] || exit 1
  started=$(start_time "$$")
  [ -n "$started" ] || exit 1
  group=$(ps -o pgid= -p "$$" 2>/dev/null | tr -d ' ')
  [ "$group" = "$$" ] || group=""
  printf '%s|%s|%s|%s|%s|%s|%s\n' "$opid" "$ostart" "$$" "$group" "$started" "$(date +%s)" "$okey" \
    > "$d/owner.tmp.$$" 2>/dev/null && mv -f "$d/owner.tmp.$$" "$d/owner" || exit 1
  prep_one "$1"
  exit $?
}

prep_worktree() {
  wt=$1
  k=$(key_of "$wt")
  # No TERM or INT between mkdir and the owner record, so a lock is never left
  # without one by a signal.
  trap '' TERM INT
  if ! mkdir "$wt/.worktree-prep.lock" 2>/dev/null; then
    trap on_signal TERM INT
    return 0
  fi
  printf '%s|%s|||||%s\n' "$$" "$me" "$k" > "$wt/.worktree-prep.lock/owner.tmp" &&
    mv -f "$wt/.worktree-prep.lock/owner.tmp" "$wt/.worktree-prep.lock/owner"
  trap on_signal TERM INT
  rm -f "$(admin_dir "$wt")/worktree-prep-announced" 2>/dev/null
  copy_local_files "$wt"
  # Its own process group, so a person can stop the whole prep by hand.
  if command -v setsid > /dev/null 2>&1; then
    setsid sh "$script" --prep-one "$wt" "$$" < /dev/null &
  elif command -v perl > /dev/null 2>&1; then
    perl -e 'setpgrp(0, 0); exec @ARGV or exit 127' sh "$script" --prep-one "$wt" "$$" < /dev/null &
  else
    sh "$script" --prep-one "$wt" "$$" < /dev/null &
  fi
  child=$!
  # Watch the child: by its leader record once published, by PID before.
  lead="" lstart=""
  waited=0
  while :; do
    if [ -z "$lead" ] && read_owner "$wt" && [ "$olead" = "$child" ]; then
      lead=$olead lstart=$olstart
    fi
    if [ -n "$lead" ]; then
      leader_alive "$lead" "$lstart" || break
    else
      kill -0 "$child" 2>/dev/null || break
    fi
    if [ "$waited" -ge "$PREP_TIMEOUT" ]; then
      echo "prep of $wt still running after ${PREP_TIMEOUT}s as PID $child; left running, moving on" >> "$wt/.worktree-prep.log"
      set_failed "$wt" "$k"
      return 0
    fi
    sleep 1
    waited=$((waited + 1))
  done
  # The child is gone, so this returns at once.
  wait "$child" 2>/dev/null
  if [ -f "$wt/.worktree-ready" ]; then clear_failed "$wt" "$k"; else set_failed "$wt" "$k"; fi
  # Remove the lock only if it is still ours and the worktree is the same one.
  if read_owner "$wt" && [ "$opid" = "$$" ] && [ "${okey%|*}" = "${k%|*}" ]; then
    remove_worktree_lock "$wt"
  fi
}

cleanup_runner() {
  [ -n "${script:-}" ] && rm -f "$script" 2>/dev/null
}

# shellcheck disable=SC2329 # called through trap
# On TERM or INT, free the runner lock and exit. The worktree lock and its
# owner record stay, so the next hook call sees a live leader or a stale lock.
on_signal() {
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
    worktree_lock_state "$1" || return 1
  fi
  if failed_here "$1"; then
    older_than "$failed_file" "$PREP_RETRY_AFTER" || return 1
    kind=failed
  else
    kind=fresh
  fi
  tk=$(key_of "$1")
  [ "$(printf '%s\n' "$tried" | grep -c -F -x -e "$tk")" -lt 3 ]
}

# Pick the next worktree into $next: fresh ones first, then due retries.
pick_next() {
  next=""
  for want in fresh failed; do
    for wt in $(worktrees); do
      takeable "$wt" || continue
      [ "$kind" = "$want" ] || continue
      tried="$tried
$tk"
      [ -d "$wt/.worktree-prep.lock" ] && remove_worktree_lock "$wt"
      [ -d "$wt/.worktree-prep.lock" ] && continue
      next=$wt
      return 0
    done
  done
}

any_takeable() {
  for wt in $(worktrees); do
    takeable "$wt" && return 0
  done
  return 1
}

# The detached part. Preps takeable worktrees one by one, then lets go of the
# lock and looks once more with the same rule.
run_queue() {
  # Run from a copy named after this runner; remove copies of runners that are
  # gone.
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
      if scan_locks; then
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
    # Lock means a prep is running, unless it is stale.
    worktree_lock_state "$wt" || continue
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
