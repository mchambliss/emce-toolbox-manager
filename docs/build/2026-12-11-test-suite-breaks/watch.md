# Breaks: watch

Each break was made in a private copy of `tests/` and `bin/`, never in the
working tree, and run with `/bin/bash <copy>/tests/manager.test.sh --match
<test> watch`. The copy was deleted afterwards.

| Test | Break | Result |
|---|---|---|
| `test_watch_first_watch_reports_every_target_at_once` | `urgent` without `new` | FAIL seen: 10 sleeps |
| `test_watch_first_watch_reports_every_target_at_once` | a log with no saved position digested from 1, not 0 | FAIL seen |
| `test_watch_first_watch_reports_every_target_at_once` | the report not appended to `wakes.md` | FAIL seen |
| `test_watch_reports_claude_session_events` | `wakes.md` overwritten, not appended to | FAIL seen |
| `test_watch_reports_claude_session_events` | `claude_child_status` in `bin/lib.sh` never returns `stopped` | FAIL seen |
| `test_watch_reports_claude_session_events` | `snap_claude` counts no compactions | FAIL seen |
| `test_watch_reports_a_change_made_between_watches_at_the_first_poll` | the saved snapshot not read at start | FAIL seen: `new`, not `ended` |
| `test_watch_reports_antigravity_status_and_new_child` | `snap_agy` finds no descendants | FAIL seen |
| `test_watch_reports_tree_events` | no `gone` event | FAIL seen |
| `test_watch_reports_tree_events` | no file taken as a checkpoint | FAIL seen |
| `test_watch_reports_tree_events` | the ledger section starts a line early | FAIL seen |
| `test_watch_reports_sessions_that_join_a_tree` | ids in `outside-*.json` not joined | FAIL seen |
| `test_watch_reports_sessions_that_join_a_tree` | sessions in a worktree not joined | FAIL seen |
| `test_watch_batches_events_and_sums_them` | the batch counted in half minutes | FAIL seen: 1 sleep |
| `test_watch_ends_at_once_on_an_urgent_event` | `urgent` without `-> waiting` | FAIL seen |
| `test_watch_ends_at_once_on_an_urgent_event` | `urgent` without an Antigravity lead that stopped | FAIL seen, that case only |
| `test_watch_ends_at_once_on_a_finished_ledger_line` | `urgent` without `finished` | FAIL seen: 1 sleep, that test only |
| `test_watch_copies_build_files_into_evidence` | `urgent` without `gone` | FAIL seen: 1 sleep, that test only |
| `test_watch_batches_for_10_minutes_by_default` | default batch 1, not 10 | FAIL seen: 1 sleep, that test only |
| `test_watch_times_out_after_30_minutes_by_default` | default timeout 5, not 30 | FAIL seen: 5 sleeps; the batch test fails too, its batch cut at 5 minutes |
| `test_watch_times_out_with_no_event` | the timeout counted in half minutes | FAIL seen: 1 sleep |
| `test_watch_takes_agy_cli_as_the_same_target_as_agy` | `agy-cli:<id>` kept as its own target | FAIL seen |
| `test_watch_writes_nothing_in_a_watched_repository` | evidence copied into the worktree | FAIL seen: `git status` |
| `test_watch_writes_nothing_in_a_watched_repository` | `snap_tree` runs `git status` in each worktree | FAIL seen: the index's time |
| `test_watch_writes_nothing_in_a_watched_repository` | `snap_tree` runs `git status` only in worktrees other than the main checkout | FAIL seen: the worktree's index time |
| `test_watch_copies_build_files_into_evidence` | `earlier_build` always false | FAIL seen: the old build copied |
| `test_watch_copies_build_files_into_evidence` | no file copied | FAIL seen |
| `test_watch_copies_build_files_into_evidence` | a file copied only when it has no copy yet (`[ ! -e "$dst" ]` for `! cmp -s`) | FAIL seen: the ledger line added later missing |
| `test_watch_refuses_a_live_lock_and_takes_a_dead_one` | a live holder not checked | FAIL seen |
| `test_watch_refuses_a_live_lock_and_takes_a_dead_one` | a dead holder's lock not taken over | FAIL seen |
| `test_watch_report_stops_at_120_lines` | `REPORT_LINES=300` | FAIL seen, that test only |
| `test_watch_report_stops_at_10000_bytes` | `REPORT_BYTES=100000` | FAIL seen, that test only |
| both report tests | no `… <n> of <m> lines more` line | FAIL seen, both |
| `test_watch_rejects_a_run_outside_runs_and_bad_arguments` | `--timeout 0` accepted | FAIL seen |
| `test_watch_rejects_a_run_outside_runs_and_bad_arguments` | `run_dir` in `bin/lib.sh` without its `..` check | FAIL seen |
| `test_watch_rejects_a_run_outside_runs_and_bad_arguments` | an unknown argument skipped | FAIL seen |
| `test_watch_rejects_a_run_outside_runs_and_bad_arguments` | `tree:` takes a relative path | FAIL seen |
| `test_watch_reads_databases_only_through_copies` | `agy_rows` in `bin/lib.sh` runs `sqlite3` on the live database | FAIL seen |
| `test_watch_reads_databases_only_through_copies` | the exit trap does not delete `runs/.snap/<pid>` | FAIL seen |
