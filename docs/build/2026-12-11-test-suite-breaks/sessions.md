# Breaks: sessions

Each break was made in a private copy of `tests/` and `bin/`, never in the
working tree, and run with `/bin/bash <copy>/tests/manager.test.sh --match
<test> sessions`. The copy was deleted afterwards.

| Test | Break | Result |
|---|---|---|
| `test_sessions_prints_ten_columns_with_start_and_activity` | `bin/sessions` prints the last activity in the `started` column instead of `log_start` | FAIL seen |
| `test_sessions_title_matches_ignoring_case_and_children` | `titled` compares without `ascii_downcase` | FAIL seen |
| `test_sessions_folder_matches_path_below_or_text_and_combines_with_title` | `in_folder` takes `startswith($want)`, without the `/` | FAIL seen |
| `test_sessions_folder_matches_path_below_or_text_and_combines_with_title` | `in_folder` and `titled` joined with `or` | FAIL seen |
| `test_sessions_since_lists_ended_sessions_inside_the_window` | the cutoff 60 seconds earlier | FAIL seen |
| `test_sessions_since_lists_ended_sessions_inside_the_window` | the cutoff 180 seconds later | FAIL seen |
| `test_sessions_skips_set_aside_logs_and_lists_a_moved_log_once` | `find` without `! -name '*.*.jsonl'` | FAIL seen |
| `test_sessions_skips_set_aside_logs_and_lists_a_moved_log_once` | ended logs sorted oldest first (`-k2,2n`) | FAIL seen |
| `test_sessions_skips_set_aside_logs_and_lists_a_moved_log_once` | `claude_log` in `bin/lib.sh` keeps the older log (`-nt` reversed) | FAIL seen |
| `test_sessions_keeps_a_title_with_a_tab_or_newline_in_one_row` | `clean` without its `gsub` | FAIL seen |
| `test_sessions_keeps_a_title_with_a_tab_or_newline_in_one_row` | `agy_rows` in `bin/lib.sh` keeps a title's tabs and newlines | FAIL seen |
| `test_sessions_keeps_a_registry_newline_in_one_row` | none: `bin/sessions` before task 3.2's fix | FAIL seen |
| `test_sessions_counts_children_on_the_top_line` | `claude_child_status` in `bin/lib.sh` never returns `stopped` | FAIL seen |
| `test_sessions_counts_children_on_the_top_line` | `claude_subagents` counts a finished subagent without the cutoff | FAIL seen |
| `test_sessions_hides_the_managers_own_sessions_also_from_a_worktree` | `self_dir` in `bin/lib.sh` always returns `ROOT` | FAIL seen, from the worktree |
| `test_sessions_hides_the_managers_own_sessions_also_from_a_worktree` | the hidden ids without `below($all; .id)` | FAIL seen |
| `test_sessions_hides_ended_and_idle_sessions_in_temp_folders` | `scratch` without `(/private)?` | FAIL seen |
| `test_sessions_hides_ended_and_idle_sessions_in_temp_folders` | `scratch` hides running sessions too | FAIL seen |
| `test_sessions_reads_antigravity_rows` | `agy_rows` in `bin/lib.sh` keeps the desktop's copies of CLI rows | FAIL seen |
| `test_sessions_reads_antigravity_rows` | `agy_rows` ignores `not_fully_idle` | FAIL seen |
| `test_sessions_reads_antigravity_rows` | a year-0001 row's time stays 0, not its log's | FAIL seen |
| `test_sessions_reads_antigravity_rows` | a busy row's parents not kept | FAIL seen |
| `test_sessions_reads_one_harness_when_the_other_is_missing` | `read_agy` exits 1 when there is no database | FAIL seen |
| `test_sessions_reads_one_harness_when_the_other_is_missing` | `read_claude` exits 1 when there is no `CLAUDE_HOME` | FAIL seen |
| `test_sessions_reports_an_unreadable_database_and_lists_the_rest` | `agy_rows` in `bin/lib.sh` without its `fail cannot read` line | FAIL seen |
| `test_sessions_asks_claude_agents_and_falls_back_to_the_registry` | `claude_live` in `bin/lib.sh` looks for `claude-x` | FAIL seen |
| `test_sessions_asks_claude_agents_and_falls_back_to_the_registry` | `claude_live` returns when the command fails, with no warning or registry | FAIL seen |
| `test_sessions_warns_when_this_session_is_missing` | `missing_self` never warns | FAIL seen |
| `test_sessions_warns_when_this_session_is_missing` | `missing_self` warns when the session is listed | FAIL seen |
| `test_sessions_reads_databases_only_through_copies` | `agy_rows` in `bin/lib.sh` runs `sqlite3` on the live database | FAIL seen |
| `test_sessions_reads_databases_only_through_copies` | the exit trap does not delete `runs/.snap/<pid>` | FAIL seen |
| `test_sessions_rejects_bad_arguments` | no check that `--since` is a number | FAIL seen |
| `test_sessions_rejects_bad_arguments` | `--folder` takes an empty value or `/` | FAIL seen |
| `test_sessions_rejects_bad_arguments` | an unknown flag skipped | FAIL seen |
