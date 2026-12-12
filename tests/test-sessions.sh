# shellcheck shell=bash
# Tests for bin/sessions. Its --since window uses the real clock, so fixtures
# sit at least 30 seconds inside or outside each edge.

SS_HEADER=$'harness\tid\trole\tstatus\tchildren\tstarted\tlast activity\tfolder\ttitle\tlog'
SS_USAGE='fail usage: sessions [--since <hours>] [--folder <path or text>] [--title <text>]'

ss_sessions() {
  ss_out=$("$MANAGER/bin/sessions" "$@" 2> "$TEST_TMP/sessions.err")
  ss_rc=$?
  ss_err=$(cat "$TEST_TMP/sessions.err")
}

ss_ids() {
  printf '%s\n' "$ss_out" | sed 1d | cut -f2 | sort | paste -sd ' ' -
}

ss_row() {
  printf '%s\n' "$ss_out" | awk -F '\t' -v id="$1" '$2 == id'
}

ss_columns() {
  local IFS=$'\t'
  printf '%s' "$*"
}

ss_ten_columns() {
  assert_eq "" "$(printf '%s\n' "$ss_out" | awk -F '\t' 'NF != 10')" "lines without 10 columns"
}

ss_stamp() {
  TZ=UTC touch -t "$2" "$1"
}

ss_mtime() {
  /bin/date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ
}

# ss_user_line <cwd> <timestamp>
ss_user_line() {
  printf '{"type":"user","timestamp":"%s","cwd":"%s","message":{"role":"user","content":"go"}}\n' "$2" "$1"
}

# ss_ended <sid> <cwd> <age in seconds> [<title>]: a log with no registry entry.
ss_ended() {
  local log
  log=$(fake_claude_log "$1" "$2") || return 1
  ss_user_line "$2" 2026-12-11T09:00:00.250Z > "$log"
  if [ -n "${4:-}" ]; then
    jq -cn --arg t "$4" --arg sid "$1" '{type: "custom-title", customTitle: $t, sessionId: $sid}' >> "$log"
  fi
  set_age "$log" "$3"
}

test_sessions_prints_ten_columns_with_start_and_activity() {
  local lead agy
  fake_claude_session mt-lead /Users/manager-test/project "Lead work"
  lead=$(fake_claude_log mt-lead /Users/manager-test/project)
  printf '{"type":"custom-title","customTitle":"Lead work","sessionId":"mt-lead"}\n' > "$lead"
  ss_user_line /Users/manager-test/project 2026-12-10T08:09:10.456Z >> "$lead"
  ss_stamp "$lead" 202612101000.00
  fake_claude_session mt-nolog /Users/manager-test/other "" idle
  fake_agy_row antigravity-cli mt-cli title="CLI work" status=CASCADE_RUN_STATUS_RUNNING \
    'workspace_uris=["file:///Users/manager-test/agy%20proj"]' "last_modified_time=2026-12-09 01:02:03.456789+00:00"
  agy=$(fake_agy_log antigravity-cli mt-cli)
  printf '{"step_index":0,"type":"USER_INPUT","created_at":"2026-12-09T01:00:00.5Z","content":"hi"}\n' > "$agy"
  ss_stamp "$agy" 202612090102.03

  ss_sessions

  assert_exit 0 "$ss_rc"
  assert_eq "$SS_HEADER
$(ss_columns claude mt-lead - busy 0 2026-12-10T08:09:10Z 2026-12-10T10:00:00Z /Users/manager-test/project "Lead work" "$lead")
$(ss_columns agy-cli mt-cli - busy 0 2026-12-09T01:00:00Z 2026-12-09T01:02:03Z "/Users/manager-test/agy proj" "CLI work" "$agy")
$(ss_columns claude mt-nolog - idle 0 - - /Users/manager-test/other "" -)" "$ss_out"
  ss_ten_columns
}

test_sessions_title_matches_ignoring_case_and_children() {
  local log
  fake_claude_session mt-alpha /Users/manager-test/a "Alpha Build"
  log=$(fake_claude_log mt-alpha /Users/manager-test/a)
  ss_user_line /Users/manager-test/a 2026-12-11T09:00:00.000Z > "$log"
  fake_claude_subagent "$log" mt-kid general-purpose "Gamma review"
  fake_claude_session mt-beta /Users/manager-test/b beta

  ss_sessions --title ALPHA
  assert_eq mt-alpha "$(ss_ids)" "--title ALPHA"
  ss_sessions --title gamma
  assert_eq mt-alpha "$(ss_ids)" "--title gamma, a child's title"
  assert_eq "1, 1 busy" "$(ss_row mt-alpha | cut -f5)" "children of the top session"
  ss_sessions --title Beta
  assert_eq mt-beta "$(ss_ids)" "--title Beta"
}

test_sessions_folder_matches_path_below_or_text_and_combines_with_title() {
  fake_claude_session mt-p /Users/manager-test/proj top
  fake_claude_session mt-sub /Users/manager-test/proj/sub below
  fake_claude_session mt-long /Users/manager-test/project2 longer

  ss_sessions --folder /Users/manager-test/proj
  assert_eq "mt-p mt-sub" "$(ss_ids)" "--folder as a path"
  ss_sessions --folder /Users/manager-test/proj/
  assert_eq "mt-p mt-sub" "$(ss_ids)" "--folder as a path with a trailing slash"
  ss_sessions --folder PROJ
  assert_eq "mt-long mt-p mt-sub" "$(ss_ids)" "--folder as text"
  ss_sessions --folder /Users/manager-test/proj --title below
  assert_eq mt-sub "$(ss_ids)" "--folder with --title"
  ss_sessions --folder /Users/manager-test/proj --title longer
  assert_eq "" "$(ss_ids)" "--folder and --title that match different sessions"
}

test_sessions_since_lists_ended_sessions_inside_the_window() {
  local log
  mkdir -p "$CLAUDE_CONFIG_DIR"
  ss_ended mt-in /Users/manager-test/done 3480 "Done work"
  ss_ended mt-out /Users/manager-test/older 3630 "Older work"
  log=$(fake_claude_log mt-in /Users/manager-test/done)

  ss_sessions --since 1
  assert_eq "$SS_HEADER
$(ss_columns claude mt-in - ended 0 2026-12-11T09:00:00Z "$(ss_mtime "$log")" /Users/manager-test/done "Done work" "$log")" \
    "$ss_out" "--since 1"
  ss_sessions
  assert_eq "$SS_HEADER" "$ss_out" "without --since"
}

test_sessions_skips_set_aside_logs_and_lists_a_moved_log_once() {
  local run stale old_aside dup_old dup_new
  fake_claude_session mt-run /Users/manager-test/run
  run=$(fake_claude_log mt-run /Users/manager-test/run)
  ss_user_line /Users/manager-test/run 2026-12-11T09:00:00.000Z > "$run"
  set_age "$run" 100
  ss_user_line /Users/manager-test/run 2026-12-11T09:00:00.000Z > "${run%.jsonl}.orphaned-20261211T090000.jsonl"
  set_age "${run%.jsonl}.orphaned-20261211T090000.jsonl" 10
  stale=$(fake_claude_log mt-run /Users/manager-test/stale)
  ss_user_line /Users/manager-test/stale 2026-12-11T09:00:00.000Z > "$stale"
  set_age "$stale" 300
  ss_ended mt-old /Users/manager-test/old 200
  old_aside=$(fake_claude_log mt-old /Users/manager-test/old)
  old_aside="${old_aside%.jsonl}.orphaned-20261211T090000.jsonl"
  ss_user_line /Users/manager-test/old 2026-12-11T09:00:00.000Z > "$old_aside"
  set_age "$old_aside" 100
  ss_ended mt-dup /Users/manager-test/first 300
  ss_ended mt-dup /Users/manager-test/second 150
  dup_old=$(fake_claude_log mt-dup /Users/manager-test/first)
  dup_new=$(fake_claude_log mt-dup /Users/manager-test/second)

  ss_sessions --since 1

  assert_eq "mt-dup mt-old mt-run" "$(ss_ids)" "rows"
  assert_eq "$run" "$(ss_row mt-run | cut -f10)" "the running session's log"
  assert_eq "$dup_new" "$(ss_row mt-dup | cut -f10)" "the moved session's log"
  assert_eq /Users/manager-test/second "$(ss_row mt-dup | cut -f8)" "the moved session's folder"
  assert_not_contains "$ss_out" "$dup_old" "the older copy of the moved log"
}

test_sessions_keeps_a_title_with_a_tab_or_newline_in_one_row() {
  ss_ended mt-t /Users/manager-test/titled 60 $'Tab\there\nnext'
  fake_agy_row antigravity mt-db $'title=DB\ttitle\nhere' status=CASCADE_RUN_STATUS_RUNNING \
    'workspace_uris=["file:///Users/manager-test/db"]'

  ss_sessions --since 1

  ss_ten_columns
  assert_eq "mt-db mt-t" "$(ss_ids)" "rows"
  assert_eq "Tab here next" "$(ss_row mt-t | cut -f9)" "the log's custom-title"
  assert_eq "DB title here" "$(ss_row mt-db | cut -f9)" "the database's title"
}

test_sessions_keeps_a_registry_newline_in_one_row() {
  fake_claude_session mt-reg $'/Users/manager-test/new\nline' $'Reg\ttitle\nsecond'

  ss_sessions

  assert_eq "$SS_HEADER
$(ss_columns claude mt-reg - busy 0 - - "/Users/manager-test/new line" "Reg title second" -)" "$ss_out"
}

test_sessions_counts_children_on_the_top_line() {
  local log old
  fake_claude_session mt-lead /Users/manager-test/project "Lead work"
  log=$(fake_claude_log mt-lead /Users/manager-test/project)
  ss_user_line /Users/manager-test/project 2026-12-11T09:00:00.000Z > "$log"
  fake_claude_subagent "$log" mt-busy general-purpose "still going"
  fake_claude_subagent "$log" mt-fin general-purpose "done now" finished
  fake_claude_subagent "$log" mt-stop general-purpose "cut short"
  printf '{"type":"user","message":{"role":"user","content":[{"type":"text","text":"[Request interrupted by user]"}]}}\n' \
    >> "${log%.jsonl}/subagents/agent-mt-stop.jsonl"
  fake_claude_subagent "$log" mt-oldfin general-purpose "long done" finished
  old="${log%.jsonl}/subagents/agent-mt-oldfin.jsonl"
  set_age "$old" 3700

  ss_sessions
  assert_eq mt-lead "$(ss_ids)" "rows without --since"
  assert_eq "1, 1 busy" "$(ss_row mt-lead | cut -f5)" "children without --since"
  ss_sessions --since 1
  assert_eq mt-lead "$(ss_ids)" "rows with --since 1"
  assert_eq "3, 1 busy" "$(ss_row mt-lead | cut -f5)" "children with --since 1"
}

test_sessions_hides_the_managers_own_sessions_also_from_a_worktree() {
  local log
  fake_claude_session mt-self "$MANAGER" "manager"
  log=$(fake_claude_log mt-self "$MANAGER")
  ss_user_line "$MANAGER" 2026-12-11T09:00:00.000Z > "$log"
  fake_claude_subagent "$log" mt-selfkid general-purpose "manager's helper"
  fake_claude_session mt-selfsub "$MANAGER/sub" "manager below"
  fake_claude_session mt-other /Users/manager-test/other "other work"
  git -C "$MANAGER" worktree add -q "$TEST_TMP/wt" 2> /dev/null

  ss_sessions
  assert_eq mt-other "$(ss_ids)" "from the main checkout"
  ss_out=$("$TEST_TMP/wt/bin/sessions" 2>&1)
  assert_eq mt-other "$(ss_ids)" "from a worktree"
}

test_sessions_hides_ended_and_idle_sessions_in_temp_folders() {
  mkdir -p "$CLAUDE_CONFIG_DIR"
  ss_ended mt-tmp /tmp/mt-run 60
  ss_ended mt-varf /var/folders/xy/T/mt-run 60
  ss_ended mt-privf /private/var/folders/xy/T/mt-run 60
  ss_ended mt-hidden /Users/manager-test/.work.AbC123/sub 60
  ss_ended mt-real /Users/manager-test/real 60
  fake_claude_session mt-running-tmp /tmp/mt-live "" idle
  fake_agy_row antigravity mt-agy-idle 'workspace_uris=["file:///private/var/folders/xy/T/agy"]'
  fake_agy_row antigravity mt-agy-busy status=CASCADE_RUN_STATUS_RUNNING 'workspace_uris=["file:///tmp/agy"]'

  ss_sessions --since 1

  assert_eq "mt-agy-busy mt-real mt-running-tmp" "$(ss_ids)"
}

test_sessions_reads_antigravity_rows() {
  local zero old
  fake_agy_row antigravity-cli mt-cli-busy status=CASCADE_RUN_STATUS_RUNNING
  : > "$(fake_agy_log antigravity-cli mt-cli-busy)"
  fake_agy_row antigravity mt-cli-busy status=CASCADE_RUN_STATUS_RUNNING source=CORTEX_TRAJECTORY_SOURCE_CLI
  fake_agy_row antigravity-cli mt-zero "last_modified_time=0001-01-01 00:00:00+00:00"
  zero=$(fake_agy_log antigravity-cli mt-zero)
  printf '{"step_index":0,"type":"USER_INPUT","content":"hi"}\n' > "$zero"
  set_age "$zero" 120
  fake_agy_row antigravity-cli mt-zero-old "last_modified_time=0001-01-01 00:00:00+00:00"
  old=$(fake_agy_log antigravity-cli mt-zero-old)
  printf '{"step_index":0,"type":"USER_INPUT","content":"hi"}\n' > "$old"
  set_age "$old" 7200
  fake_agy_row antigravity mt-nfi not_fully_idle=1
  fake_agy_row antigravity mt-killed killed=1 status=CASCADE_RUN_STATUS_RUNNING
  fake_agy_row antigravity mt-parent agent_name=lead "last_modified_time=2026-01-01 00:00:00.000000+00:00"
  fake_agy_row antigravity mt-child agent_name=stream parent_conversation_id=mt-parent \
    status=CASCADE_RUN_STATUS_RUNNING "last_modified_time=2026-01-01 00:00:00.000000+00:00"

  ss_sessions
  assert_eq "agy-cli	mt-cli-busy	-	busy	0
agy	mt-nfi	-	busy	0
agy	mt-parent	lead	idle	1, 1 busy" "$(printf '%s\n' "$ss_out" | sed 1d | cut -f1-5 | sort -t $'\t' -k2,2)" "without --since"
  assert_eq "$HOME/.gemini/antigravity-cli/brain/mt-cli-busy/.system_generated/logs/transcript_full.jsonl" \
    "$(ss_row mt-cli-busy | cut -f10)" "the CLI row's log"

  ss_sessions --since 1
  assert_eq "agy-cli	mt-cli-busy	-	busy	0
agy	mt-killed	-	killed	0
agy	mt-nfi	-	busy	0
agy	mt-parent	lead	idle	1, 1 busy
agy-cli	mt-zero	-	idle	0" "$(printf '%s\n' "$ss_out" | sed 1d | cut -f1-5 | sort -t $'\t' -k2,2)" "with --since 1"
  assert_eq "$(ss_mtime "$zero")" "$(ss_row mt-zero | cut -f7)" "a year-0001 row's last activity"
}

test_sessions_reads_one_harness_when_the_other_is_missing() {
  fake_agy_row antigravity mt-agy status=CASCADE_RUN_STATUS_RUNNING
  ss_sessions
  assert_exit 0 "$ss_rc"
  assert_eq mt-agy "$(ss_ids)" "Antigravity alone"

  in_scratch || return 1
  rm -rf "$HOME/.gemini"
  fake_claude_session mt-claude /Users/manager-test/project
  ss_sessions
  assert_exit 0 "$ss_rc"
  assert_eq mt-claude "$(ss_ids)" "Claude Code alone"

  in_scratch || return 1
  rm -rf "$CLAUDE_CONFIG_DIR"
  ss_sessions
  assert_exit 1 "$ss_rc"
  assert_eq "" "$ss_out" "stdout with no harness"
  assert_eq "fail no harness could be read: $HOME/.claude or ~/.gemini/antigravity*" "$ss_err" "stderr with no harness"
}

test_sessions_reports_an_unreadable_database_and_lists_the_rest() {
  fake_claude_session mt-claude /Users/manager-test/project
  in_scratch || return 1
  mkdir -p "$HOME/.gemini/antigravity"
  printf 'not a database\n' > "$HOME/.gemini/antigravity/conversation_summaries.db"

  ss_sessions

  assert_exit 0 "$ss_rc"
  assert_eq mt-claude "$(ss_ids)" "rows"
  assert_eq "fail cannot read $HOME/.gemini/antigravity/conversation_summaries.db" "$ss_err" "stderr"
}

test_sessions_asks_claude_agents_and_falls_back_to_the_registry() {
  fake_claude_session mt-registry /Users/manager-test/registry
  printf '[{"sessionId":"mt-listed","pid":1,"cwd":"/Users/manager-test/listed","name":"Listed","status":"waiting"}]\n' \
    > "$TEST_TMP/agents.json"
  fake_command claude '[ "$*" = "agents --json" ] || exit 2
[ ! -e "$TEST_TMP/claude-fails" ] || exit 1
cat "$TEST_TMP/agents.json"'

  ss_sessions
  assert_eq "" "$ss_err" "stderr"
  assert_eq "$(ss_columns claude mt-listed - waiting 0 - - /Users/manager-test/listed Listed -)" \
    "$(printf '%s\n' "$ss_out" | sed 1d)" "rows from claude agents --json"

  : > "$TEST_TMP/claude-fails"
  ss_sessions
  assert_eq "warn claude agents --json failed: read $HOME/.claude/sessions instead" "$ss_err" "stderr when it fails"
  assert_eq mt-registry "$(ss_ids)" "rows when it fails"
}

test_sessions_warns_when_this_session_is_missing() {
  fake_claude_session mt-present /Users/manager-test/project

  CLAUDE_CODE_SESSION_ID=mt-absent ss_sessions
  assert_eq "warn this session is missing from the claude sessions read: the format may have changed" "$ss_err" \
    "stderr for a missing session"
  CLAUDE_CODE_SESSION_ID=mt-present ss_sessions
  assert_eq "" "$ss_err" "stderr for a listed session"
}

test_sessions_reads_databases_only_through_copies() {
  fake_agy_row antigravity mt-desk status=CASCADE_RUN_STATUS_RUNNING
  fake_agy_row antigravity-cli mt-cli status=CASCADE_RUN_STATUS_RUNNING
  spy_sqlite3

  ss_sessions

  assert_eq "mt-cli mt-desk" "$(ss_ids)" "rows"
  assert_eq 2 "$(grep -c "^-json $MANAGER/runs/.snap/[0-9]*/antigravity\(-cli\)\{0,1\}/conversation_summaries.db " \
    "$TEST_TMP/sqlite3.calls")" "sqlite3 calls on copies"
  assert_eq 2 "$(wc -l < "$TEST_TMP/sqlite3.calls" | tr -d ' ')" "sqlite3 calls"
  assert_eq "" "$(find "$MANAGER/runs/.snap" -mindepth 1)" "files left in runs/.snap"
}

test_sessions_rejects_bad_arguments() {
  local args
  mkdir -p "$CLAUDE_CONFIG_DIR"
  for args in "--since" "--since x" "--since -1" "--folder" "--folder /" "--title" "--bogus"; do
    # shellcheck disable=SC2086
    ss_sessions $args
    assert_exit 1 "$ss_rc"
    assert_eq "$SS_USAGE" "$ss_err" "stderr for [$args]"
    assert_eq "" "$ss_out" "stdout for [$args]"
  done
  ss_sessions --title ""
  assert_eq "$SS_USAGE" "$ss_err" "stderr for an empty --title"
  ss_sessions --folder ""
  assert_eq "$SS_USAGE" "$ss_err" "stderr for an empty --folder"
}
