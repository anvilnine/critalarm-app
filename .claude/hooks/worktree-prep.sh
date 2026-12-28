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
# Preps take turns on one lock per user through tool/heavy_lock.sh, with
# HEAVY_LOCK_NAME=prep so they never wait behind a full test run. While a
# worktree waits, its log gets "prep: waiting for prep held by PID N" every 30 s.
set -u

common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
main=$(dirname "$common")
# The helper from the same checkout as this hook, so both always match.
helper="$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd)/tool/heavy_lock.sh"

started=""
while read -r wt; do
  [ "$wt" = "$main" ] && continue
  [ -d "$wt" ] || continue
  # Only worktrees this repo's tooling owns, i.e. under <main>/worktrees/.
  # Worktrees somebody parked elsewhere are left alone.
  case "$wt" in "$main/worktrees/"*) ;; *) continue ;; esac
  # Marker means finished. Lock means a prep is already running.
  [ -f "$wt/.worktree-ready" ] && continue
  [ -d "$wt/.worktree-prep.lock" ] && continue
  # Git can still list an old path after a manual move. Before creating a
  # lock or copying local files, check both ends of the worktree link.
  [ -f "$wt/.git" ] || continue
  admin=$(git -C "$wt" rev-parse --absolute-git-dir 2>/dev/null) || continue
  [ "${admin%/*}" = "$common/worktrees" ] || continue
  back=$(cat "$admin/gitdir" 2>/dev/null) || continue
  case $back in /*) ;; *) back="$admin/$back" ;; esac
  case $back in */.git) ;; *) continue ;; esac
  back=$(cd -P "${back%/.git}" 2>/dev/null && pwd -P) || continue
  [ "$back" = "$wt" ] || continue
  # Track the git dir by inode so a queued prep can follow a move and
  # skip a replacement checkout at the same path.
  token=$(ls -di "$admin" 2>/dev/null) || continue
  [ -n "$token" ] || continue
  mkdir "$wt/.worktree-prep.lock" 2>/dev/null || continue

  # Carry over the files git cannot: all git-ignored, all machine-local.
  # google-services.json and GoogleService-Info.plist are kept out of this
  # public repo on purpose. Android has one per store flavor: play's is placed
  # below, and without it a play build fails at
  # :app:processPlayReleaseGoogleServices. The galaxy and huawei ones are
  # symlinks into secrets/ in the main checkout; cp copies what they point at.
  # Google.xcconfig is generated, not tracked, and is regenerated below from
  # the copied .env anyway; it is in this list only so a worktree made without
  # a .env still inherits a working one.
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

  # A FIFO without a reader would stall every prep waiting for this one.
  for log in "$wt/.worktree-prep.log" "$wt/.worktree-prep.err"; do
    if { [ -e "$log" ] && [ ! -f "$log" ]; } || ! (: >> "$log") 2>/dev/null; then
      rmdir "$wt/.worktree-prep.lock" 2>/dev/null
      continue 2
    fi
  done
  set -- sh
  [ -f "$helper" ] && [ -r "$helper" ] && set -- env HEAVY_LOCK_NAME=prep sh "$helper" prep sh
  # shellcheck disable=SC2016 # the script expands in the child shell
  nohup "$@" -c '
    unset HEAVY_LOCK_NAME
    # Print the worktree'"'"'s current path. Fail if its git dir is gone or new,
    # if the path is outside <main>/worktrees/, or if the checkout there does
    # not use that git dir.
    here() {
      [ "$(ls -di "$2" 2>/dev/null)" = "$3" ] || return 1
      p=$(cat "$2/gitdir" 2>/dev/null) || return 1
      case $p in /*) ;; *) p="$2/$p" ;; esac
      case $p in */.git) ;; *) return 1 ;; esac
      p=$(cd -P "${p%/.git}" 2>/dev/null && pwd -P) || return 1
      case $p in "$4/worktrees/"*) ;; *) return 1 ;; esac
      [ -f "$p/.git" ] || return 1
      [ "$(git -C "$p" rev-parse --absolute-git-dir 2>/dev/null)" = "$2" ] || return 1
      printf "%s\n" "$p"
    }
    wt=$(here "$@") || exit 0
    cd "$wt" || exit 1
    # Reuse the logs opened before waiting. Descriptor 3 holds the error log.
    {
      echo "prep started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
      # iOS only. Info.plist reads GOOGLE_REVERSED_CLIENT_ID from this file to
      # register the URL scheme Google Sign-In needs, and it is gitignored, so a
      # fresh worktree has none. Regenerated from the .env copied above rather
      # than copied, so it always matches that worktree'"'"'s .env.
      #
      # Not fatal: Dart work does not need it, and every Makefile target that
      # builds iOS depends on google-xcconfig, so an iOS build regenerates it
      # and fails loudly there if .env is short a value.
      if ! ./scripts/gen-google-xcconfig.sh; then
        echo "WARNING: gen-google-xcconfig failed. iOS Google sign-in will not work in this worktree until .env has GOOGLE_IOS_CLIENT_ID."
      fi
      fvm flutter pub get && make gen && make l10n && here "$@" > /dev/null && touch .worktree-ready
      echo "prep finished $(date -u +%Y-%m-%dT%H:%M:%SZ) exit=$?"
    } >&2 2>&3
    here "$@" > /dev/null && rmdir .worktree-prep.lock 2>/dev/null
  ' _ "$wt" "$admin" "$token" "$main" > /dev/null 2>> "$wt/.worktree-prep.log" 3>> "$wt/.worktree-prep.err" &

  started="$started $(basename "$wt")"
done << EOF
$(git worktree list --porcelain 2>/dev/null | awk '/^worktree /{print substr($0,10)}')
EOF

if [ -n "$started" ]; then
  printf '{"systemMessage": "Preparing worktree (pub get, gen, l10n) in background:%s. Watch <worktree>/.worktree-prep.log; .worktree-ready appears when it can compile."}\n' "$started"
fi
exit 0
