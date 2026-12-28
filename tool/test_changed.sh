#!/bin/sh
# Runs only the tests that cover what this branch changed: changed test files,
# plus every test file that imports a changed lib file. For implementers.
# The full suite (`make test`) is the orchestrator's, once per merge.
# Usage: sh tool/test_changed.sh [base]   (base defaults to origin/main)
set -eu
base=${1:-origin/main}
changed=$( { git diff --name-only "$base"...HEAD; git diff --name-only; git ls-files --others --exclude-standard; } | sort -u)
tests=$(printf '%s\n' "$changed" | grep '^test/.*_test\.dart$' || true)
set --
for f in $(printf '%s\n' "$changed" | grep '^lib/.*\.dart$' | grep -v '\.g\.dart$\|\.freezed\.dart$' || true); do
  [ -f "$f" ] || continue
  set -- "$@" -e "package:critalarm/${f#lib/}'"
done
if [ "$#" -gt 0 ]; then
  # Search all test files once, including local files ignored by git.
  if command -v rg >/dev/null 2>&1; then
    hits=$(rg --no-config --hidden --no-ignore -Fl -g '*_test.dart' "$@" test) || [ "$?" -eq 1 ]
  else
    hits=$(grep -Frl --include='*_test.dart' "$@" test) || [ "$?" -eq 1 ]
  fi
  tests="$tests
$hits"
fi
tests=$(printf '%s\n' "$tests" | grep . | sort -u | while read -r t; do if [ -f "$t" ]; then echo "$t"; fi; done)
if [ -z "$tests" ]; then
  echo "No test covers the changed files. Nothing to run."
  exit 0
fi
echo "Running $(printf '%s\n' "$tests" | wc -l | tr -d ' ') test files:"
printf '  %s\n' $tests
# shellcheck disable=SC2086
fvm flutter test -j "${TEST_JOBS:-4}" $tests
