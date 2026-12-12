# Breaks: keep

Each break was made in a private copy of `tests/` and `bin/`, never in the
working tree, and run with `/bin/bash <copy>/tests/manager.test.sh --match
<test> keep`. The copy was deleted afterwards.

| Test | Break | Result |
|---|---|---|
| `test_keep_copies_each_log_the_watch_saw` | a copy's name keeps the `/` (`tr ':' '-'`) | FAIL seen |
| `test_keep_copies_each_log_the_watch_saw` | the log copied with `cat`, not gzipped | FAIL seen |
| `test_keep_copies_each_log_the_watch_saw` | subagents' logs not read from the state | FAIL seen |
| `test_keep_skips_a_current_copy_and_copies_a_changed_log` | no skip of a copy newer than its log | FAIL seen |
| `test_keep_skips_a_current_copy_and_copies_a_changed_log` | the skip test reversed (`[ "$log" -nt "$dst" ]`) | FAIL seen |
| `test_keep_reports_a_gone_log_and_keeps_the_others` | a failure doesn't set the exit status | FAIL seen |
| `test_keep_reports_a_gone_log_and_keeps_the_others` | the first failure exits | FAIL seen |
| `test_keep_reports_a_gone_log_and_keeps_the_others` | no `[ -f "$log" ]` check and no `rm -f "$dst.tmp"` | FAIL seen: a `.tmp` left |
| `test_keep_reports_a_gone_log_and_keeps_the_others` | no `[ -f "$log" ]` check alone | PASS: `gzip` fails and the `.tmp` is removed, so nothing changes |
| `test_keep_rejects_no_state_a_run_outside_runs_and_bad_arguments` | the usage check takes any two or more arguments | FAIL seen |
| `test_keep_rejects_no_state_a_run_outside_runs_and_bad_arguments` | no check for `watch.state` | FAIL seen |
| `test_keep_rejects_no_state_a_run_outside_runs_and_bad_arguments` | the state check takes the run folder alone | FAIL seen |
| `test_keep_rejects_no_state_a_run_outside_runs_and_bad_arguments` | `run_dir` in `bin/lib.sh` without its `..` check | FAIL seen |
| the three tests that run a watch | `bin/watch` never finds an event (`evs=""`), so its first poll sleeps | FAIL seen in under 3 seconds: the fake `sleep` kills the watch, which exits 143 |
