# The outside folder is in the suite's scratch folder, so a writer whose guard
# is gone harms nothing real.
hp_refuses() {
  local where
  for where in "out out" "in out" "out in"; do
    hp_refuses_with $where "$@"
  done
}

# hp_refuses_with <HOME's side> <CLAUDE_CONFIG_DIR's side> <writer> <arg>...
hp_refuses_with() {
  local outside inside home config out rc
  outside=$(mktemp -d "${TEST_TMP%/*}/outside.XXXXXX") || return 1
  inside=$(mktemp -d "$TEST_TMP/home.XXXXXX") || return 1
  home=$inside config=$inside/.claude
  [ "$1" = in ] || home=$outside
  [ "$2" = in ] || config=$outside/.claude
  shift 2
  out=$(
    HOME=$home
    CLAUDE_CONFIG_DIR=$config
    TEST_FAIL_MARK="$TEST_TMP/refused"
    "$@" 2>&1
  )
  rc=$?
  [ "$rc" -ne 0 ] || _fail "$1 succeeded with HOME [$home] and CLAUDE_CONFIG_DIR [$config]"
  assert_contains "$out" "must lie under TEST_TMP" "$1's refusal"
  assert_eq "" "$(find "$outside" "$inside" -mindepth 1)" \
    "files $1 wrote with HOME [$home] and CLAUDE_CONFIG_DIR [$config]"
  rm -rf "$outside"
}

test_fake_claude_session_refuses_home_outside_scratch() {
  hp_refuses fake_claude_session mt-lead /Users/manager-test/project "a title"
}

test_fake_claude_log_refuses_home_outside_scratch() {
  hp_refuses fake_claude_log mt-lead /Users/manager-test/project
}

hp_subagent_in_config() {
  fake_claude_subagent "$CLAUDE_CONFIG_DIR/projects/-Users-manager-test-project/mt-lead.jsonl" \
    mt-agent general-purpose "a task"
}

test_fake_claude_subagent_refuses_home_outside_scratch() {
  hp_refuses hp_subagent_in_config
}

test_fake_claude_subagent_refuses_a_log_outside_scratch() {
  local outside log out rc
  outside=$(mktemp -d "${TEST_TMP%/*}/outside.XXXXXX") || return 1
  for log in "$outside/mt-lead.jsonl" "$TEST_TMP/../${outside##*/}/mt-lead.jsonl"; do
    out=$(
      TEST_FAIL_MARK="$TEST_TMP/refused"
      fake_claude_subagent "$log" mt-agent general-purpose "a task" 2>&1
    )
    rc=$?
    [ "$rc" -ne 0 ] || _fail "fake_claude_subagent succeeded with the log [$log]"
    assert_contains "$out" "must lie under TEST_TMP" "the refusal of [$log]"
  done
  assert_eq "" "$(find "$outside" -mindepth 1)" "files written outside TEST_TMP"
  rm -rf "$outside"
}

test_fake_agy_row_refuses_home_outside_scratch() {
  hp_refuses fake_agy_row antigravity-cli mt-conversation title=mine
}

test_fake_agy_log_refuses_home_outside_scratch() {
  hp_refuses fake_agy_log antigravity mt-conversation
}
