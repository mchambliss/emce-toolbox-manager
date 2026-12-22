# shellcheck shell=bash
# Tests for bin/watch, on a fake clock: it waits only through sleep and reads
# time only through `date +%s`.

W_EPOCH=1796000000
W_USAGE='fail usage: watch --run <run folder> [--batch <minutes>] [--timeout <minutes>] [<target>...]'

w_clock() {
  printf '%s\n' "$W_EPOCH" > "$TEST_TMP/clock"
  : > "$TEST_TMP/sleeps"
  mkdir -p "$TEST_TMP/at-sleep"
  fake_command sleep 'printf "%s\n" "$1" >> "$TEST_TMP/sleeps"
n=$(wc -l < "$TEST_TMP/sleeps")
[ ! -f "$TEST_TMP/at-sleep/$((n))" ] || /bin/sh "$TEST_TMP/at-sleep/$((n))"
printf "%s\n" "$(($(cat "$TEST_TMP/clock") + $1))" > "$TEST_TMP/clock"'
  fake_command date 'if [ "$#" -eq 1 ] && [ "$1" = +%s ]; then cat "$TEST_TMP/clock"; else exec /bin/date "$@"; fi'
}

# w_at_sleep <n> <command>: <command> runs in /bin/sh, so it can't call the
# test's functions.
w_at_sleep() {
  printf '%s\n' "$2" > "$TEST_TMP/at-sleep/$1"
}

w_sleeps() {
  wc -l < "$TEST_TMP/sleeps" | tr -d ' '
}

w_elapsed() {
  printf '%s\n' "$(($(cat "$TEST_TMP/clock") - W_EPOCH))"
}

w_watch() {
  w_out=$("$MANAGER/bin/watch" --run "$MANAGER/runs/r1" "$@" 2> "$TEST_TMP/watch.err")
  w_rc=$?
  w_err=$(cat "$TEST_TMP/watch.err")
}

# w_events: the event lines of the report, after its first line.
w_events() {
  printf '%s\n' "$w_out" | sed -n '2,/^==/p' | grep -v '^=='
}

# w_lead: a running Claude Code lead with a one-line log; prints the log.
w_lead() {
  local log
  fake_claude_session mt-lead /Users/manager-test/project "Lead work" || return 1
  log=$(fake_claude_log mt-lead /Users/manager-test/project) || return 1
  claude_user_entry 2026-12-11T09:00:00.000Z /Users/manager-test/project > "$log"
  printf '%s\n' "$log"
}

w_compact_line() {
  printf '%s\n' '{"type":"system","subtype":"compact_boundary","timestamp":"2026-12-11T09:30:00.000Z","compactMetadata":{"trigger":"auto"}}'
}

# w_conv [<column>=<value>...]: the Antigravity lead's row. fake_agy_row
# replaces the whole row, so the fixed columns are passed every time.
w_conv() {
  fake_agy_row antigravity mt-conv title="Agy work" 'workspace_uris=["file:///Users/manager-test/agy"]' \
    "last_modified_time=2026-12-11 09:00:00.000000+00:00" "$@"
}

w_worktree() {
  git -C "$1" worktree add -q -b "$(basename "$2" | tr " " -)" "$2" 2> /dev/null || _fail "cannot add worktree $2"
}

test_watch_first_watch_reports_every_target_at_once() {
  local lead ended agy repo
  w_clock
  lead=$(w_lead)
  printf '%s\n' '{"type":"custom-title","customTitle":"Lead work"}' >> "$lead"
  ended=$(fake_claude_log mt-ended /Users/manager-test/project)
  claude_user_entry 2026-12-11T08:00:00.000Z /Users/manager-test/project > "$ended"
  w_conv
  agy=$(fake_agy_log antigravity mt-conv)
  printf '{"step_index":0,"type":"USER_INPUT","created_at":"2026-12-11T09:00:00Z","content":"hi"}\n' > "$agy"
  repo=$(new_repo)

  w_watch claude:mt-lead claude:mt-ended agy:mt-conv "tree:$repo"

  assert_exit 0 "$w_rc"
  assert_eq 0 "$(w_sleeps)" "sleeps"
  assert_eq "" "$w_err" "stderr"
  assert_eq "$(tab_join new agy:mt-conv "status idle, 0 children")
$(tab_join new claude:mt-ended "status ended, 0 children")
$(tab_join new claude:mt-lead "status busy, 0 children")
$(tab_join new "tree:$repo" "1 worktrees")" "$(w_events)" "events"
  assert_contains "$w_out" "== digest agy:mt-conv
log $agy
format agy | entries 1-1"
  assert_contains "$w_out" "== digest claude:mt-ended
log $ended
format claude | entries 1-1"
  assert_contains "$w_out" "== digest claude:mt-lead
log $lead
format claude | entries 1-2"
  assert_eq "{\"agy:mt-conv\":1,\"claude:mt-ended\":1,\"claude:mt-lead\":2}" \
    "$(jq -cS .pos "$MANAGER/runs/r1/watch.state")" "saved positions"
  assert_eq "[\"agy:mt-conv\",\"claude:mt-ended\",\"claude:mt-lead\",\"tree:$repo\"]" \
    "$(jq -c .targets "$MANAGER/runs/r1/watch.state")" "saved targets"
  assert_eq "$w_out" "$(cat "$MANAGER/runs/r1/wakes.md")" "wakes.md"
}

test_watch_reports_claude_session_events() {
  local lead first
  w_clock
  lead=$(w_lead)
  fake_claude_subagent "$lead" mt-a general-purpose "first task"
  fake_claude_subagent "$lead" mt-b general-purpose "second task"
  w_watch claude:mt-lead
  first=$w_out

  fake_claude_session mt-lead /Users/manager-test/project "Lead work" idle
  w_compact_line >> "$lead"
  fake_claude_subagent "$lead" mt-a general-purpose "first task" finished
  fake_claude_subagent "$lead" mt-b general-purpose "second task" stopped
  fake_claude_subagent "$lead" mt-c general-purpose "third task"
  w_watch --batch 0 --timeout 1

  assert_exit 0 "$w_rc"
  assert_eq "$(tab_join status claude:mt-lead "busy -> idle")
$(tab_join compacted claude:mt-lead "1 new")
$(tab_join child-done claude:mt-lead "mt-a general-purpose finished")
$(tab_join child-done claude:mt-lead "mt-b general-purpose stopped")
$(tab_join child claude:mt-lead "mt-c general-purpose busy third task")" "$(w_events)" "events"
  assert_eq "$first
$w_out" "$(cat "$MANAGER/runs/r1/wakes.md")" "wakes.md after two watches"
}

test_watch_reports_a_change_made_between_watches_at_the_first_poll() {
  w_clock
  w_lead > /dev/null
  w_watch claude:mt-lead

  rm "$CLAUDE_CONFIG_DIR/sessions/mt-lead.json"
  w_watch --timeout 1

  assert_eq "$(tab_join ended claude:mt-lead "busy -> ended")" "$(w_events)" "events"
  assert_eq 0 "$(w_sleeps)" "sleeps"
}

test_watch_reports_antigravity_status_and_new_child() {
  w_clock
  w_conv
  printf '{"step_index":0,"type":"USER_INPUT","created_at":"2026-12-11T09:00:00Z","content":"hi"}\n' \
    > "$(fake_agy_log antigravity mt-conv)"
  w_watch agy:mt-conv

  w_conv status=CASCADE_RUN_STATUS_RUNNING
  fake_agy_row antigravity mt-sub title="sub work" agent_name=stream parent_conversation_id=mt-conv \
    'workspace_uris=["file:///Users/manager-test/agy"]' "last_modified_time=2026-12-11 09:00:00.000000+00:00"
  w_watch --batch 0 --timeout 1

  assert_eq "$(tab_join status agy:mt-conv "idle -> busy")
$(tab_join child agy:mt-conv "mt-sub stream idle sub work, no log")" "$(w_events)" "events"
}

test_watch_reports_tree_events() {
  local repo wt1 wt2 wt3
  w_clock
  repo=$(new_repo)
  wt1="$TEST_TMP/wt1" wt2="$TEST_TMP/wt2" wt3="$TEST_TMP/wt3"
  w_worktree "$repo" "$wt1"
  w_worktree "$repo" "$wt2"
  mkdir -p "$wt1/.toolbox/b1"
  printf '# Ledger\nTask 1: done\n' > "$wt1/.toolbox/b1/progress.md"
  w_watch "tree:$repo"

  printf 'Task 2: done\nFinished: 2026-12-11\n' >> "$wt1/.toolbox/b1/progress.md"
  mkdir -p "$wt1/docs/specs" "$repo/docs/build/checkpoints"
  printf 'spec\n' > "$wt1/docs/specs/new.md"
  printf 'checkpoint\n' > "$repo/docs/build/checkpoints/c1.md"
  git -C "$repo" worktree remove "$wt2"
  w_worktree "$repo" "$wt3"
  w_watch --batch 0 --timeout 1

  assert_eq "$(tab_join checkpoint "tree:$repo" "$repo: docs/build/checkpoints/c1.md")
$(tab_join docs "tree:$repo" "$wt1: docs/specs/new.md")
$(tab_join finished "tree:$repo" "$wt1/.toolbox/b1/progress.md")
$(tab_join gone "tree:$repo" "$wt2")
$(tab_join ledger "tree:$repo" "$wt1/.toolbox/b1/progress.md +2")
$(tab_join worktree "tree:$repo" "$wt3")" "$(w_events | sort)" "events"
  assert_contains "$w_out" "== ledger
$wt1/.toolbox/b1/progress.md
  Task 2: done
  Finished: 2026-12-11
==" "new ledger lines"
}

test_watch_reports_sessions_that_join_a_tree() {
  local repo wt1
  w_clock
  repo=$(new_repo)
  wt1="$TEST_TMP/wt1"
  w_worktree "$repo" "$wt1"
  w_watch "tree:$repo"

  fake_claude_session mt-wt "$wt1" "in the worktree"
  fake_claude_session mt-rev /Users/manager-test/elsewhere "a reviewer"
  mkdir -p "$wt1/.toolbox/b1"
  printf '{"session_id":"mt-rev"}\n' > "$wt1/.toolbox/b1/outside-claude.json"
  w_watch --batch 0 --timeout 1

  assert_eq "$(tab_join joined claude:mt-rev "status busy, 0 children, no log")
$(tab_join joined claude:mt-wt "status busy, 0 children, no log")" "$(w_events)" "events"
  assert_eq "[\"claude:mt-rev\",\"claude:mt-wt\",\"tree:$repo\"]" \
    "$(jq -c '.targets | sort' "$MANAGER/runs/r1/watch.state")" "saved targets"
}

test_watch_joins_a_claude_reviewer_whose_review_json_is_an_array() {
  local repo
  w_clock
  repo=$(new_repo)
  w_watch "tree:$repo"

  fake_claude_session mt-rev /Users/manager-test/elsewhere "a reviewer"
  mkdir -p "$repo/.toolbox/b1"
  printf '%s\n' '[{"type":"system","subtype":"init","session_id":"mt-rev"},{"type":"assistant","session_id":"mt-rev"},{"type":"result","is_error":false,"session_id":"mt-rev","result":"Verdict: approved"}]' \
    > "$repo/.toolbox/b1/outside-1.json"
  w_watch --batch 0 --timeout 1

  assert_eq "$(tab_join joined claude:mt-rev "status busy, 0 children, no log")" "$(w_events)" "events"
  assert_eq "[\"claude:mt-rev\",\"tree:$repo\"]" \
    "$(jq -c '.targets | sort' "$MANAGER/runs/r1/watch.state")" "saved targets"
}

test_watch_ignores_a_worktree_inside_a_toolbox_folder() {
  local repo wt
  w_clock
  repo=$(new_repo)
  wt="$TEST_TMP/wt1"
  w_worktree "$repo" "$wt"
  mkdir -p "$wt/.toolbox/b1"
  printf '# Ledger\n' > "$wt/.toolbox/b1/progress.md"
  w_watch "tree:$repo"

  git -C "$wt" worktree add -q --detach .toolbox/base HEAD 2> /dev/null || _fail "cannot add the scratch worktree"
  printf 'SECRET=1\n' > "$wt/.toolbox/base/.env"
  w_watch --batch 0 --timeout 1
  assert_eq timeout "$w_out" "report while the scratch worktree is there"
  assert_no_file "$MANAGER/runs/r1/evidence/wt1/base"

  git -C "$wt" worktree remove --force .toolbox/base
  w_watch --timeout 1
  assert_eq timeout "$w_out" "report once the scratch worktree is removed"
}

test_watch_batches_events_and_sums_them() {
  local lead
  w_clock
  lead=$(w_lead)
  w_watch claude:mt-lead

  fake_claude_session mt-lead /Users/manager-test/project "Lead work" idle
  w_compact_line > "$TEST_TMP/compact.line"
  w_at_sleep 1 "cat \"\$TEST_TMP/compact.line\" >> \"$lead\""
  w_watch --batch 2

  assert_eq "$(tab_join status claude:mt-lead "busy -> idle")
$(tab_join compacted claude:mt-lead "1 new")" "$(w_events)" "events"
  assert_eq 2 "$(w_sleeps)" "sleeps"
  assert_eq 120 "$(w_elapsed)" "seconds on the clock"
}

test_watch_batches_for_10_minutes_by_default() {
  w_clock
  w_lead > /dev/null
  w_watch claude:mt-lead

  fake_claude_session mt-lead /Users/manager-test/project "Lead work" idle
  w_watch

  assert_eq "$(tab_join status claude:mt-lead "busy -> idle")" "$(w_events)" "events"
  assert_eq 10 "$(w_sleeps)" "sleeps"
  assert_eq 600 "$(w_elapsed)" "seconds on the clock"
}

test_watch_times_out_after_30_minutes_by_default() {
  w_clock
  w_lead > /dev/null
  w_watch claude:mt-lead

  w_watch

  assert_eq timeout "$w_out"
  assert_eq 30 "$(w_sleeps)" "sleeps"
  assert_eq 1800 "$(w_elapsed)" "seconds on the clock"
}

test_watch_ends_at_once_on_an_urgent_event() {
  w_clock
  w_lead > /dev/null
  w_conv status=CASCADE_RUN_STATUS_RUNNING
  w_watch claude:mt-lead agy:mt-conv

  fake_claude_session mt-lead /Users/manager-test/project "Lead work" waiting
  w_watch --timeout 1
  assert_eq "$(tab_join status claude:mt-lead "busy -> waiting")" "$(w_events)" "events for a session waiting"
  assert_eq 0 "$(w_sleeps)" "sleeps for a session waiting"

  w_conv
  w_watch --timeout 1
  assert_eq "$(tab_join status agy:mt-conv "busy -> idle")" "$(w_events)" "events for an Antigravity lead that stopped"
  assert_eq 0 "$(w_sleeps)" "sleeps for an Antigravity lead that stopped"
}

test_watch_ends_at_once_on_a_finished_ledger_line() {
  local repo
  w_clock
  repo=$(new_repo)
  mkdir -p "$repo/.toolbox/b1"
  printf '# Ledger\n' > "$repo/.toolbox/b1/progress.md"
  w_watch "tree:$repo"

  printf 'Finished: 2026-12-11\n' >> "$repo/.toolbox/b1/progress.md"
  w_watch --timeout 1

  assert_eq "$(tab_join ledger "tree:$repo" "$repo/.toolbox/b1/progress.md +1")
$(tab_join finished "tree:$repo" "$repo/.toolbox/b1/progress.md")" "$(w_events)" "events"
  assert_eq 0 "$(w_sleeps)" "sleeps"
}

test_watch_times_out_with_no_event() {
  w_clock
  w_lead > /dev/null
  w_watch claude:mt-lead

  w_watch --timeout 2

  assert_exit 0 "$w_rc"
  assert_eq timeout "$w_out"
  assert_eq 2 "$(w_sleeps)" "sleeps"
  assert_eq 120 "$(w_elapsed)" "seconds on the clock"
}

test_watch_takes_agy_cli_as_the_same_target_as_agy() {
  w_clock
  w_conv
  w_watch agy-cli:mt-conv agy:mt-conv
  assert_eq "$(tab_join new agy:mt-conv "status idle, 0 children, no log")" "$(w_events)" "events"
  assert_eq '["agy:mt-conv"]' "$(jq -c .targets "$MANAGER/runs/r1/watch.state")" "saved targets"

  w_watch agy-cli:mt-conv --timeout 1
  assert_eq timeout "$w_out" "a second watch"
}

test_watch_writes_nothing_in_a_watched_repository() {
  local repo wt index status
  w_clock
  repo=$(new_repo "$TEST_TMP/my projects")
  wt="$TEST_TMP/my projects/wt one"
  w_worktree "$repo" "$wt"
  mkdir -p "$wt/.toolbox/b1" "$repo/.toolbox/b0"
  printf '# Ledger\n' > "$wt/.toolbox/b1/progress.md"
  printf '# Ledger\n' > "$repo/.toolbox/b0/progress.md"
  # A README time the index doesn't match makes any git command that refreshes
  # the index rewrite it.
  set_age "$repo/README.md" 10
  set_age "$wt/README.md" 10
  index=$(w_index_times "$repo" "$wt")
  status=$(w_git_status "$repo" "$wt")

  w_watch "tree:$repo"
  printf 'Task 1: done\n' >> "$wt/.toolbox/b1/progress.md"
  w_watch --batch 0 --timeout 1

  assert_contains "$w_out" "$(tab_join ledger "tree:$repo" "$wt/.toolbox/b1/progress.md +1")" "the ledger event"
  assert_eq "$index" "$(w_index_times "$repo" "$wt")" "the index files' times"
  assert_eq "$status" "$(w_git_status "$repo" "$wt")" "git status"
}

# w_index_times <checkout>...: each checkout's index modification time.
w_index_times() {
  local dir index
  for dir in "$@"; do
    index="$(git -C "$dir" rev-parse --absolute-git-dir)/index"
    stat -c %.9Y "$index" 2> /dev/null || stat -f %Fm "$index" || _fail "cannot read the time of $index"
  done
}

w_git_status() {
  local dir
  for dir in "$@"; do
    git -C "$dir" --no-optional-locks status --porcelain --ignored
  done
}

test_watch_copies_build_files_into_evidence() {
  local lead repo wt main_name
  w_clock
  lead=$(w_lead)
  claude_user_entry "$(date_at "$(($(/bin/date +%s) - 3600))" -u +%Y-%m-%dT%H:%M:%S.000Z)" /Users/manager-test/project > "$lead"
  repo=$(new_repo)
  main_name=$(basename "$repo")
  wt="$TEST_TMP/wt1"
  w_worktree "$repo" "$wt"
  mkdir -p "$wt/.toolbox/b1" "$repo/.toolbox/old" "$repo/.toolbox/now"
  printf '# Ledger b1\n' > "$wt/.toolbox/b1/progress.md"
  printf '# Ledger old\n' > "$repo/.toolbox/old/progress.md"
  set_age "$repo/.toolbox/old/progress.md" 7200
  printf '# Ledger now\n' > "$repo/.toolbox/now/progress.md"
  printf 'FAIL test_a\n' > "$wt/.toolbox/checks.log"
  printf 'FAIL test_old\n' > "$repo/.toolbox/checks.log"
  set_age "$repo/.toolbox/checks.log" 7200

  w_watch claude:mt-lead "tree:$repo"

  assert_eq "# Ledger b1" "$(cat "$MANAGER/runs/r1/evidence/wt1/b1/progress.md")" "the worktree's build"
  assert_eq "# Ledger now" "$(cat "$MANAGER/runs/r1/evidence/$main_name/now/progress.md")" "the main checkout's build"
  assert_no_file "$MANAGER/runs/r1/evidence/$main_name/old"
  assert_eq "FAIL test_a" "$(cat "$MANAGER/runs/r1/evidence/wt1/checks.log")" "the worktree's full check log"
  assert_no_file "$MANAGER/runs/r1/evidence/$main_name/checks.log"

  printf 'Task 1: done\n' >> "$wt/.toolbox/b1/progress.md"
  w_watch --batch 0 --timeout 1
  assert_eq "$(tab_join ledger "tree:$repo" "$wt/.toolbox/b1/progress.md +1")" "$(w_events)" "events after a ledger line"
  git -C "$repo" worktree remove --force "$wt"
  w_watch --timeout 1
  assert_eq "$(tab_join gone "tree:$repo" "$wt")" "$(w_events)" "events after the worktree is gone"
  assert_eq 0 "$(w_sleeps)" "sleeps: gone is urgent"
  assert_eq "# Ledger b1
Task 1: done" "$(cat "$MANAGER/runs/r1/evidence/wt1/b1/progress.md")" "the gone worktree's build"
}

test_watch_copies_nested_review_folders_and_joins_their_reviewers() {
  local lead repo wt main_name targets
  w_clock
  lead=$(w_lead)
  claude_user_entry "$(date_at "$(($(/bin/date +%s) - 3600))" -u +%Y-%m-%dT%H:%M:%S.000Z)" /Users/manager-test/project > "$lead"
  repo=$(new_repo)
  main_name=$(basename "$repo")
  wt="$TEST_TMP/wt1"
  w_worktree "$repo" "$wt"

  fake_agy_row antigravity-cli mt-agy-spec title="spec reviewer" 'workspace_uris=["file:///Users/manager-test/elsewhere"]'
  fake_claude_session mt-claude-wave /Users/manager-test/elsewhere "wave reviewer"
  fake_claude_session mt-claude-old /Users/manager-test/elsewhere "old reviewer"

  mkdir -p "$wt/.toolbox/b1/spec" "$repo/.toolbox/plan-wave-2/spec" \
    "$repo/.toolbox/main/tree" "$repo/.toolbox/old-spec/spec"
  printf '# Spec prompt\n' > "$wt/.toolbox/b1/spec/review-spec.md"
  printf '{"conversation_id":"mt-agy-spec"}\n' > "$wt/.toolbox/b1/spec/outside-1.json"
  printf '# Wave 2 prompt\n' > "$repo/.toolbox/plan-wave-2/spec/review-spec.md"
  printf '{"session_id":"mt-claude-wave"}\n' > "$repo/.toolbox/plan-wave-2/spec/outside-1.json"
  printf '# Old top file\n' > "$repo/.toolbox/main/old-note.md"
  set_age "$repo/.toolbox/main/old-note.md" 7200
  printf '# Tree prompt\n' > "$repo/.toolbox/main/tree/review-tree.md"
  printf '# Earlier spec\n' > "$repo/.toolbox/old-spec/spec/review-spec.md"
  printf '{"session_id":"mt-claude-old"}\n' > "$repo/.toolbox/old-spec/spec/outside-1.json"
  set_age "$repo/.toolbox/old-spec/spec/review-spec.md" 7200
  set_age "$repo/.toolbox/old-spec/spec/outside-1.json" 7200

  w_watch claude:mt-lead "tree:$repo"

  assert_exit 0 "$w_rc"
  assert_eq "# Spec prompt" "$(cat "$MANAGER/runs/r1/evidence/wt1/b1/spec/review-spec.md")" "worktree nested spec prompt"
  assert_eq "# Wave 2 prompt" "$(cat "$MANAGER/runs/r1/evidence/$main_name/plan-wave-2/spec/review-spec.md")" "main subdir-only spec prompt"
  assert_eq "# Tree prompt" "$(cat "$MANAGER/runs/r1/evidence/$main_name/main/tree/review-tree.md")" "main nested tree prompt"
  assert_no_file "$MANAGER/runs/r1/evidence/$main_name/old-spec"
  targets=$(jq -c '.targets | sort' "$MANAGER/runs/r1/watch.state")
  assert_contains "$targets" '"agy:mt-agy-spec"' "nested worktree reviewer joined"
  assert_contains "$targets" '"claude:mt-claude-wave"' "nested main reviewer joined"
  assert_not_contains "$targets" '"claude:mt-claude-old"' "earlier nested reviewer skipped"

  printf '# Spec prompt v2\n' > "$wt/.toolbox/b1/spec/review-spec.md"
  printf '# Round 2\n' > "$wt/.toolbox/b1/spec/review-2.md"
  w_watch --batch 0 --timeout 1
  git -C "$repo" worktree remove --force "$wt"
  w_watch --timeout 1
  assert_eq "# Spec prompt v2" "$(cat "$MANAGER/runs/r1/evidence/wt1/b1/spec/review-spec.md")" "updated nested file kept after worktree removal"
  assert_eq "# Round 2" "$(cat "$MANAGER/runs/r1/evidence/wt1/b1/spec/review-2.md")" "new nested file kept after worktree removal"
}

test_watch_refuses_a_live_lock_and_takes_a_dead_one() {
  local lock="$MANAGER/runs/r1/watch.lock" dead
  w_clock
  w_lead > /dev/null
  mkdir -p "$lock"
  printf '%s\n' "$TEST_RUNNER_PID" > "$lock/pid"

  w_watch claude:mt-lead
  assert_exit 1 "$w_rc"
  assert_eq "fail already watching: process $TEST_RUNNER_PID holds $lock" "$w_out" "a live holder"
  assert_eq "$TEST_RUNNER_PID" "$(cat "$lock/pid")" "the live holder's lock"

  /bin/sh -c 'exit 0' &
  dead=$!
  wait "$dead"
  printf '%s\n' "$dead" > "$lock/pid"
  w_watch claude:mt-lead
  assert_exit 0 "$w_rc"
  assert_eq "$(tab_join new claude:mt-lead "status busy, 0 children")" "$(w_events)" "events after a dead holder"
  assert_no_file "$lock"
}

w_ledger_report() {
  local repo=$1 lines=$2 text=$3 i
  mkdir -p "$repo/.toolbox/b1"
  printf '# Ledger\n' > "$repo/.toolbox/b1/progress.md"
  w_watch "tree:$repo"
  i=1
  while [ "$i" -le "$lines" ]; do
    printf '%s %s\n' "$text" "$i"
    i=$((i + 1))
  done >> "$repo/.toolbox/b1/progress.md"
  w_watch --batch 0 --timeout 1
}

# The first watch's report is 8 lines: the wake, a new event, 3 of commits and 3
# of the ledger. The second is 4 lines, then one a new ledger line.
test_watch_report_stops_at_120_lines() {
  local repo wakes="$MANAGER/runs/r1/wakes.md"
  w_clock
  repo=$(new_repo)
  w_ledger_report "$repo" 200 line

  assert_eq 121 "$(printf '%s\n' "$w_out" | wc -l | tr -d ' ')" "printed lines"
  assert_eq "$(tail -n 204 "$wakes" | head -n 120)" "$(printf '%s\n' "$w_out" | head -n 120)" "the printed report"
  assert_eq "… 84 of 204 lines more in $wakes" "$(printf '%s\n' "$w_out" | tail -n 1)" "the last line"
  assert_eq 212 "$(wc -l < "$wakes" | tr -d ' ')" "lines in wakes.md"
  assert_eq "  line 200" "$(tail -n 1 "$wakes")" "the end of wakes.md"
}

# Each new ledger line is 2002 characters, indented by 2, so 2005 bytes or more.
# The first 4 lines take 3 * <repo path length> + 106 bytes: at most 1980 bytes
# lets 4 long lines fit in 10000, and a fifth never does.
test_watch_report_stops_at_10000_bytes() {
  local repo wakes="$MANAGER/runs/r1/wakes.md" long
  w_clock
  repo=$(new_repo)
  [ $((3 * ${#repo} + 106)) -le 1980 ] || _fail "the repo path is too long for this test's numbers: $repo"
  long=$(printf '%2000s' '' | tr ' ' x)
  w_ledger_report "$repo" 10 "$long"

  assert_eq 9 "$(printf '%s\n' "$w_out" | wc -l | tr -d ' ')" "printed lines"
  assert_eq "$(tail -n 14 "$wakes" | head -n 8)" "$(printf '%s\n' "$w_out" | head -n 8)" "the printed report"
  assert_eq "… 6 of 14 lines more in $wakes" "$(printf '%s\n' "$w_out" | tail -n 1)" "the last line"
  assert_eq 22 "$(wc -l < "$wakes" | tr -d ' ')" "lines in wakes.md"
}

test_watch_rejects_a_run_outside_runs_and_bad_arguments() {
  local args
  w_clock
  for args in "--run $TEST_TMP/elsewhere claude:mt-a" "--run runs/../elsewhere claude:mt-a"; do
    # shellcheck disable=SC2086
    w_out=$("$MANAGER/bin/watch" $args 2>&1)
    assert_exit 1 "$?"
    assert_eq "fail the run folder must be under $MANAGER/runs" "$w_out" "[$args]"
  done
  assert_no_file "$TEST_TMP/elsewhere"
  for args in "" "--run" "--run runs/r1" "--run runs/r1 --timeout 0 claude:mt-a" \
    "--run runs/r1 --batch x claude:mt-a" "--run runs/r1 claude:mt-a bogus:mt-a" "--run runs/r1 claude:mt-a tree:relative"; do
    # shellcheck disable=SC2086
    w_out=$("$MANAGER/bin/watch" $args 2>&1)
    assert_exit 1 "$?"
    assert_eq "$W_USAGE" "$w_out" "[$args]"
  done
  assert_eq 0 "$(w_sleeps)" "sleeps"
}

test_watch_reads_databases_only_through_copies() {
  w_clock
  w_conv status=CASCADE_RUN_STATUS_RUNNING
  spy_sqlite3

  w_watch agy:mt-conv

  assert_eq "$(tab_join new agy:mt-conv "status busy, 0 children, no log")" "$(w_events)" "events"
  assert_eq 1 "$(grep -c "^-json $MANAGER/runs/.snap/[0-9]*/antigravity/conversation_summaries.db " \
    "$TEST_TMP/sqlite3.calls")" "sqlite3 calls on copies"
  assert_eq 1 "$(wc -l < "$TEST_TMP/sqlite3.calls" | tr -d ' ')" "sqlite3 calls"
  assert_eq "" "$(find "$MANAGER/runs/.snap" -mindepth 1)" "files left in runs/.snap"
}
