# shellcheck shell=bash
# Helpers for the tests, sourced by tests/manager.test.sh. They run on macOS
# bash 3.2 and on Linux, under `set -u`.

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

# tab_join <field>...: prints the fields joined by tabs, with no newline.
tab_join() {
  local IFS=$'\t'
  printf '%s' "$*"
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

REAL_SQLITE3=$(command -v sqlite3)
AGY_COLUMNS="title agent_name parent_conversation_id status not_fully_idle killed workspace_uris source last_modified_time"

_sh_quote() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

_under() {
  case "$1" in */../* | */..) return 1 ;; esac
  case "$1" in "$2"/?*) return 0 ;; esac
  return 1
}

in_scratch() {
  local tmp=${TEST_TMP:-} home=${HOME:-} config=${CLAUDE_CONFIG_DIR:-}
  if [ -n "$tmp" ] && _under "$home" "$tmp" && _under "$config" "$tmp"; then
    return 0
  fi
  _fail "refused to write a fake harness file: HOME [$home] and CLAUDE_CONFIG_DIR [$config] must lie under TEST_TMP [$tmp]"
}

# date_at <epoch> <date argument>...: BSD date takes the epoch with -r, GNU with -d.
date_at() {
  local epoch=$1
  shift
  /bin/date -r "$epoch" "$@" 2> /dev/null || /bin/date -d "@$epoch" "$@"
}

set_age() {
  local at
  [ -e "$1" ] || {
    _fail "set_age: no file $1"
    return 1
  }
  at=$(date_at "$(($(/bin/date +%s) - $2))" +%Y%m%d%H%M.%S) || return 1
  touch -t "$at" "$1"
}

fake_claude_session() {
  in_scratch || return 1
  mkdir -p "$CLAUDE_CONFIG_DIR/sessions" || return 1
  jq -n --arg sid "$1" --arg cwd "$2" --arg name "${3:-}" --arg status "${4:-busy}" \
    --argjson pid "$TEST_RUNNER_PID" '{pid: $pid, sessionId: $sid, cwd: $cwd, name: $name, status: $status}' \
    > "$CLAUDE_CONFIG_DIR/sessions/$1.json"
}

fake_claude_log() {
  local dir
  in_scratch || return 1
  dir="$CLAUDE_CONFIG_DIR/projects/$(printf '%s' "$2" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')"
  mkdir -p "$dir" || return 1
  printf '%s\n' "$dir/$1.jsonl"
}

# claude_user_entry <timestamp> [<cwd>]: prints a Claude Code user entry that says "go".
claude_user_entry() {
  jq -cn --arg at "$1" --arg cwd "${2:-}" \
    '{type: "user", timestamp: $at} + (if $cwd == "" then {} else {cwd: $cwd} end) + {message: {role: "user", content: "go"}}'
}

# fake_claude_subagent <log> <agent id> <type> <description> [finished | stopped]:
# stopped appends the entry Claude Code writes when the owner interrupts it.
fake_claude_subagent() {
  local base="${1%.jsonl}/subagents/agent-$2"
  in_scratch || return 1
  _under "$1" "$TEST_TMP" || {
    _fail "refused to write a fake subagent: its log [$1] must lie under TEST_TMP [$TEST_TMP]"
    return 1
  }
  case "${5:-}" in
    '' | finished | stopped) ;;
    *)
      _fail "fake_claude_subagent: [$5] is not \"finished\" or \"stopped\""
      return 1
      ;;
  esac
  mkdir -p "${base%/*}" || return 1
  jq -cn --arg id "$2" --arg text "$4" --arg at "$(/bin/date -u +%Y-%m-%dT%H:%M:%S.000Z)" \
    '{type: "user", isSidechain: true, agentId: $id, message: {role: "user", content: $text}, timestamp: $at}' \
    > "$base.jsonl" || return 1
  if [ "${5:-}" = stopped ]; then
    printf '%s\n' '{"type":"user","message":{"role":"user","content":[{"type":"text","text":"[Request interrupted by user]"}]}}' \
      >> "$base.jsonl" || return 1
  fi
  jq -n --arg type "$3" --arg desc "$4" --arg finished "${5:-}" \
    '{agentType: $type, description: $desc} + (if $finished == "finished" then {finished: true} else {} end)' \
    > "$base.meta.json"
}

_agy_store() {
  case "$1" in antigravity | antigravity-cli) return 0 ;; esac
  _fail "no Antigravity store [$1]: antigravity or antigravity-cli"
}

fake_agy_row() {
  local store=$1 id=$2 dir pair col val q="'" sql
  in_scratch || return 1
  _agy_store "$store" || return 1
  shift 2
  sql="create table if not exists conversation_summaries (conversation_id text primary key, title text,
    agent_name text, parent_conversation_id text, status text, not_fully_idle numeric, killed numeric,
    workspace_uris text, source text, last_modified_time datetime);
  insert or replace into conversation_summaries values ('${id//$q/$q$q}', '', '', '', 'CASCADE_RUN_STATUS_IDLE',
    0, 0, '[]', '', '$(/bin/date -u '+%Y-%m-%d %H:%M:%S.000000+00:00')');"
  for pair in "$@"; do
    col=${pair%%=*}
    val=${pair#*=}
    case " $AGY_COLUMNS " in
      *" $col "*) [ "$col" != "$pair" ] ;;
      *) false ;;
    esac || {
      _fail "fake_agy_row: [$pair] is not <column>=<value> with a column of: $AGY_COLUMNS"
      return 1
    }
    sql+="update conversation_summaries set $col = '${val//$q/$q$q}' where conversation_id = '${id//$q/$q$q}';"
  done
  dir="$HOME/.gemini/$store"
  mkdir -p "$dir" || return 1
  "$REAL_SQLITE3" "$dir/conversation_summaries.db" "$sql"
}

fake_agy_log() {
  local dir
  in_scratch || return 1
  _agy_store "$1" || return 1
  dir="$HOME/.gemini/$1/brain/$2/.system_generated/logs"
  mkdir -p "$dir" || return 1
  printf '%s\n' "$dir/transcript_full.jsonl"
}

spy_sqlite3() {
  local calls
  calls=$(_sh_quote "$TEST_TMP/sqlite3.calls")
  fake_command sqlite3 "printf '%s' \"\$*\" | tr '\\n' ' ' >> $calls
echo >> $calls
exec $(_sh_quote "$REAL_SQLITE3") \"\$@\""
}
