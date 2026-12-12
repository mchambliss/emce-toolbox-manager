# shellcheck shell=bash
# Tests for bin/digest. Expected digests are worked out by hand from the logs
# below and the program in bin/digest, never copied from its output.

DG_USAGE='fail usage: digest <log> [--from <position>] [--to <position>] [--all]'
DG_CLAUDE_PLUGIN=/Users/manager-test/.claude/plugins/cache/mt-market/emce-toolbox/0.7.1
DG_AGY_PLUGIN=/Users/manager-test/.gemini/config/plugins/emce-toolbox

dg_run() {
  DG_RC=0
  "$MANAGER/bin/digest" "$@" > "$TEST_TMP/out" 2> "$TEST_TMP/err" || DG_RC=$?
  DG_OUT=$(cat "$TEST_TMP/out")
  DG_ERR=$(cat "$TEST_TMP/err")
}

dg_lines() {
  wc -l < "$TEST_TMP/out" | tr -d ' '
}

# dg_owners <file> <count> [<first second>]: appends <count> owner entries, "msg 1", "msg 2"…,
# one second apart from 10:00:00 plus <first second> (default 0).
dg_owners() {
  jq -cn --argjson count "$2" --argjson first "${3:-0}" \
    '("2026-12-11T10:00:00Z" | fromdate) as $base
    | range($count) | {type: "user", timestamp: ($base + $first + . | todate),
      message: {role: "user", content: "msg \(. + 1)"}}' >> "$1"
}

dg_claude_log() {
  local plug=$DG_CLAUDE_PLUGIN
  {
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:00.000Z","message":{"role":"user","content":"please build the thing"}}'
    printf '%s\n' '{"type":"assistant","timestamp":"2026-12-11T10:00:10.000Z","message":{"id":"m1","model":"claude-x","usage":{"input_tokens":100,"output_tokens":10,"cache_read_input_tokens":50,"cache_creation_input_tokens":5},"content":[{"type":"text","text":"starting"},{"type":"tool_use","id":"tu1","name":"Skill","input":{"skill":"emce-toolbox:build"}}]}}'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:11.000Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tu1","content":"launched"}]}}'
    printf '%s\n' '{"type":"assistant","timestamp":"2026-12-11T10:00:20.000Z","message":{"id":"m2","model":"claude-x","usage":{"input_tokens":200,"output_tokens":20,"cache_read_input_tokens":100,"cache_creation_input_tokens":0},"content":[{"type":"tool_use","id":"tu2","name":"Read","input":{"file_path":"'"$plug"'/skills/build/SKILL.md"}},{"type":"tool_use","id":"tu3","name":"Bash","input":{"command":"review-check --range a..b"}}]}}'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:21.000Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tu2","content":"skill text"},{"type":"tool_result","tool_use_id":"tu3","content":"ok range=a..b\nbuilding\nprompt=/tmp/p.md"}]}}'
    printf '%s\n' '{"type":"assistant","timestamp":"2026-12-11T10:00:22.000Z","message":{"id":"m2","model":"claude-x","usage":{"input_tokens":200,"output_tokens":20,"cache_read_input_tokens":100,"cache_creation_input_tokens":0},"content":[{"type":"tool_use","id":"tu4","name":"Bash","input":{"command":"bash /Users/manager-test/bin/claude-review --pr"}}]}}'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:23.000Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tu4","content":"fail no review\nprompt=/tmp/q.md"}]}}'
    printf '%s\n' '{"type":"assistant","timestamp":"2026-12-11T10:00:30.000Z","message":{"id":"m3","model":"claude-y","usage":{"input_tokens":300,"output_tokens":30,"cache_read_input_tokens":150,"cache_creation_input_tokens":10},"content":[{"type":"tool_use","id":"tu5","name":"Bash","input":{"command":"npm test"}},{"type":"tool_use","id":"tu6","name":"Edit","input":{"file_path":"/x"}},{"type":"tool_use","id":"tu9","name":"Bash","input":{"command":"cat '"$plug"'/agents/lead.md"}}]}}'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:31.000Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tu5","is_error":true,"content":"Error: tests\nfailed"},{"type":"tool_result","tool_use_id":"tu6","is_error":true,"content":"nope"}]}}'
    printf '%s\n' '{"type":"system","subtype":"compact_boundary","timestamp":"2026-12-11T10:15:00.000Z","compactMetadata":{"trigger":"auto"}}'
    printf '%s\n' '{"type":"assistant","timestamp":"2026-12-11T10:20:00.000Z","message":{"id":"m4","model":"claude-x","usage":{"input_tokens":400,"output_tokens":40,"cache_read_input_tokens":200,"cache_creation_input_tokens":0},"content":[{"type":"text","text":"done for now"},{"type":"tool_use","id":"tu7","name":"SendMessage","input":{"to":"mt-reviewer","summary":"ping"}},{"type":"tool_use","id":"tu8","name":"Agent","input":{"subagent_type":"reviewer","model":"opus","description":"check it","run_in_background":true}}]}}'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:20:30.000Z","origin":{"kind":"peer","from":"mt-reviewer"},"message":{"role":"user","content":"header line\nThe report follows: all good"}}'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:20:40.000Z","origin":{"kind":"task-notification"},"message":{"role":"user","content":"<task-notification><status>completed</status><summary>review done</summary></task-notification>"}}'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:21:00.000Z","origin":{"kind":"human"},"message":{"role":"user","content":"ok thanks"}}'
    printf '%s\n' '{"type":"attachment","timestamp":"2026-12-11T10:21:10.000Z","attachment":{"type":"queued_command","prompt":"also do X","origin":{"kind":"human"}}}'
  } > "$1"
}

dg_agy_log() {
  local plug=$DG_AGY_PLUGIN
  {
    printf '%s\n' '{"step_index":0,"created_at":"2026-12-11T11:00:00Z","source":"USER","type":"USER_INPUT","status":"DONE","content":"<USER_REQUEST>ship it</USER_REQUEST>"}'
    printf '%s\n' '{"step_index":1,"created_at":"2026-12-11T11:00:10Z","source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","model":"gem-1","content":"working on it","input_tokens":100,"output_tokens":10,"cache_read_tokens":50,"tool_calls":[{"name":"run_command","args":{"CommandLine":"false"}},{"name":"run_command","args":{"CommandLine":"review-check --range a..b"}},{"name":"read_file","args":{"Path":"'"$plug"'/skills/build/SKILL.md"}}]}'
    printf '%s\n' '{"step_index":2,"created_at":"2026-12-11T11:00:11Z","source":"MODEL","type":"GENERIC","status":"DONE","content":"Completed At: 2026-12-11T11:00:11Z\nCommand exited with code 1.\nCommand output:\nnope boom"}'
    printf '%s\n' '{"step_index":3,"created_at":"2026-12-11T11:00:12Z","source":"MODEL","type":"GENERIC","status":"DONE","content":"Completed At: 2026-12-11T11:00:12Z\nCommand exited with code 0.\nCommand output:\nok range=a..b\nprompt=/tmp/p.md"}'
    printf '%s\n' '{"step_index":4,"created_at":"2026-12-11T11:00:13Z","source":"MODEL","type":"GENERIC","status":"DONE","content":"file text"}'
    printf '%s\n' '{"step_index":5,"created_at":"2026-12-11T11:00:20Z","source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","model":"gem-1","content":"","tool_calls":[{"name":"run_command","args":{"CommandLine":"make"}},{"name":"send_message","args":{"Recipient":"mt-peer-1234567890","Message":"on it"}},{"name":"invoke_subagent","args":{"TypeName":"reviewer","Role":"r","Model":"m","Workspace":"/w"}}]}'
    printf '%s\n' '{"step_index":6,"created_at":"2026-12-11T11:00:21Z","source":"MODEL","type":"GENERIC","status":"ERROR","content":"error in step execution: disk full\nmore"}'
    printf '%s\n' '{"step_index":7,"created_at":"2026-12-11T11:00:22Z","source":"SYSTEM","type":"ERROR_MESSAGE","status":"DONE","content":"quota exceeded"}'
    printf '%s\n' '{"step_index":8,"created_at":"2026-12-11T11:00:23Z","source":"SYSTEM","type":"SYSTEM_MESSAGE","status":"DONE","content":"sender=mt-lead/task-7 Task id \"task-7\" finished with result:\nDuration: 3s\nCommand exited with code 2."}'
    printf '%s\n' '{"step_index":9,"created_at":"2026-12-11T11:00:24Z","source":"SYSTEM","type":"SYSTEM_MESSAGE","status":"DONE","content":"sender=mt-lead/task-8 Task id \"task-8\" failed with result: kaboom</SYSTEM_MESSAGE>"}'
    printf '%s\n' '{"step_index":10,"created_at":"2026-12-11T11:00:25Z","source":"SYSTEM","type":"SYSTEM_MESSAGE","status":"DONE","content":"[Message] sender=mt-peer-1234567890 content=hello lead"}'
    printf '%s\n' '{"step_index":11,"created_at":"2026-12-11T11:30:00Z","source":"MODEL","type":"CHECKPOINT","status":"DONE","input_tokens":1000,"output_tokens":100,"cache_read_tokens":500}'
    printf '%s\n' '{"step_index":12,"created_at":"2026-12-11T11:30:10Z","source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","model":"gem-2","content":"all done here","input_tokens":200,"output_tokens":20,"cache_read_tokens":100}'
  } > "$1"
}

test_digest_claude_log_every_section() {
  local log=$TEST_TMP/log.jsonl
  dg_claude_log "$log"
  dg_run "$log"
  assert_exit 0 "$DG_RC"
  assert_eq "log $log
format claude | entries 1-15 | 2026-12-11T10:00Z → 2026-12-11T10:21Z
last [11] done for now
models claude-x 3, claude-y 1
tokens in 1000 out 100 cache-read 500 cache-write 15
tools Bash 4, Agent 1, Edit 1, Read 1, SendMessage 1, Skill 1
failed (2)
  [9] Bash: Error: tests failed
  [9] Edit: nope
plugin (5)
  [2] skill emce-toolbox:build
  [4] read skills/build/SKILL.md
  [4] ran review-check: ok range=a..b; prompt=/tmp/p.md
  [6] ran claude-review: fail no review; prompt=/tmp/q.md
  [8] read agents/lead.md
background (1)
  [13] completed: review done
compactions (1)
  [10] 2026-12-11T10:15Z auto
messages (3)
  [11] to mt-reviewer: ping
  [11] dispatch reviewer model=opus effort=- background: check it
  [12] from mt-reviewer:  all good
owner (3)
  [1] please build the thing
  [14] ok thanks
  [15] also do X
gaps (1)
  [10] 14m gap before 2026-12-11T10:15Z
position=15" "$DG_OUT"
  assert_eq "" "$DG_ERR"
}

test_digest_antigravity_log_every_section() {
  local log=$TEST_TMP/log.jsonl
  dg_agy_log "$log"
  dg_run "$log"
  assert_exit 0 "$DG_RC"
  assert_eq "log $log
format agy | entries 1-13 | 2026-12-11T11:00Z → 2026-12-11T11:30Z
last [13] all done here
models gem-1 2, gem-2 1
tokens in 1300 out 130 cache-read 650 cache-write 0
tools run_command 3, invoke_subagent 1, read_file 1, send_message 1
failed (4)
  [3] exit 1: false — nope boom
  [7] run_command: disk full more
  [9] background task-7: exit 2
  [10] background task-8 failed: kaboom
api errors (1)
  [8] quota exceeded
plugin (2)
  [2] read skills/build/SKILL.md
  [4] ran review-check: ok range=a..b; prompt=/tmp/p.md
background (2)
  [9] task-7 3s exit 2
  [10] task-8 failed
compactions (1)
  [12] 2026-12-11T11:30Z
messages (3)
  [6] to mt-peer-: on it
  [6] dispatch reviewer role=r model=m workspace=/w
  [11] from mt-peer-: hello lead
owner (1)
  [1] ship it
gaps (1)
  [12] 29m gap before 2026-12-11T11:30Z
position=13" "$DG_OUT"
}

test_digest_resumes_from_its_position_and_pairs_a_result_with_an_earlier_call() {
  local log=$TEST_TMP/log.jsonl
  {
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:00.000Z","message":{"role":"user","content":"start"}}'
    printf '%s\n' '{"type":"assistant","timestamp":"2026-12-11T10:00:05.000Z","message":{"id":"m1","content":[{"type":"tool_use","id":"tu1","name":"Bash","input":{"command":"review-prep go"}}]}}'
  } > "$log"
  dg_run "$log"
  assert_contains "$DG_OUT" "position=2"

  dg_run "$log" --from 2
  assert_eq "log $log
no new entries
position=2" "$DG_OUT"

  printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:09.000Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tu1","content":"ok done"}]}}' >> "$log"
  dg_run "$log" --from 2
  assert_eq "log $log
format claude | entries 3-3 | 2026-12-11T10:00Z → 2026-12-11T10:00Z
tokens in 0 out 0 cache-read 0 cache-write 0
plugin (1)
  [3] ran review-prep: ok done
position=3" "$DG_OUT"
  assert_not_contains "$DG_OUT" $'\nwarn '
}

test_digest_caps_a_section_at_25_items_unless_all() {
  local log=$TEST_TMP/log.jsonl expected="" i
  dg_owners "$log" 30
  dg_run "$log"
  for i in $(seq 1 25); do expected+="  [$i] msg $i"$'\n'; done
  assert_eq "log $log
format claude | entries 1-30 | 2026-12-11T10:00Z → 2026-12-11T10:00Z
tokens in 0 out 0 cache-read 0 cache-write 0
owner (30)
$expected  … 5 more
position=30" "$DG_OUT"

  dg_run "$log" --all
  assert_contains "$DG_OUT" "  [30] msg 30"
  assert_not_contains "$DG_OUT" "more"
}

dg_limit_log() {
  local log=$1 i
  jq -cn '{type: "assistant", timestamp: "2026-12-11T10:00:00.000Z", message: {id: "m1", content:
    ([range(26) | {type: "tool_use", id: "b\(.)", name: "Bash", input: {command: "true"}}]
    + [range(26) | {type: "tool_use", id: "s\(.)", name: "Skill", input: {skill: "skill \(. + 1)"}}]
    + [range(26) | {type: "tool_use", id: "m\(.)", name: "SendMessage", input: {to: "mt-peer", summary: "note \(. + 1)"}}])}}' > "$log"
  jq -cn '{type: "user", timestamp: "2026-12-11T10:00:01.000Z", message: {role: "user", content:
    [range(26) | {type: "tool_result", tool_use_id: "b\(.)", is_error: true, content: "err \(. + 1)"}]}}' >> "$log"
  for i in $(seq 0 25); do
    printf '{"type":"user","timestamp":"2026-12-11T10:00:%02d.000Z","origin":{"kind":"task-notification"},"message":{"role":"user","content":"<task-notification><status>done</status><summary>job %s</summary></task-notification>"}}\n' \
      "$((i + 2))" "$((i + 1))"
  done >> "$log"
  for i in $(seq 0 25); do
    printf '{"type":"system","subtype":"compact_boundary","timestamp":"2026-12-11T10:00:%02d.000Z","compactMetadata":{"trigger":"auto"}}\n' \
      "$((i + 28))"
  done >> "$log"
  dg_owners "$log" 26 54
}

test_digest_ends_output_over_150_lines_with_a_count_then_the_position_unless_all() {
  local log=$TEST_TMP/log.jsonl
  dg_limit_log "$log"
  dg_run "$log"
  assert_exit 0 "$DG_RC"
  assert_eq 152 "$(dg_lines)"
  assert_eq "  [64] msg 10" "$(sed -n 150p "$TEST_TMP/out")" "line 150, the 10th owner item"
  assert_eq "… 16 more" "$(sed -n 151p "$TEST_TMP/out")"
  assert_eq "position=80" "$(sed -n 152p "$TEST_TMP/out")"

  dg_run "$log" --all
  assert_eq 167 "$(dg_lines)"
  assert_not_contains "$DG_OUT" "more"
  assert_eq "position=80" "$(tail -n 1 "$TEST_TMP/out")"
}

test_digest_leaves_a_half_written_last_line_for_the_next_call() {
  local log=$TEST_TMP/log.jsonl
  dg_owners "$log" 2
  printf '%s' '{"type":"user","timestamp":"2026-12-11T10:00:09.000Z","message":{"role":"user","content":"third"}}' >> "$log"
  dg_run "$log"
  assert_contains "$DG_OUT" "entries 1-2 |"
  assert_contains "$DG_OUT" "position=2"
  assert_not_contains "$DG_OUT" "third"
  assert_not_contains "$DG_OUT" $'\nwarn '

  printf '\n' >> "$log"
  dg_run "$log" --from 2
  assert_contains "$DG_OUT" "  [3] third"
  assert_contains "$DG_OUT" "position=3"
}

test_digest_to_stops_early_and_from_past_the_end_reads_from_the_start() {
  local log=$TEST_TMP/log.jsonl
  dg_owners "$log" 5
  dg_run "$log" --to 3
  assert_contains "$DG_OUT" "entries 1-3 |"
  assert_contains "$DG_OUT" "  [3] msg 3"
  assert_not_contains "$DG_OUT" "msg 4"
  assert_contains "$DG_OUT" "position=3"

  dg_run "$log" --from 1 --to 3
  assert_contains "$DG_OUT" "entries 2-3 |"
  assert_not_contains "$DG_OUT" "msg 1"

  dg_run "$log" --from 9
  assert_eq "the log is shorter than position 9: read from the start
log $log
format claude | entries 1-5 | 2026-12-11T10:00Z → 2026-12-11T10:00Z
tokens in 0 out 0 cache-read 0 cache-write 0
owner (5)
  [1] msg 1
  [2] msg 2
  [3] msg 3
  [4] msg 4
  [5] msg 5
position=5" "$DG_OUT"
}

test_digest_warns_when_the_format_may_have_changed() {
  local log=$TEST_TMP/log.jsonl
  {
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:00.000Z","message":{"role":"user","content":"one"}}'
    printf '%s\n' 'garbage'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:01.000Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"lost","content":"x"}]}}'
  } > "$log"
  dg_run "$log"
  assert_contains "$DG_OUT" $'\nwarn 1 entries are not JSON\n'
  assert_contains "$DG_OUT" $'\nwarn 1 tool results have no call in the window or the 2000 lines before it\n'

  rm "$log"
  dg_owners "$log" 199
  dg_run "$log"
  assert_not_contains "$DG_OUT" $'\nwarn '
  dg_owners "$log" 1 0
  dg_run "$log"
  assert_contains "$DG_OUT" $'\nwarn no assistant entries among 200: the log format may have changed\n'

  jq -cn 'range(200) | {step_index: ., created_at: "2026-12-11T11:00:00Z", source: "USER", type: "USER_INPUT", content: "hi"}' > "$log"
  dg_run "$log"
  assert_contains "$DG_OUT" $'\nwarn no PLANNER_RESPONSE entries among 200: the log format may have changed\n'
}

test_digest_refuses_bad_arguments_and_an_unreadable_log() {
  local log=$TEST_TMP/log.jsonl arg
  dg_owners "$log" 3
  dg_run
  assert_exit 1 "$DG_RC"
  assert_eq "$DG_USAGE" "$DG_ERR"
  for arg in "--from abc" "--from" "--to x" "--to" "--wat"; do
    dg_run "$log" $arg
    assert_exit 1 "$DG_RC"
    assert_eq "$DG_USAGE" "$DG_ERR" "digest $arg"
    assert_eq "" "$DG_OUT" "stdout of digest $arg"
  done
  dg_run "$log" --from 3 --to 2
  assert_exit 1 "$DG_RC"
  assert_eq "fail --to must not be before --from" "$DG_ERR"
  dg_run "$TEST_TMP/missing.jsonl"
  assert_exit 1 "$DG_RC"
  assert_eq "fail cannot read $TEST_TMP/missing.jsonl" "$DG_ERR"
  assert_eq "" "$DG_OUT"
}
