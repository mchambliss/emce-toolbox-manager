# A test suite for the manager's scripts

Status: draft

## Intent and why

The scripts in `bin/` have only been checked by hand, on real data. The owner
wants an automated suite, so a change to any script is checked with one
command. The 2026-12-09 spec (`docs/specs/2026-12-09-manager-skill.md`) said
"no test suite"; the owner has reversed that.

## Goals

- One command runs every test on this Mac, under macOS `/bin/bash` 3.2, and
  exits non-zero on any failure.
- Every script has tests: `sessions`, `show`, `digest`, `watch` and `keep`.
  `bin/lib.sh` is tested through them.
- Each test was seen to fail once.
- `README.md` says how to run them, next to the `bash -n` and `shellcheck` checks.

## Non-goals

- Changing a script, except to fix a bug a test finds (see "Left to the builder").
- CI. The repo has none, and neither does emce-toolbox, the model.
- Checks that need a live harness or the owner's data: the 2026-12-09 spec's live
  runs in each harness, the `lsof` watch on live databases, timing on the largest
  local log, and the Antigravity desktop sandbox. They stay agent runs or hand
  checks.
- Linting the tests with `shellcheck`, as in emce-toolbox.

## Anti-goals

- A test that reads or writes the owner's real `~/.claude`, `~/.gemini`, or this
  repo's `runs/`.
- A test that runs the real `claude` or `agy`.
- A test that waits on the wall clock.
- A test whose expected value came from running the script.

## Constraints

- The runner and the tests run on macOS `/bin/bash` 3.2, with `set -u`.
- Tools: `bash`, `git`, `jq`, `sqlite3` and POSIX tools, as the scripts use. No
  new dependency.
- No change to any script to make it testable.

## Approach

The owner picked it: model the suite on emce-toolbox's offline tests
(`/Users/me/Development/emce-toolbox/tests/`, at `cfbd6f7`). That is a
plain-bash runner that sources one file per area and runs each `test_*` function
in its own subshell with a fresh scratch folder, plus shared helpers in
`tests/lib.sh`. It needs no new tool and always runs on bash 3.2.

## Design

**Today.** Each script finds `ROOT` from its own path (`$(dirname "$0")/..`),
sources `bin/lib.sh`, reads the harness folders under `$HOME` and
`$CLAUDE_CONFIG_DIR`, and writes only under `$ROOT/runs/`: its database copies
in `runs/.snap/<pid>/`, and a run folder for `watch` and `keep`. `self_dir`, the
manager's own main checkout whose sessions are hidden, comes from git at `ROOT`.
`claude_live` asks `claude agents --json` when `claude` is on `PATH`, and else
reads `$CLAUDE_HOME/sessions/*.json`.

**The change** adds `tests/` and touches no script. Each test gets:

- a scratch `HOME`, holding fake harness folders;
- a scratch manager root, `$MANAGER`, whose `bin` is a symlink to the repo's
  `bin/`. The real scripts run from there, so `ROOT` is the scratch root. Their
  `runs/` and `self_dir` stay in scratch;
- a `PATH` without `claude` and `agy`. Both are in `/opt/homebrew/bin` with `jq`
  and `git`, so the runner links every other tool into a folder of its own, as
  emce-toolbox's `path_without` does.

`bin/watch` runs on a fake clock: test versions of `sleep` and `date` on `PATH`.
`watch` waits only through `sleep` and reads time only through `date +%s`. Both
are external commands in bash 3.2, so a test controls them without changing the
script.

## The owner's decisions

- Model the suite on emce-toolbox's tests.
- After the outside reviews, build without waiting for approval.

## My own calls

- **Where the 2026-12-09 spec and a script's header comment disagree, the
  header wins.** Later commits changed those on purpose: `9bc5067` dropped the
  registry's `procStart` check and the host id column; 0.7.1 support made
  reviewer ids come from `outside-*.json`; the watch report is capped at 120
  lines or 10000 bytes, not 300 lines.
- **`--match <text>`** in the runner, beyond emce-toolbox's runner, so an agent
  can run one test or the tests that match a name.
- **The command names `/bin/bash`,** so the tests run on 3.2 even if a newer bash
  is installed later.
- **A guard in every fake-harness writer:** it fails unless `HOME` and
  `CLAUDE_CONFIG_DIR` lie under the test's scratch folder.
- **Fake ids start with `mt-`,** and fake session folders are made-up paths
  under `/Users/manager-test/`. A leak into the real harness folders can then be
  found with `grep`.
- **`bin/sessions`' time window uses the real clock.** `find -mmin` can't be
  faked. Fixtures sit at least 30 seconds inside or outside each edge.
- **No CI**, as above.

## Outside facts

| Fact | Shown by | Checked |
|---|---|---|
| `/bin/bash` is 3.2.57, and the only `bash` on `PATH` | `/bin/bash --version`; `which -a bash` | 2026-12-11 |
| In bash 3.2, `sleep` and `date` are external commands, not builtins | `/bin/bash -c 'type sleep date'` | 2026-12-11 |
| `claude`, `agy`, `jq` and `git` are all in `/opt/homebrew/bin`; `sqlite3` is in `/usr/bin` | `command -v` | 2026-12-11 |
| `jq` 1.8.2, `sqlite3` 3.54.0, `git` 2.56.1, `shellcheck` 0.12.0 | each tool's `--version` | 2026-12-11 |
| Antigravity's `conversation_summaries` table, with these column types: `conversation_id text` (primary key), `title text`, `agent_name text`, `parent_conversation_id text`, `status text`, `not_fully_idle numeric`, `killed numeric`, `workspace_uris text`, `source text`, `last_modified_time datetime`, stored like `2026-12-12 03:45:25.601478+00:00` | `.schema` and a `-json` query on a copy of `~/.gemini/antigravity-cli/conversation_summaries.db` | 2026-12-11 |
| `touch -t <CCYYMMDDhhmm.SS>` with `/bin/date -r <epoch>` sets a file's age to the second | a scratch file aged 3630 seconds | 2026-12-11 |
| In a bash 3.2 subshell, `$$` is the parent shell's pid; a waited-for background job's pid fails `kill -0` | a scratch script | 2026-12-11 |
| A script run through a symlinked `bin/` takes the symlink's parent as `ROOT`, and writes `runs/.snap/` there | spike: `bin/sessions` from a scratch root | 2026-12-11 |
| A fake `sleep` that advances a clock file, and a fake `date` that prints it for `+%s`, make `bin/watch --timeout 1` print `timeout` in 0.3 seconds | spike | 2026-12-11 |
| emce-toolbox's runner (`tests/emce-toolbox.test.sh`) and helpers (`tests/lib.sh`) | read at `cfbd6f7` | 2026-12-11 |

## Left to the builder

- Fixture contents, test names, and helper bodies.
- Helpers that one area uses stay in its file, with a prefix such as `sh_` for
  `show`, as in emce-toolbox.
- A test that finds a bug in a script: if the fix is a few lines, fix it as a
  task of its own in that group, with the test as its failing test and a `fix:`
  commit. Otherwise hold the test back, and name the bug and the test in the
  closing report.

## Build outline

**Size:** Medium, 7 tasks in 3 groups.

### Shape

**Units.** All live in `tests/`.

| Unit | Interface | Home | Used by |
|---|---|---|---|
| The runner | `/bin/bash tests/manager.test.sh [--match <text>] [<area>...]`. Sources `tests/test-<area>.sh` for each area named, or every one. Runs each `test_*` function whose name contains `<text>` in its own subshell, with the environment below. Prints `PASS <test>`, or `FAIL <test>` with the test's output and `(test exited with status <n>)` when non-zero. Ends with `<n> test(s) failed` and exits 1 on any failure, else exits 0. Prints `unknown test area: <area> (no <path>)` or `no tests found` and exits 1 | `tests/manager.test.sh` | every task |
| Assertions | `assert_eq <expected> <actual> [<label>]`, `assert_contains`, `assert_not_contains`, `assert_exit <expected> <actual>`, `assert_file`, `assert_no_file`: emce-toolbox's, unchanged. Each prints `  FAIL: …` and marks the test failed | `tests/lib.sh` | every task |
| `path_without <tool>...`, `fake_command <command> <script>`, `new_repo [<parent>]` | emce-toolbox's, unchanged | `tests/lib.sh` | 1.1, 3.1, 3.2, 3.3 |
| `new_manager <dir>` | makes a git repo at `<dir>` with one commit that holds `bin`, a symlink to the repo's `bin/` | `tests/lib.sh` | 1.1 (the runner calls it) |
| `in_scratch` | succeeds when `HOME` and `CLAUDE_CONFIG_DIR` lie under `TEST_TMP`; else fails the test | `tests/lib.sh` | 1.1, 3.1 |
| `set_age <file> <seconds>` | sets the file's modification time to that many seconds ago, by `/bin/date`, which the fake clock doesn't change | `tests/lib.sh` | 3.1, 3.2, 3.3 |
| Fake Claude Code | `fake_claude_session <sid> <cwd> [<name>] [<status>]`: a registry file `$CLAUDE_CONFIG_DIR/sessions/<sid>.json` whose `pid` is the runner's, alive all run. `fake_claude_log <sid> <cwd>`: prints the log's path under `$CLAUDE_CONFIG_DIR/projects/<cwd, each / and . as ->/`, and makes its folder. `fake_claude_subagent <log> <agent id> <type> <description> [finished]`: writes `subagents/agent-<id>.jsonl` with one entry and its `.meta.json` | `tests/lib.sh` | 3.1, 3.2, 3.3 |
| Fake Antigravity | `fake_agy_row <store> <id> [<column>=<value>...]`: inserts or replaces a row in `$HOME/.gemini/<store>/conversation_summaries.db`, made on first use with the columns above. Unset columns default to empty text, status `CASCADE_RUN_STATUS_IDLE`, `0` flags, `workspace_uris` `[]`, and the current time. `fake_agy_log <store> <id>`: prints the path of `brain/<id>/.system_generated/logs/transcript_full.jsonl` there, and makes its folder. Both call the real `sqlite3` by its absolute path | `tests/lib.sh` | 3.1, 3.2, 3.3 |
| `spy_sqlite3` | puts a `sqlite3` first on `PATH` that appends its arguments, one call a line, to `$TEST_TMP/sqlite3.calls`, then runs the real one | `tests/lib.sh` | 3.1, 3.2 |
| The fake clock | `w_clock`: fake `sleep` and `date` through `fake_command`. The clock starts at a fixed epoch in `$TEST_TMP/clock`; `sleep <s>` adds `<s>`; `date +%s` prints it; any other `date` runs `/bin/date`. `w_at_sleep <n> <command>` runs `<command>` during the `<n>`th sleep, to change the world mid-watch | `tests/test-watch.sh` | 3.2 |

**Each test's environment,** set by the runner before the test runs:

- `TEST_TMP`: a fresh folder under the suite's scratch folder, and the working
  directory. The suite's folder is `mktemp -d` under `${TMPDIR:-/tmp}`, deleted
  on exit.
- `HOME=$TEST_TMP/home` (made) and `CLAUDE_CONFIG_DIR=$HOME/.claude` (not made:
  a test makes the harness folders it needs).
- `PATH`: `path_without claude agy`.
- `CLAUDE_CODE_SESSION_ID` and `ANTIGRAVITY_CONVERSATION_ID` unset.
- `MANAGER=$TEST_TMP/manager`, made by `new_manager`. Tests run scripts only as
  `"$MANAGER/bin/<script>"`.

**Rules.**

| Rule | Owner |
|---|---|
| No test touches the real harness folders or this repo's `runs/` | the runner's environment; `in_scratch` in every fake writer |
| No test runs the real `claude` or `agy` | the runner's `PATH` |
| No test sleeps; only `watch` tests move time, through the fake clock | `w_clock` |

**Shared data formats.** The fakes write the files the scripts read, in the
shapes the scripts' code reads: the registry, the logs and subagent files, and
the database. `watch.state` is shared by `watch` and `keep`: `keep` tests make it
by running `bin/watch`, never by hand, so a change to its format fails them.

**Time, input and outside services.** Time: the fake clock for `watch`; for
`sessions`, the real clock with 30-second margins. Input: fixture files that the
fakes write under the scratch `HOME`, and scratch git repositories from
`new_repo`. Outside services: `claude` is off `PATH`, and a test of the
`claude agents --json` path puts a fake `claude` there with `fake_command`. `git`
and `sqlite3` are real, on scratch data.

### Groups

| Group | Task | Files |
|---|---|---|
| 1 | 1.1 The runner, the shared helpers, and each test's environment | `tests/manager.test.sh`, `tests/lib.sh` |
| 1 | 1.2 `README.md`: the checks table, and `tests/` in the files table | `README.md` |
| 2 | 2.1 Tests for `bin/show` | `tests/test-show.sh` |
| 2 | 2.2 Tests for `bin/digest` | `tests/test-digest.sh` |
| 3 | 3.1 The fake harnesses, `spy_sqlite3`, and tests for `bin/sessions` | `tests/lib.sh`, `tests/test-sessions.sh` |
| 3 | 3.2 Tests for `bin/watch` | `tests/test-watch.sh` |
| 3 | 3.3 Tests for `bin/keep` | `tests/test-keep.sh` |

Groups 2 and 3 each need only group 1.

**What each area's tests cover.** Each row is one behavior and the fault it
catches. A test may cover several rows.

`bin/show` (2.1):

| Behavior | Fault caught |
|---|---|
| Prints the entries at single positions and at ranges, as `[<n>] <head>` with an indented body, for a Claude entry and an Antigravity step | wrong entries, or a format the other reads wrongly |
| A line that isn't JSON prints as `not an entry this reads` | a bad line stops the output |
| Default caps: a field over 2000 characters and an entry over 10000 are cut, each marked `… <n> more characters …`; the output stops before an entry that would pass 10000 bytes, with `… <n> more entries, from [<n>]`; the first entry always prints | a cap lost or moved |
| `--brief`: fields cut at 200 characters and entries at 800; a range with a large entry in it prints every entry, where the default stops at it | `--brief` not applied to one of the caps |
| `--full`: nothing cut, and no stop | a cap left on |
| `--brief --full`, a repeated flag, an unknown flag and a bad position each print `fail usage: show <log> <position>... [--brief | --full]` on stderr and exit 1 | conflicting flags accepted |
| A position past the end fails with `no position <n>: the log has <m> entries`; a range's end past it is cut to the end; a half-written last line is not a position | reading past the log, or a half line |

`bin/digest` (2.2), following the 2026-12-09 spec's checks:

| Behavior | Fault caught |
|---|---|
| A Claude log with a compaction, failed tool calls, a skill, a plugin file read, a plugin script with `ok` and `fail` lines, a message, owner input, a gap over 10 minutes and a repeated message id: every line of the digest, worked out by hand | a section miscounted or lost |
| An Antigravity log with a `CHECKPOINT`, `ERROR` steps, non-zero exits, a background task and a message: every line, worked out by hand | the same, in the other format |
| Run again from the printed position: `no new entries`; after new lines, only those; a call before `--from` pairs with its result after it, with no orphan warning | entries read twice, or a result without its call |
| Limits: a section over 25 items ends `… <n> more`; output over 150 lines ends `… <n> more`, then `position=`; `--all` lifts both | a limit lost, or `position=` cut |
| A half-written last line is left out, and the position doesn't pass it | a half line read or skipped for good |
| `--to` stops early; `--from` past the end reads from the start with its note | wrong window |
| `warn` lines: entries that aren't JSON, 200 entries with no turn | a format change goes unnoticed |
| Usage errors and an unreadable log fail on stderr and exit 1 | bad input accepted |

`bin/sessions` (3.1):

| Behavior | Fault caught |
|---|---|
| The header and every row have 10 tab-separated columns | a column lost or added |
| `--title` matches a session's title, ignoring case, and a child's title, on the top session's line | case or children ignored |
| `--folder` as a path matches the folder or below it, not a longer name; as text, it ignores case; with `--title`, both must match | the two filters not combined |
| `--since`: an ended session's log 30 seconds outside the window is left out, one inside is listed as `ended`; without `--since`, none is | the window's exact check lost |
| `<id>.orphaned-<time>.jsonl`, newer than `<id>.jsonl`, is neither listed nor taken as the log; one log in two project folders is listed once, from the newer | a set-aside or duplicate log listed |
| A title with a tab or a newline, from the registry, a log's `custom-title`, and the database, prints as one 10-column row | a broken row |
| `started` is the log's first timestamp, cut to the second; `-` without one | `started` taken from the wrong place |
| Children count on their top session's line, with `<n> busy`; a finished subagent counts only within `--since`; an interrupted one is not busy | children listed or miscounted |
| Sessions in the manager's own main checkout are hidden, with their children, also when run from a worktree of it | the manager lists itself |
| Ended Claude sessions and idle Antigravity ones in `/tmp`, `/private/var/folders` or a mktemp-style hidden folder are hidden; running ones there are listed | test runs listed, or real work hidden |
| Antigravity: CLI rows are `agy-cli`, with logs under `antigravity-cli`; desktop rows with source `CORTEX_TRAJECTORY_SOURCE_CLI` are left out; status `killed`, `busy` (running, or `not_fully_idle` 1) or `idle`; a busy child keeps its idle parent listed; a year-0001 time takes the log's time | rows doubled or mislabeled |
| One harness missing: exit 0 with the other's rows; none: `fail no harness could be read: …` on stderr, exit 1; an unreadable database: `fail cannot read <path>` on stderr | one harness's failure hides the other |
| With `claude` on `PATH`, sessions come from `claude agents --json`; when it fails, a `warn` line, then the registry | the documented list ignored |
| `CLAUDE_CODE_SESSION_ID` not among the sessions read prints its `warn` line | a format change goes unnoticed |
| `sqlite3` never opens a live database, and `runs/.snap/` is empty afterwards | a live database opened, or copies left |
| Usage errors exit 1 with the usage line | bad input accepted |

`bin/watch` (3.2), following the 2026-12-09 spec's checks, with the fake clock:

| Behavior | Fault caught |
|---|---|
| First watch of a run: exits at once, with `new` for each target and its status (`ended` for a session with only a log), and a digest of each log from position 0; saves `watch.state`; appends the report to `wakes.md` | the first report delayed or partial |
| Each event kind, against the state a first watch saved: `status`, `ended` (registry file removed), `compacted`, `child`, `child-done` (finished, and `stopped` for an interrupted subagent), an Antigravity status change and a new child row, `ledger` (with the new lines under `== ledger`), `finished`, `docs`, `checkpoint`, `worktree`, `gone`, and `joined` for a session in a worktree and for an id in an `outside-*.json` | an event kind lost |
| Misses nothing between watches: a change made while no watch runs is reported at the next watch's first poll | state not compared at start |
| Urgent events end the watch at the first poll; others wait for `--batch` minutes and are reported together, summed over the batch; with no event, `timeout` after `--timeout` minutes | batching or timeout broken |
| `agy-cli:<id>` is the same target as `agy:<id>` | a target watched twice |
| Writes nothing in a watched repository at a path with a space: `.git/index`'s time and `git status --porcelain --ignored` are unchanged by a watch | the manager disturbs a build |
| Evidence: changed `.toolbox/<name>/` files are copied to `evidence/<worktree>/<name>/`, and are there after the worktree is gone; an earlier build's folder in the main checkout, older than the first lead's start, is not copied | evidence lost or polluted |
| One watch per run: a lock held by a live process prints `fail already watching: process <pid> holds <lock>` and exits 1; a dead holder's lock is taken over | two watches on one run |
| The printed report stops at 120 lines or 10000 bytes, with `… <n> of <m> lines more in <run>/wakes.md`; `wakes.md` gets it all | output over the limit |
| A run folder outside `runs/`, and usage errors, fail and exit 1 | bad input accepted |
| `sqlite3` never opens a live database, and `runs/.snap/` is empty afterwards | a live database opened, or copies left |

`bin/keep` (3.3), after a real `bin/watch`:

| Behavior | Fault caught |
|---|---|
| Copies each log the watch saw, a Claude lead, its subagent and an Antigravity conversation, gzipped, to `evidence/logs/<key, : and / as ->.jsonl.gz`, printing `kept <path>`; a tree target has none | a log not kept, or a wrong name |
| A copy newer than its log is skipped; a log changed since is copied again | copies redone, or stale |
| A log that is gone prints `fail cannot copy <log>`, keeps the others, leaves no `.tmp`, and exits 1 | one failure stops the rest, or is swallowed |
| No watch state, a run folder outside `runs/`, and usage errors fail and exit 1 | bad input accepted |

### Marked risks

- **1.1 and 3.1: data loss.** A fake writer that ran with the owner's `HOME`
  would write fake sessions into the real `~/.claude` or `~/.gemini`. The
  runner's environment and `in_scratch` guard against it.

### How each requirement is checked

| Requirement | Check | By |
|---|---|---|
| One command runs every test and exits non-zero on a failure | Run it: all `PASS`, exit 0. Break one test's expected value: `FAIL <that test>`, exit 1; restore it | agent run, in 1.1 with a throwaway area file, and again at the end |
| One area, and tests by name | `/bin/bash tests/manager.test.sh show` and `--match title` run only those; an unknown area exits 1 | agent run |
| No test touches the real harness or `runs/` | `in_scratch` fails a test whose `HOME` is not scratch (a throwaway test in 1.1). After a full run, `grep -rl 'mt-'` finds nothing in `~/.claude/sessions`, nothing named `mt-*` is in `~/.claude/projects` or `~/.gemini/*/brain`, and this repo's `runs/` is unchanged | agent run |
| Every behavior in the tables above | its test | test |
| Each test was seen to fail | Break the code the test guards, run it with `--match`, see `FAIL`, then `git checkout -- bin/<script>`. Record each break in `docs/build/2026-12-11-test-suite-breaks.md`, one line a test | agent run, per task |
| The tests run on bash 3.2 | the command names `/bin/bash` | agent run |
| `README.md` names the commands | read it | review |

**Finished** means the full run passes on this Mac in under 60 seconds, every
test has its recorded break, the leak check finds nothing, and `README.md` has
the table.

### Exact values

- Commands: `/bin/bash tests/manager.test.sh`, `… <area>`, `… --match <text>`.
- Area files: `tests/test-sessions.sh`, `test-show.sh`, `test-digest.sh`,
  `test-watch.sh`, `test-keep.sh`.
- `show`: fields 2000 and entries 10000 characters, output 10000 bytes;
  `--brief` 200 and 800; `--full` none.
- `digest`: 150 lines, 25 items a section, 200-character excerpts, gaps over 10
  minutes, a 2000-line lookback, the format warning at 200 entries.
- `watch`: polls every 60 seconds, batches 10 minutes and times out after 30 by
  default, prints at most 120 lines or 10000 bytes.
- `sessions --since` counts hours; fixtures sit 30 seconds or more from an edge.
- The suite runs in under 60 seconds, and no test sleeps.

### Inputs most likely to break it

| Input | Test |
|---|---|
| A path with a space | the watched repository in 3.2's write check |
| A Claude project folder whose name starts with `-` | every fake Claude log: `fake_claude_log` names folders as Claude Code does |
| This session's own `CLAUDE_CODE_SESSION_ID` leaking into a test | the runner unsets it; 3.1's `warn` test sets it on purpose |
| The real `claude` on `PATH` | the runner's `PATH`; 3.1's fake `claude` test |
| A slow run near the `--since` edge | 30-second margins |
| A watch that would sleep for real | every 3.2 test uses `w_clock`; the suite's time limit |
