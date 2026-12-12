#!/bin/bash

set -u
# A git hook sets GIT_DIR and others; left set, the tests' git commands would
# write into that repository instead of their own.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/lib.sh"

usage() {
  printf 'usage: /bin/bash tests/manager.test.sh [--match <text>] [<area>...]\n'
  exit 1
}

match=""
areas=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --match)
      [ "$#" -ge 2 ] || usage
      match=$2
      shift 2
      ;;
    *)
      areas+=("$1")
      shift
      ;;
  esac
done

area_files=()
if [ "${#areas[@]}" -eq 0 ]; then
  for file in "$TESTS_DIR"/test-*.sh; do
    [ -f "$file" ] && area_files+=("$file")
  done
else
  for area in "${areas[@]}"; do
    if [ ! -f "$TESTS_DIR/test-$area.sh" ]; then
      printf 'unknown test area: %s (no %s)\n' "$area" "$TESTS_DIR/test-$area.sh"
      exit 1
    fi
    area_files+=("$TESTS_DIR/test-$area.sh")
  done
fi

suite_base="${TMPDIR:-/tmp}"
suite_base="${suite_base%/}"
SUITE_TMP=$(mktemp -d "$suite_base/manager-tests.XXXXXX") || exit 1
# On macOS TMPDIR is under /var/folders, a symlink; the scripts and git report
# physical paths, so the tests must too.
SUITE_TMP=$(cd "$SUITE_TMP" && pwd -P) || exit 1
trap 'rm -rf "$SUITE_TMP"' EXIT

SAFE_PATH=$(path_without claude agy) || exit 1
TEST_RUNNER_PID=$$

duplicates=$(
  for file in ${area_files[@]+"${area_files[@]}"}; do
    sed -En 's/^[[:space:]]*(function[[:space:]]+)?(test_[A-Za-z0-9_]+)[[:space:]]*([({].*)?$/\2/p' "$file"
  done | sort | uniq -d
)
if [ -n "$duplicates" ]; then
  printf 'duplicate test: %s\n' $duplicates
  exit 1
fi

for file in ${area_files[@]+"${area_files[@]}"}; do
  . "$file" || {
    printf 'cannot load %s\n' "$file"
    exit 1
  }
done

tests=""
for name in $(declare -F | sed -n 's/^declare -f \(test_[A-Za-z0-9_]*\)$/\1/p'); do
  case "$name" in *"$match"*) tests+="$name " ;; esac
done
if [ -z "$tests" ]; then
  printf 'no tests found\n'
  exit 1
fi

failed=0
for name in $tests; do
  test_dir="$SUITE_TMP/$name"
  mark="$SUITE_TMP/$name.failed"
  log="$SUITE_TMP/$name.log"
  mkdir "$test_dir"
  (
    unset CLAUDE_CODE_SESSION_ID ANTIGRAVITY_CONVERSATION_ID
    TEST_TMP="$test_dir"
    TEST_FAIL_MARK="$mark"
    HOME="$TEST_TMP/home"
    CLAUDE_CONFIG_DIR="$HOME/.claude"
    PATH="$SAFE_PATH"
    MANAGER="$TEST_TMP/manager"
    export TEST_TMP HOME CLAUDE_CONFIG_DIR PATH MANAGER TEST_RUNNER_PID
    hash -r
    mkdir "$HOME" || exit 2
    new_manager "$MANAGER" || exit 2
    cd "$TEST_TMP" || exit 2
    "$name"
  ) > "$log" 2>&1
  rc=$?
  if [ "$rc" -eq 0 ] && [ ! -e "$mark" ]; then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL %s\n' "$name"
    cat "$log"
    if [ "$rc" -ne 0 ]; then
      printf '  (test exited with status %s)\n' "$rc"
    fi
    failed=$((failed + 1))
  fi
  rm -rf "$test_dir"
done

if [ "$failed" -gt 0 ]; then
  printf '%s test(s) failed\n' "$failed"
  exit 1
fi
exit 0
