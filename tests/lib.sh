# shellcheck shell=bash
# Helpers for the tests, sourced by tests/manager.test.sh. They run on macOS
# bash 3.2 under `set -u`.

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
TESTS_DIR="$REPO_ROOT/tests"

# Printed on stderr so that a failure inside $(...) still reaches the test's log.
_fail() {
  printf '  FAIL: %s\n' "$*" >&2
  if [ -n "${TEST_FAIL_MARK:-}" ]; then
    : > "$TEST_FAIL_MARK"
  fi
  return 1
}

assert_eq() {
  [ "$1" = "$2" ] && return 0
  _fail "${3:-values differ}: expected [$1], got [$2]"
}

assert_contains() {
  case "$1" in *"$2"*) return 0 ;; esac
  _fail "${3:-text missing}: [$2] not found in [$1]"
}

assert_not_contains() {
  case "$1" in *"$2"*) ;; *) return 0 ;; esac
  _fail "${3:-unexpected text}: [$2] found in [$1]"
}

assert_exit() {
  [ "$1" = "$2" ] && return 0
  _fail "exit code: expected $1, got $2"
}

assert_file() {
  if [ -e "$1" ] || [ -L "$1" ]; then return 0; fi
  _fail "file missing: $1"
}

assert_no_file() {
  if [ -e "$1" ] || [ -L "$1" ]; then
    _fail "file should not exist: $1"
    return 1
  fi
  return 0
}

path_without() {
  local out rest entry file name tool skip names links
  names=$(IFS=-; printf '%s' "$*")
  out=$(mktemp -d "${TEST_TMP:-${SUITE_TMP:-${TMPDIR:-/tmp}}}/path-without-$names.XXXXXX") || return 1
  rest="$PATH:"
  while [ -n "$rest" ]; do
    entry=${rest%%:*}
    rest=${rest#*:}
    case "$entry" in /*) ;; *) continue ;; esac
    [ -d "$entry" ] || continue
    links=()
    for file in "$entry"/*; do
      name=${file##*/}
      skip=no
      for tool in "$@"; do
        [ "$name" = "$tool" ] && skip=yes
      done
      [ "$skip" = yes ] && continue
      [ -f "$file" ] && [ -x "$file" ] || continue
      if [ -e "$out/$name" ] || [ -L "$out/$name" ]; then continue; fi
      links+=("$file")
    done
    if [ "${#links[@]}" -gt 0 ]; then
      ln -s "${links[@]}" "$out/" || return 1
    fi
  done
  printf '%s\n' "$out"
}

fake_command() {
  mkdir -p "$TEST_TMP/fakebin" || return 1
  printf '#!/bin/sh\n%s\n' "$2" > "$TEST_TMP/fakebin/$1" || return 1
  chmod +x "$TEST_TMP/fakebin/$1"
  PATH="$TEST_TMP/fakebin:$PATH"
  hash -r
}

# Local config only: the user's global git config could sign commits or run hooks.
_init_repo() {
  git -C "$1" init -q -b main || return 1
  git -C "$1" config user.name "Manager Test"
  git -C "$1" config user.email "manager-test@example.invalid"
  git -C "$1" config commit.gpgsign false
  git -C "$1" config core.hooksPath /dev/null
}

new_repo() {
  local parent="${1:-$TEST_TMP}" dir
  mkdir -p "$parent" || return 1
  dir=$(mktemp -d "$parent/repo.XXXXXX") || return 1
  dir=$(cd "$dir" && pwd -P) || return 1
  _init_repo "$dir" || return 1
  printf '# Test repository\n' > "$dir/README.md"
  git -C "$dir" add README.md || return 1
  git -C "$dir" commit -q -m "Initial commit" || return 1
  printf '%s\n' "$dir"
}

new_manager() {
  mkdir -p "$1" || return 1
  _init_repo "$1" || return 1
  ln -s "$REPO_ROOT/bin" "$1/bin" || return 1
  git -C "$1" add bin || return 1
  git -C "$1" commit -q -m "Initial commit" || return 1
}
