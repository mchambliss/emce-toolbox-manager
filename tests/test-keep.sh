# shellcheck shell=bash
# Tests for bin/keep. Each makes its watch state with a real bin/watch, so a
# change to the state's format fails them.

KP_USAGE='fail usage: keep --run <run folder>'

# kp_fixture: a Claude Code lead with a subagent, an Antigravity conversation
# and a tree, seen by one watch. Sets kp_lead, kp_agent, kp_conv and kp_copies.
kp_fixture() {
  local repo rc
  fake_claude_session mt-lead /Users/manager-test/project "Lead work"
  kp_lead=$(fake_claude_log mt-lead /Users/manager-test/project)
  printf '{"type":"user","timestamp":"2026-12-11T09:00:00.000Z","message":{"role":"user","content":"go"}}\n' > "$kp_lead"
  fake_claude_subagent "$kp_lead" mt-agent general-purpose "a task"
  kp_agent="${kp_lead%.jsonl}/subagents/agent-mt-agent.jsonl"
  fake_agy_row antigravity mt-conv title="Agy work"
  kp_conv=$(fake_agy_log antigravity mt-conv)
  printf '{"step_index":0,"type":"USER_INPUT","created_at":"2026-12-11T09:00:00Z","content":"hi"}\n' > "$kp_conv"
  repo=$(new_repo)
  kp_copies="$MANAGER/runs/r1/evidence/logs"
  # A watch that would wait for a later poll is killed at its first sleep, so
  # it never waits on the real clock.
  fake_command sleep 'kill "$PPID"'
  "$MANAGER/bin/watch" --run "$MANAGER/runs/r1" --batch 0 claude:mt-lead agy:mt-conv "tree:$repo" \
    > "$TEST_TMP/watch.out" 2>&1
  rc=$?
  [ "$rc" -eq 0 ] || _fail "the watch exited $rc (143 when it slept): $(cat "$TEST_TMP/watch.out")"
}

kp_keep() {
  kp_out=$("$MANAGER/bin/keep" "$@" 2>&1)
  kp_rc=$?
}

kp_sorted() {
  printf '%s\n' "$1" | LC_ALL=C sort
}

test_keep_copies_each_log_the_watch_saw() {
  kp_fixture || return 1

  kp_keep --run "$MANAGER/runs/r1"

  assert_exit 0 "$kp_rc"
  assert_eq "kept $kp_copies/agy-mt-conv.jsonl.gz
kept $kp_copies/claude-mt-lead-mt-agent.jsonl.gz
kept $kp_copies/claude-mt-lead.jsonl.gz" "$(kp_sorted "$kp_out")"
  assert_eq "agy-mt-conv.jsonl.gz
claude-mt-lead-mt-agent.jsonl.gz
claude-mt-lead.jsonl.gz" "$(LC_ALL=C ls "$kp_copies")" "the copies"
  assert_eq "$(cat "$kp_lead")" "$(gunzip -c "$kp_copies/claude-mt-lead.jsonl.gz")" "the lead's copy"
  assert_eq "$(cat "$kp_agent")" "$(gunzip -c "$kp_copies/claude-mt-lead-mt-agent.jsonl.gz")" "the subagent's copy"
  assert_eq "$(cat "$kp_conv")" "$(gunzip -c "$kp_copies/agy-mt-conv.jsonl.gz")" "the conversation's copy"
}

test_keep_skips_a_current_copy_and_copies_a_changed_log() {
  kp_fixture || return 1
  kp_keep --run "$MANAGER/runs/r1"
  set_age "$kp_lead" 100
  set_age "$kp_copies/claude-mt-lead.jsonl.gz" 10
  set_age "$kp_agent" 100
  set_age "$kp_copies/claude-mt-lead-mt-agent.jsonl.gz" 10
  printf '{"step_index":1,"type":"PLANNER_RESPONSE","content":"later"}\n' >> "$kp_conv"
  set_age "$kp_conv" 10
  set_age "$kp_copies/agy-mt-conv.jsonl.gz" 100

  kp_keep --run "$MANAGER/runs/r1"

  assert_exit 0 "$kp_rc"
  assert_eq "kept $kp_copies/agy-mt-conv.jsonl.gz" "$kp_out"
  assert_eq "$(cat "$kp_conv")" "$(gunzip -c "$kp_copies/agy-mt-conv.jsonl.gz")" "the changed log's copy"
}

# The watch saves its targets sorted, so keep reads the Antigravity log first.
test_keep_reports_a_gone_log_and_keeps_the_others() {
  kp_fixture || return 1
  rm "$kp_conv"

  kp_keep --run "$MANAGER/runs/r1"

  assert_exit 1 "$kp_rc"
  assert_eq "fail cannot copy $kp_conv
kept $kp_copies/claude-mt-lead-mt-agent.jsonl.gz
kept $kp_copies/claude-mt-lead.jsonl.gz" "$(kp_sorted "$kp_out")"
  assert_eq "claude-mt-lead-mt-agent.jsonl.gz
claude-mt-lead.jsonl.gz" "$(LC_ALL=C ls "$kp_copies")" "the copies"
}

test_keep_rejects_no_state_a_run_outside_runs_and_bad_arguments() {
  local args
  mkdir -p "$MANAGER/runs/r2"
  kp_keep --run runs/r2
  assert_exit 1 "$kp_rc"
  assert_eq "fail no watch state in $MANAGER/runs/r2: start a watch first" "$kp_out" "no watch state"
  assert_eq "" "$(find "$MANAGER/runs/r2" -mindepth 1)" "files written with no watch state"
  for args in "--run $TEST_TMP/elsewhere" "--run runs/../elsewhere"; do
    # shellcheck disable=SC2086
    kp_keep $args
    assert_exit 1 "$kp_rc"
    assert_eq "fail the run folder must be under $MANAGER/runs" "$kp_out" "[$args]"
  done
  for args in "" "--run" "--run runs/r1 extra" "--bogus runs/r1"; do
    # shellcheck disable=SC2086
    kp_keep $args
    assert_exit 1 "$kp_rc"
    assert_eq "$KP_USAGE" "$kp_out" "[$args]"
  done
  assert_no_file "$MANAGER/runs/r1"
  assert_no_file "$TEST_TMP/elsewhere"
}
