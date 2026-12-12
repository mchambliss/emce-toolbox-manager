# shellcheck shell=bash
# Tests for bin/show. Logs are plain files under TEST_TMP; entries are written
# with jq from text the tests give, and expected output is written out by hand.

SH_USAGE='fail usage: show <log> <position>... [--brief | --full]'

sh_run() {
  SH_RC=0
  "$MANAGER/bin/show" "$@" > "$TEST_TMP/out" 2> "$TEST_TMP/err" || SH_RC=$?
  SH_OUT=$(cat "$TEST_TMP/out")
  SH_ERR=$(cat "$TEST_TMP/err")
}

sh_rep() {
  printf '%*s' "$2" '' | tr ' ' "$1"
}

# sh_user <timestamp second> <text>...: a Claude user entry, one text block each.
sh_user() {
  local second=$1
  shift
  jq -cn --arg at "2026-12-11T10:00:$second.000Z" \
    '{type: "user", timestamp: $at, message: {role: "user", content: ($ARGS.positional | map({type: "text", text: .}))}}' \
    --args "$@"
}

sh_expect_usage() {
  sh_run "$@"
  assert_exit 1 "$SH_RC"
  assert_eq "$SH_USAGE" "$SH_ERR" "usage line for: show $*"
  assert_eq "" "$SH_OUT" "stdout for: show $*"
}

test_show_prints_single_positions_and_ranges_for_both_formats() {
  local log=$TEST_TMP/log.jsonl e1 e2 e3 e4
  {
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:00.000Z","message":{"role":"user","content":"hello there"}}'
    printf '%s\n' '{"type":"assistant","timestamp":"2026-12-11T10:00:05.000Z","message":{"model":"claude-x","content":[{"type":"text","text":"answer"},{"type":"tool_use","name":"Read","input":{"file_path":"/a/b"}}]}}'
    printf '%s\n' '{"type":"user","timestamp":"2026-12-11T10:00:10.000Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","is_error":true,"content":[{"type":"text","text":"boom"}]}]}}'
    printf '%s\n' '{"step_index":4,"created_at":"2026-12-11T10:01:00Z","source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","model":"gem","content":"plan it","tool_calls":[{"name":"run_command","args":{"CommandLine":"ls"}}],"input_tokens":5}'
  } > "$log"
  e1=$'[1] 2026-12-11T10:00:00.000Z user\n  text: hello there'
  e2=$'[2] 2026-12-11T10:00:05.000Z assistant claude-x\n  text: answer\n  call Read\n    file_path: /a/b'
  e3=$'[3] 2026-12-11T10:00:10.000Z user\n  result (error): boom'
  e4=$'[4] 2026-12-11T10:01:00Z MODEL PLANNER_RESPONSE DONE gem\n  content: plan it\n  call run_command\n    CommandLine: ls'

  sh_run "$log" 1 3
  assert_exit 0 "$SH_RC"
  assert_eq "$e1"$'\n'"$e3" "$SH_OUT" "positions 1 and 3"

  sh_run "$log" 2-4
  assert_exit 0 "$SH_RC"
  assert_eq "$e2"$'\n'"$e3"$'\n'"$e4" "$SH_OUT" "range 2-4"

  sh_run "$log" 4
  assert_eq "$e4" "$SH_OUT" "position 4"
}

test_show_marks_a_line_that_is_not_json_and_prints_the_rest() {
  local log=$TEST_TMP/log.jsonl
  {
    sh_user 00 "first"
    printf '%s\n' 'this is not json'
    sh_user 20 "third"
  } > "$log"
  sh_run "$log" 1-3
  assert_exit 0 "$SH_RC"
  assert_eq $'[1] 2026-12-11T10:00:00.000Z user\n  text: first\n[2] not an entry this reads\n  line: this is not json\n[3] 2026-12-11T10:00:20.000Z user\n  text: third' "$SH_OUT"
}

test_show_default_cuts_a_long_field_and_a_long_entry() {
  local log=$TEST_TMP/log.jsonl a b x
  a=$(sh_rep A 1000) b=$(sh_rep B 500)
  sh_user 00 "$a$(sh_rep B 1500)" > "$log"
  sh_run "$log" 1
  assert_eq $'[1] 2026-12-11T10:00:00.000Z user\n  text:\n    '"$a$b"$'\n    … 500 more characters …\n    '"$b" "$SH_OUT" "a 2500-character field"

  x=$(sh_rep x 1900)
  sh_user 00 "$x" "$x" "$x" "$x" "$x" "$x" > "$log"
  sh_run "$log" 1
  assert_contains "$SH_OUT" "… 1487 more characters …" "a 11487-character entry"
  assert_eq 10031 "$(wc -c < "$TEST_TMP/out" | tr -d ' ')" "bytes: 7500 + marker + 2500, the two … at 3 bytes, and a newline"
}

test_show_default_leaves_a_field_of_1900_whole() {
  local log=$TEST_TMP/log.jsonl x
  x=$(sh_rep x 1900)
  sh_user 00 "$x" > "$log"
  sh_run "$log" 1
  assert_eq $'[1] 2026-12-11T10:00:00.000Z user\n  text: '"$x" "$SH_OUT"
}

test_show_default_stops_before_the_entry_that_passes_10000_bytes() {
  local log=$TEST_TMP/log.jsonl x i
  x=$(sh_rep x 1900)
  for i in 0 1 2 3 4 5 6 7; do sh_user "0$i" "$x"; done > "$log"
  sh_run "$log" 1-8
  assert_eq $'… 3 more entries, from [6]' "$(printf '%s\n' "$SH_OUT" | tail -n 1)"
  assert_contains "$SH_OUT" "[5] 2026-12-11T10:00:04.000Z user"
  assert_not_contains "$SH_OUT" "[6] 2026-12-11T10:00:05.000Z user"
}

test_show_prints_the_first_entry_even_when_it_alone_passes_the_limit() {
  local log=$TEST_TMP/log.jsonl x
  x=$(sh_rep x 1900)
  {
    sh_user 00 "$x" "$x" "$x" "$x" "$x" "$x"
    sh_user 01 "small"
  } > "$log"
  sh_run "$log" 1-2
  assert_contains "$SH_OUT" "[1] 2026-12-11T10:00:00.000Z user"
  assert_eq "… 1 more entries, from [2]" "$(printf '%s\n' "$SH_OUT" | tail -n 1)"
}

test_show_brief_cuts_fields_at_200_and_entries_at_800() {
  local log=$TEST_TMP/log.jsonl x y
  x=$(sh_rep x 1900)
  sh_user 00 "$x" > "$log"
  sh_run "$log" 1 --brief
  assert_contains "$SH_OUT" "… 1700 more characters …" "a 1900-character field under --brief"

  y=$(sh_rep y 190)
  sh_user 00 "$y" "$y" "$y" "$y" "$y" "$y" > "$log"
  sh_run "$log" 1
  assert_not_contains "$SH_OUT" "more characters" "the 1227-character entry under the default"
  sh_run "$log" 1 --brief
  assert_contains "$SH_OUT" "… 427 more characters …" "the 1227-character entry under --brief"
}

test_show_brief_prints_every_entry_of_a_range_the_default_stops_in() {
  local log=$TEST_TMP/log.jsonl x i
  x=$(sh_rep x 1900)
  for i in 0 1 2 3 4 5 6 7; do sh_user "0$i" "$x"; done > "$log"
  sh_run "$log" --brief 1-8
  assert_contains "$SH_OUT" "[8] 2026-12-11T10:00:07.000Z user"
  assert_not_contains "$SH_OUT" "more entries"
}

test_show_full_cuts_and_stops_nothing() {
  local log=$TEST_TMP/log.jsonl x
  x=$(sh_rep x 1900)
  {
    sh_user 00 "$(sh_rep a 2500)"
    sh_user 01 "$x" "$x" "$x" "$x" "$x" "$x"
  } > "$log"
  sh_run "$log" 1-2 --full
  assert_exit 0 "$SH_RC"
  assert_not_contains "$SH_OUT" "more characters"
  assert_not_contains "$SH_OUT" "more entries"
  assert_eq 14031 "$(wc -c < "$TEST_TMP/out" | tr -d ' ')" "bytes: entry 1 2543, entry 2 11488"
}

test_show_refuses_conflicting_repeated_and_unknown_flags_and_bad_positions() {
  local log=$TEST_TMP/log.jsonl
  sh_user 00 "one" > "$log"
  sh_expect_usage "$log" 1 --brief --full
  sh_expect_usage "$log" 1 --brief --brief
  sh_expect_usage "$log" 1 --full --full
  sh_expect_usage "$log" 1 --verbose
  sh_expect_usage "$log" abc
  sh_expect_usage "$log" 0
  sh_expect_usage "$log" 2-1
  sh_expect_usage "$log" 1-
  sh_expect_usage "$log" --brief
  sh_expect_usage
}

test_show_fails_on_a_position_past_the_end_and_cuts_a_range_to_it() {
  local log=$TEST_TMP/log.jsonl
  {
    sh_user 00 "one"
    sh_user 01 "two"
    sh_user 02 "three"
  } > "$log"
  sh_run "$log" 4
  assert_exit 1 "$SH_RC"
  assert_eq "fail no position 4: the log has 3 entries" "$SH_ERR"
  assert_eq "" "$SH_OUT"

  sh_run "$log" 2-9
  assert_exit 0 "$SH_RC"
  assert_eq $'[2] 2026-12-11T10:00:01.000Z user\n  text: two\n[3] 2026-12-11T10:00:02.000Z user\n  text: three' "$SH_OUT"
}

test_show_does_not_count_a_half_written_last_line_as_a_position() {
  local log=$TEST_TMP/log.jsonl
  {
    sh_user 00 "one"
    sh_user 01 "two"
    printf '%s' '{"type":"user","times'
  } > "$log"
  sh_run "$log" 3
  assert_exit 1 "$SH_RC"
  assert_eq "fail no position 3: the log has 2 entries" "$SH_ERR"
  sh_run "$log" 1-5
  assert_exit 0 "$SH_RC"
  assert_eq $'[1] 2026-12-11T10:00:00.000Z user\n  text: one\n[2] 2026-12-11T10:00:01.000Z user\n  text: two' "$SH_OUT"
}

test_show_fails_on_a_log_it_cannot_read() {
  sh_run "$TEST_TMP/missing.jsonl" 1
  assert_exit 1 "$SH_RC"
  assert_eq "fail cannot read $TEST_TMP/missing.jsonl" "$SH_ERR"
}
