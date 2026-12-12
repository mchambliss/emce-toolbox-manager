# Breaks: helpers

The guards these tests check are in `tests/lib.sh`, not `bin/`, so each break is
there. Each was run with `/bin/bash tests/manager.test.sh --match refuses`, then
`tests/lib.sh` was restored.

| Test | Break | Result |
|---|---|---|
| `test_fake_claude_session_refuses_home_outside_scratch` | `in_scratch \|\| return 1` taken out of `fake_claude_session` | FAIL seen, that test only |
| `test_fake_claude_log_refuses_home_outside_scratch` | `in_scratch \|\| return 1` taken out of `fake_claude_log` | FAIL seen, that test only |
| `test_fake_claude_subagent_refuses_home_outside_scratch` | `in_scratch \|\| return 1` taken out of `fake_claude_subagent` | FAIL seen, that test only |
| `test_fake_agy_row_refuses_home_outside_scratch` | `in_scratch \|\| return 1` taken out of `fake_agy_row` | FAIL seen, that test only |
| `test_fake_agy_log_refuses_home_outside_scratch` | `in_scratch \|\| return 1` taken out of `fake_agy_log` | FAIL seen, that test only |
| all five | `in_scratch` without its `HOME` check | FAIL seen, all five, on the case of `HOME` outside and `CLAUDE_CONFIG_DIR` inside |
| all five | `in_scratch` without its `CLAUDE_CONFIG_DIR` check | FAIL seen, all five |
| `test_fake_claude_subagent_refuses_a_log_outside_scratch` | the test run before `fake_claude_subagent` checked its log | FAIL seen: both logs written to, outside `TEST_TMP` |
| `test_fake_claude_subagent_refuses_a_log_outside_scratch` | the log check without `_under`, refusing only a path with `..` | FAIL seen: the plain path outside `TEST_TMP` written to |
