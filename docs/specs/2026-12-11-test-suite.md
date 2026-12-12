# A test suite for the manager's scripts

Status: dive in 2026-12-11

## Intent and why

The scripts in `bin/` have only been checked by hand, on real data. The owner
wants an automated suite, so a change to any script is checked with one
command. The 2026-12-09 spec said "no test suite"; the owner has reversed that.
That spec is not in git: it is untracked, at
`/Users/me/Development/emce-toolbox-manager/docs/specs/2026-12-09-manager-skill.md`.
The tables in this spec replace its checks for the scripts; a builder needs
nothing from it.

## Goals

- One command runs every test on this Mac, under macOS `/bin/bash` 3.2, and
  exits non-zero on any failure.
- Every script has tests: `sessions`, `show`, `digest`, `watch` and `keep`.
  `bin/lib.sh` is tested through them.
- Each test was seen to fail once.
- `README.md` says how to run them, beside the `bash -n` and `shellcheck` checks.

## Non-goals

- Changing a script, except to fix a bug a test finds (task 3.2, and "Left to
  the builder").
- CI. The repo has none, and neither does emce-toolbox, the model.
- Checks that need a live harness or the owner's data: live runs in each
  harness, an `lsof` watch on live databases, timing on the largest local log,
  and the Antigravity desktop sandbox. They stay agent runs or hand checks.
- Linting the tests with `shellcheck`, as in emce-toolbox.

## Anti-goals

- A test that reads or writes the owner's real `~/.claude`, `~/.gemini`, or a
  checkout's `runs/`.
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
`tests/lib.sh`. It needs no new tool and always runs on bash 3.2. The shape
table below states every helper this spec takes from it, so a builder needs
nothing from that repo.

## Design

**Today.** Each script finds `ROOT` from its own path with
`cd "$(dirname "$0")/.." && pwd -P`, sources `bin/lib.sh`, reads the harness
folders under `$HOME` and `$CLAUDE_CONFIG_DIR`, and writes only under
`$ROOT/runs/`: its database copies in `runs/.snap/<pid>/`, and a run folder for
`watch` and `keep`. `self_dir`, the manager's own main checkout whose sessions
are hidden, comes from git at `ROOT`. `claude_live` asks `claude agents --json`
when `claude` is on `PATH`, and else reads `$CLAUDE_HOME/sessions/*.json`,
keeping files whose `pid` is alive.

**The change** adds `tests/` and touches no script but `bin/sessions`, for one
bug (task 3.2). Each test gets:

- a scratch `HOME`, holding fake harness folders;
- a scratch manager root, `$MANAGER`, whose `bin` is a symlink to the repo's
  `bin/`. The real scripts run from there, so `ROOT` is the scratch root. Their
  `runs/` and `self_dir` stay in scratch;
- a `PATH` without `claude` and `agy`. Both are in `/opt/homebrew/bin` with `jq`
  and `git`, so the runner links every other tool into a folder of its own.

Every scratch path is physical (`pwd -P`). On macOS `$TMPDIR` is under
`/var/folders`, a symlink to `/private/var/folders`, while the scripts' `ROOT`
and git's worktree paths are physical. A test's paths must match theirs.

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
- **A guard in every fake-harness writer,** and a test of that guard: it fails
  unless `HOME` and `CLAUDE_CONFIG_DIR` lie under the test's scratch folder. The
  test checks a safety guard in a helper, not the fake's likeness to the harness,
  so it doesn't break "never checks the fake itself".
- **Fake ids start with `mt-`,** and fake session folders are made-up paths
  under `/Users/manager-test/`. A leak into the real harness folders can then be
  found with `grep` and a query.
- **`bin/sessions`' time window uses the real clock.** `find -mmin` can't be
  faked. Fixtures sit at least 30 seconds inside or outside each edge.
- **Each test's break is recorded in `docs/build/`,** one file per area, so the
  owner can see what each test was seen to catch. `docs/` is committed and never
  pushed.
- **No CI**, as above.

## Outside facts

| Fact | Shown by | Checked |
|---|---|---|
| `/bin/bash` is 3.2.57, and the only `bash` on `PATH` | `/bin/bash --version`; `which -a bash` | 2026-12-11 |
| In bash 3.2, `sleep` and `date` are external commands, not builtins | `/bin/bash -c 'type sleep date'` | 2026-12-11 |
| `claude`, `agy`, `jq` and `git` are all in `/opt/homebrew/bin`; `sqlite3` is in `/usr/bin` | `command -v` | 2026-12-11 |
| `jq` 1.8.2, `sqlite3` 3.54.0, `git` 2.56.1, `shellcheck` 0.12.0 | each tool's `--version` | 2026-12-11 |
| Antigravity's `conversation_summaries` table, with these column types: `conversation_id text` (primary key), `title text`, `agent_name text`, `parent_conversation_id text`, `status text`, `not_fully_idle numeric`, `killed numeric`, `workspace_uris text`, `source text`, `last_modified_time datetime`, stored like `2026-12-12 03:45:25.601478+00:00` | `.schema` and a `-json` query on a copy of `~/.gemini/antigravity-cli/conversation_summaries.db` | 2026-12-11 |
| Claude Code names a project folder by its path with every character other than a letter or digit turned into `-`: `/Users/me/Library/Application Support/…` is `-Users-me-Library-Application-Support-…` | `ls ~/.claude/projects`: 277 folders, none with another character | 2026-12-11 |
| On macOS, `$TMPDIR` is under `/var/folders`, and git and `pwd -P` report `/private/var/folders` | `mktemp -d`, then `git rev-parse --path-format=absolute --git-common-dir` and `pwd -P` in it | 2026-12-11 |
| `touch -t <CCYYMMDDhhmm.SS>` with `/bin/date -r <epoch>` sets a file's age to the second | a scratch file aged 3630 seconds | 2026-12-11 |
| Bash 3.2's `[ a -nt b ]` compares whole seconds: two files in the same second are not newer | a scratch pair | 2026-12-11 |
| BSD `find -mmin` acts as if it rounds a file's age down, though `man find` says up: files 3601 to 3655 seconds old match `-mmin -61`. So `bin/sessions`' exact cutoff check, not `find`, bounds the `--since` window | probe: files aged 3570 to 3665 seconds against `-mmin -61` and `-mmin -60`, by the group 3 reviewer and again here | 2026-12-11 |
| In a bash 3.2 subshell, `$$` is the parent shell's pid; a waited-for background job's pid fails `kill -0` | a scratch script | 2026-12-11 |
| A script run through a symlinked `bin/` takes the symlink's parent as `ROOT`, and writes `runs/.snap/` there | spike: `bin/sessions` from a scratch root | 2026-12-11 |
| A fake `sleep` that advances a clock file, and a fake `date` that prints it for `+%s`, make `bin/watch --timeout 1` print `timeout` in 0.3 seconds | spike | 2026-12-11 |
| A registry `name` with a newline splits `bin/sessions`' output into two broken rows, because `read_claude` reads `claude_live`'s fields with `jq -r … join("\u001f")` and `read` | reproduced with a scratch `HOME` | 2026-12-11 |
| emce-toolbox's runner (`tests/emce-toolbox.test.sh`) and helpers (`tests/lib.sh`) | read at `cfbd6f7` | 2026-12-11 |

## Left to the builder

- Fixture contents, test names, and helper bodies.
- Helpers that one area uses stay in its file, with a prefix such as `sh_` for
  `show`, as in emce-toolbox.
- A test that finds a bug beyond task 3.2: if the fix is a few lines, fix it as a
  task of its own in that group, with the test as its failing test and a `fix:`
  commit. Otherwise hold the test back, and name the bug and the test in the
  closing report.

## Build outline

**Size:** Medium, 9 tasks in 3 groups.

### Shape

**Units.** All live in `tests/`. A test helper that fails a check prints
`  FAIL: <message>`, marks the test failed, and returns 1.

| Unit | Interface | Home | Task | Used by |
|---|---|---|---|---|
| The runner | `/bin/bash tests/manager.test.sh [--match <text>] [<area>...]`. Sources `tests/test-<area>.sh` for each area named, or every one. Runs each `test_*` function whose name contains `<text>` in its own subshell, with the environment below, its output kept in a log. Prints `PASS <test>`, or `FAIL <test>` then the test's log, then `  (test exited with status <n>)` when non-zero. A test fails when it exits non-zero or an assertion marked it. Ends with `<n> test(s) failed` and exits 1 on any failure, else exits 0. Prints `unknown test area: <area> (no <path>)` or `no tests found` and exits 1 | `tests/manager.test.sh` | 1.1 | all |
| Assertions | `assert_eq <expected> <actual> [<label>]`: equal strings. `assert_contains <text> <part> [<label>]` and `assert_not_contains <text> <part> [<label>]`: substring. `assert_exit <expected> <actual>`: exit codes. `assert_file <path>` and `assert_no_file <path>`: exists, or not, counting symlinks. Each failure message shows the expected and actual values | `tests/lib.sh` | 1.1 | all |
| `path_without <tool>...` | prints a new folder holding a symlink to every executable on `PATH`, the first of each name, except the tools named | `tests/lib.sh` | 1.1 | the runner |
| `fake_command <command> <script>` | writes `$TEST_TMP/fakebin/<command>`, `#!/bin/sh` then `<script>`, makes it executable, and puts that folder first on `PATH` | `tests/lib.sh` | 1.1 | 1.2, 3.1, 3.3 |
| `new_repo [<parent>]` | makes a git repo under `<parent>` (default `$TEST_TMP`) with one commit of `README.md` on `main`, local user name and email, signing off and hooks off, and prints its physical path | `tests/lib.sh` | 1.1 | 3.3, 3.4 |
| `new_manager <dir>` | makes a git repo at `<dir>`, as `new_repo` does, with one commit that holds `bin`, a symlink to the repo's `bin/` | `tests/lib.sh` | 1.1 | the runner |
| `in_scratch` | succeeds when `HOME` and `CLAUDE_CONFIG_DIR` lie under `TEST_TMP`; else fails the test | `tests/lib.sh` | 1.2 | every fake writer |
| `set_age <file> <seconds>` | sets the file's modification time to that many seconds ago, by `/bin/date`, which the fake clock doesn't change | `tests/lib.sh` | 1.2 | 3.1, 3.3, 3.4 |
| Fake Claude Code | `fake_claude_session <sid> <cwd> [<name>] [<status>]`: writes `$CLAUDE_CONFIG_DIR/sessions/<sid>.json` with `sessionId`, `cwd`, `name`, `status` (default `busy`) and `pid` `$TEST_RUNNER_PID`. `fake_claude_log <sid> <cwd>`: prints `$CLAUDE_CONFIG_DIR/projects/<cwd with every character other than a letter or digit as ->/<sid>.jsonl`, and makes its folder; the caller writes the lines. `fake_claude_subagent <log> <agent id> <type> <description> [finished]`: writes `${log%.jsonl}/subagents/agent-<agent id>.jsonl`, one entry, and `agent-<agent id>.meta.json` with `agentType`, `description`, and `finished: true` when asked | `tests/lib.sh` | 1.2 | 3.1, 3.3, 3.4 |
| Fake Antigravity | `fake_agy_row <store> <id> [<column>=<value>...]`: inserts or replaces a row in `$HOME/.gemini/<store>/conversation_summaries.db`, made on first use with the columns above. Unset columns default to empty text, `status` `CASCADE_RUN_STATUS_IDLE`, `0` flags, `workspace_uris` `[]`, and the current time. It calls the real `sqlite3` by its absolute path, so `spy_sqlite3` never records it. `fake_agy_log <store> <id>`: prints the path of `brain/<id>/.system_generated/logs/transcript_full.jsonl` there, and makes its folder | `tests/lib.sh` | 1.2 | 3.1, 3.3, 3.4 |
| `spy_sqlite3` | puts a `sqlite3` first on `PATH` that appends its arguments, one call a line, to `$TEST_TMP/sqlite3.calls`, then runs the real one | `tests/lib.sh` | 1.2 | 3.1, 3.3 |
| The fake clock | `w_clock`: fake `sleep` and `date` through `fake_command`. The clock starts at a fixed epoch in `$TEST_TMP/clock`. `sleep <s>` adds `<s>`. `date +%s`, with exactly that one argument, prints the clock; any other `date`, such as `date -r <file> +%s`, runs `/bin/date`. `w_at_sleep <n> <command>`: the fake `sleep` runs `<command>` with `/bin/sh` during the `<n>`th sleep. `<command>` is plain shell on files the test staged beforehand, such as `mv` or `printf >>`: the test's functions don't exist in that process | `tests/test-watch.sh` | 3.3 | 3.3 |

**Each test's environment,** set and exported by the runner before the test
runs:

- `TEST_TMP`: a fresh folder under the suite's scratch folder, and the working
  directory. The suite's folder is `mktemp -d` under `${TMPDIR:-/tmp}`,
  resolved with `cd … && pwd -P`, and deleted on exit.
- `HOME=$TEST_TMP/home` (made) and `CLAUDE_CONFIG_DIR=$HOME/.claude` (not made:
  a test makes the harness folders it needs).
- `PATH`: `path_without claude agy`.
- `TEST_RUNNER_PID`: the runner's pid, alive all run.
- `CLAUDE_CODE_SESSION_ID` and `ANTIGRAVITY_CONVERSATION_ID` unset.
- `MANAGER=$TEST_TMP/manager`, made by `new_manager`. Tests run scripts only as
  `"$MANAGER/bin/<script>"`.

**Rules.**

| Rule | Owner |
|---|---|
| No test touches the real harness folders or a checkout's `runs/` | the runner's environment; `in_scratch` in every fake writer |
| No test runs the real `claude` or `agy` | the runner's `PATH` |
| No test sleeps; only `watch` tests move time, through the fake clock | `w_clock` |
| A test that needs one file newer than another sets their ages with `set_age`, at least 2 seconds apart | every test that relies on `-nt` or "the newer" |

**Shared data formats.** The fakes write the files the scripts read, in the
shapes the scripts' code reads: the registry, the logs and subagent files, and
the database. `watch.state` is shared by `watch` and `keep`: `keep` tests make it
by running `bin/watch`, never by hand, so a change to its format fails them.

**Time, input and outside services.** Time: the fake clock for `watch`; for
`sessions`, the real clock with 30-second margins; `set_age` for file ages.
Input: fixture files that the fakes write under the scratch `HOME`, and scratch
git repositories from `new_repo`. Outside services: `claude` is off `PATH`, and a
test of the `claude agents --json` path puts a fake `claude` there with
`fake_command`. `git` and `sqlite3` are real, on scratch data.

**Breaks.** Each task that adds tests records, in
`docs/build/2026-12-11-test-suite-breaks/<area>.md`, one line a test: the test,
the break in `bin/` that made it fail, and `FAIL seen`.

### Groups

| Group | Task | Files |
|---|---|---|
| 1 | 1.1 The runner, the assertions and repo helpers, and each test's environment | `tests/manager.test.sh`, `tests/lib.sh` |
| 1 | 1.2 `in_scratch`, `set_age`, the fake harnesses, `spy_sqlite3`, and a test that each fake writer refuses a `HOME` outside `TEST_TMP` | `tests/lib.sh`, `tests/test-helpers.sh`, `docs/build/2026-12-11-test-suite-breaks/helpers.md` |
| 2 | 2.1 `README.md`: the checks as a table, and `tests/` in the files table | `README.md` |
| 2 | 2.2 Tests for `bin/show` | `tests/test-show.sh`, `docs/build/2026-12-11-test-suite-breaks/show.md` |
| 2 | 2.3 Tests for `bin/digest` | `tests/test-digest.sh`, `docs/build/2026-12-11-test-suite-breaks/digest.md` |
| 3 | 3.1 Tests for `bin/sessions` | `tests/test-sessions.sh`, `docs/build/2026-12-11-test-suite-breaks/sessions.md` |
| 3 | 3.2 Fix: a newline in a Claude session's registry fields keeps its row whole | `bin/sessions` |
| 3 | 3.3 Tests for `bin/watch` | `tests/test-watch.sh`, `docs/build/2026-12-11-test-suite-breaks/watch.md` |
| 3 | 3.4 Tests for `bin/keep` | `tests/test-keep.sh`, `docs/build/2026-12-11-test-suite-breaks/keep.md` |

Groups 2 and 3 each need only group 1. Task 3.1's newline test fails until 3.2.

**Task 1.2's test.** For each fake writer, with `HOME` and `CLAUDE_CONFIG_DIR`
set to a folder under the suite's scratch folder but outside `TEST_TMP`: the
writer fails, and writes nothing there.

**Task 2.1's table** replaces the two code blocks under "Checks", keeping both
commands:

| To | Run |
|---|---|
| Check every script's syntax | `for f in bin/*; do bash -n "$f"; done` |
| Lint every script | `shellcheck -x bin/*` |
| Run the tests | `/bin/bash tests/manager.test.sh` |
| Run one area, such as `sessions` | `/bin/bash tests/manager.test.sh sessions` |
| Run the tests whose names contain some text | `/bin/bash tests/manager.test.sh --match <text>` |

**What each area's tests cover.** Each row is one behavior and the fault it
catches. A test may cover several rows.

`bin/show` (2.2):

| Behavior | Fault caught |
|---|---|
| Prints the entries at single positions and at ranges, as `[<n>] <head>` with an indented body, for a Claude entry and an Antigravity step | wrong entries, or a format the other reads wrongly |
| A line that isn't JSON prints as `not an entry this reads` | a bad line stops the output |
| Default caps: a field over 2000 characters and an entry over 10000 are cut, each marked `… <n> more characters …`; the output stops before an entry that would pass 10000 bytes, with `… <n> more entries, from [<n>]`; the first entry always prints | a cap lost or moved |
| `--brief`: fields cut at 200 characters and entries at 800; a range with a large entry in it prints every entry, where the default stops at it | `--brief` not applied to one of the caps |
| `--full`: nothing cut, and no stop | a cap left on |
| `--brief --full`, a repeated flag, an unknown flag and a bad position each print `fail usage: show <log> <position>... [--brief | --full]` on stderr and exit 1 | conflicting flags accepted |
| A position past the end fails with `no position <n>: the log has <m> entries`; a range's end past it is cut to the end; a half-written last line is not a position | reading past the log, or a half line |

`bin/digest` (2.3):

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

`bin/sessions` (3.1, and 3.2's fix):

| Behavior | Fault caught |
|---|---|
| The header and every row have 10 tab-separated columns | a column lost or added |
| `--title` matches a session's title, ignoring case, and a child's title, on the top session's line | case or children ignored |
| `--folder` as a path matches the folder or below it, not a longer name; as text, it ignores case; with `--title`, both must match | the two filters not combined |
| `--since 1`: an ended session's log 30 seconds outside the window is left out, one 2 minutes inside is listed as `ended`; without `--since`, none is | the window widened or narrowed |
| `<id>.orphaned-<time>.jsonl`, newer than `<id>.jsonl`, is neither listed nor taken as the log; one log in two project folders is listed once, from the newer | a set-aside or duplicate log listed |
| A title with a tab or a newline, from the registry's `name`, a log's `custom-title`, and the database, prints as one 10-column row (the registry's newline fails until 3.2) | a broken row |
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

Task 3.2 makes the registry-newline test pass: `read_claude` must read each
field of `claude_live`'s output whole, with newlines in any field turned into
spaces, as `record` already does for other fields. It changes nothing else.

`bin/watch` (3.3), with the fake clock:

| Behavior | Fault caught |
|---|---|
| First watch of a run: exits at once, with `new` for each target and its status (`ended` for a session with only a log), and a digest of each log from position 0; saves `watch.state`; appends the report to `wakes.md` | the first report delayed or partial |
| Each event kind, against the state a first watch saved: `status`, `ended` (registry file removed), `compacted`, `child`, `child-done` (finished, and `stopped` for an interrupted subagent), an Antigravity status change and a new child row, `ledger` (with the new lines under `== ledger`), `finished`, `docs`, `checkpoint`, `worktree`, `gone`, and `joined` for a session in a worktree and for an id in an `outside-*.json` | an event kind lost |
| Misses nothing between watches: a change made while no watch runs is reported at the next watch's first poll | state not compared at start |
| Urgent events end the watch at the first poll; others wait for `--batch` minutes and are reported together, summed over the batch (a change made by `w_at_sleep` mid-batch adds to it); with no event, `timeout` after `--timeout` minutes | batching or timeout broken |
| `agy-cli:<id>` is the same target as `agy:<id>` | a target watched twice |
| Writes nothing in a watched repository at a path with a space: `.git/index`'s time and `git status --porcelain --ignored` are unchanged by a watch | the manager disturbs a build |
| Evidence: changed `.toolbox/<name>/` files are copied to `evidence/<worktree>/<name>/`, and are there after the worktree is gone; an earlier build's folder in the main checkout, older than the first lead's start, is not copied | evidence lost or polluted |
| One watch per run: a lock held by a live process prints `fail already watching: process <pid> holds <lock>` and exits 1; a dead holder's lock is taken over | two watches on one run |
| The printed report stops at 120 lines or 10000 bytes, with `… <n> of <m> lines more in <run>/wakes.md`; `wakes.md` gets it all | output over the limit |
| A run folder outside `runs/`, and usage errors, fail and exit 1 | bad input accepted |
| `sqlite3` never opens a live database, and `runs/.snap/` is empty afterwards | a live database opened, or copies left |

`bin/keep` (3.4), after a real `bin/watch`:

| Behavior | Fault caught |
|---|---|
| Copies each log the watch saw, a Claude lead, its subagent and an Antigravity conversation, gzipped, to `evidence/logs/<key, : and / as ->.jsonl.gz`, printing `kept <path>`; a tree target has none | a log not kept, or a wrong name |
| A copy newer than its log is skipped; a log changed since is copied again (ages set with `set_age`) | copies redone, or stale |
| A log that is gone prints `fail cannot copy <log>`, keeps the others, leaves no `.tmp`, and exits 1 | one failure stops the rest, or is swallowed |
| No watch state, a run folder outside `runs/`, and usage errors fail and exit 1 | bad input accepted |

### Marked risks

- **1.1 and 1.2: data loss.** A fake writer that ran with the owner's `HOME`
  would write fake sessions into the real `~/.claude` or `~/.gemini`. The
  runner's environment and `in_scratch` guard against it.

### How each requirement is checked

| Requirement | Check | By |
|---|---|---|
| One command runs every test and exits non-zero on a failure | Run it: all `PASS`, exit 0. Break one test's expected value: `FAIL <that test>`, exit 1; restore it | agent run, in 1.1 with a throwaway area file, and again at the end |
| One area, and tests by name | `/bin/bash tests/manager.test.sh show` and `--match title` run only those; an unknown area exits 1 | agent run |
| No test touches the real harness or `runs/` | 1.2's test, for each writer's guard. After a full run: `grep -rl 'mt-'` finds nothing in `~/.claude/sessions`; `find ~/.claude ~/.gemini -name 'mt-*'` finds nothing; queries on copies of both `conversation_summaries.db` find no `conversation_id like 'mt-%'`; the `runs/` of the checkout the suite ran from is unchanged | test, and agent run at the end |
| Every behavior in the tables above | its test | test |
| Each test was seen to fail | Break the code the test guards, run it with `--match`, see `FAIL`, then `git checkout -- bin/<script>`; record it as in "Breaks". 3.1's newline test fails on the code before 3.2 | agent run, per task |
| The tests run on bash 3.2 | the command names `/bin/bash` | agent run |
| `README.md` names the commands | read it | review |

**Finished** means the full run passes on this Mac in under 60 seconds, every
test has its recorded break, the leak check finds nothing, and `README.md` has
the table.

### Exact values

- Commands: `/bin/bash tests/manager.test.sh`, `… <area>`, `… --match <text>`.
- Area files: `tests/test-helpers.sh`, `test-sessions.sh`, `test-show.sh`,
  `test-digest.sh`, `test-watch.sh`, `test-keep.sh`.
- `show`: fields 2000 and entries 10000 characters, output 10000 bytes;
  `--brief` 200 and 800; `--full` none.
- `digest`: 150 lines, 25 items a section, 200-character excerpts, gaps over 10
  minutes, a 2000-line lookback, the format warning at 200 entries.
- `watch`: polls every 60 seconds, batches 10 minutes and times out after 30 by
  default, prints at most 120 lines or 10000 bytes.
- `sessions --since` counts hours; fixtures sit 30 seconds or more from an edge.
- Files that must differ in age differ by 2 seconds or more.
- The suite runs in under 60 seconds, and no test sleeps.

### Inputs most likely to break it

| Input | Test |
|---|---|
| A path with a space | the watched repository in 3.3's write check |
| A Claude project folder whose name starts with `-` | every fake Claude log, named as Claude Code names it |
| `/var/folders` against `/private/var/folders` | the runner resolves its folder with `pwd -P`; 3.1's manager-checkout test and 3.3's `joined` and lock tests compare paths |
| Two files written in the same second | `set_age`, in 3.1's newer-log test and 3.4's skip test |
| This session's own `CLAUDE_CODE_SESSION_ID` leaking into a test | the runner unsets it; 3.1's `warn` test sets it on purpose |
| The real `claude` on `PATH` | the runner's `PATH`; 3.1's fake `claude` test |
| A slow run near the `--since` edge | 30-second margins |
| A watch that would sleep for real | every 3.3 test uses `w_clock`; the suite's time limit |
