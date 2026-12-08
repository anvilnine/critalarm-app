#!/bin/sh
# Runs only the tests that cover what this branch changed: changed test files,
# plus every test file that imports a changed lib file. For implementers.
# The full suite (`make test`) is the orchestrator's, once per merge.
# Usage: sh tool/test_changed.sh [base]   (base defaults to origin/main)
set -eu
base=${1:-origin/main}
changed=$( { git diff --name-only "$base"...HEAD; git diff --name-only; git ls-files --others --exclude-standard; } | sort -u)
tests=$(printf '%s\n' "$changed" | grep '^test/.*_test\.dart$' || true)
for f in $(printf '%s\n' "$changed" | grep '^lib/.*\.dart$' | grep -v '\.g\.dart$\|\.freezed\.dart$' || true); do
  [ -f "$f" ] || continue
  hits=$(grep -rl --include='*_test.dart' "package:critalarm/${f#lib/}'" test || true)
  tests="$tests
$hits"
done
tests=$(printf '%s\n' "$tests" | grep . | sort -u | while read -r t; do if [ -f "$t" ]; then echo "$t"; fi; done)
if [ -z "$tests" ]; then
  echo "No test covers the changed files. Nothing to run."
  exit 0
fi
echo "Running $(printf '%s\n' "$tests" | wc -l | tr -d ' ') test files:"
printf '  %s\n' $tests
# shellcheck disable=SC2086
fvm flutter test -j "${TEST_JOBS:-4}" $tests
