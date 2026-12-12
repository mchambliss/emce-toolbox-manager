# emce-toolbox manager

A companion to the [emce-toolbox](https://github.com/mchambliss/emce-toolbox) plugin,
version 0.7.1 or later, for Claude Code and Antigravity. It watches sessions that
build with the plugin and gives evidence-based feedback on how the plugin is doing.
When you agree what to change, it writes a prompt for a session that tunes the plugin.

It is not a plugin, and is never installed. Builds never see it: it reads their
logs, commits and ledgers, and writes nothing outside this folder.

## Start it

Open a new session in this folder, in either harness, and send:

```text
Read <path to this folder>/SKILL.md
```

It lists the running sessions and asks which to watch. It speaks at milestones,
such as a finished build, and whenever you ask. It stops watching on its own once
every build is finished and merged.

The first time, it asks where your clone of the plugin's repo is. It saves the answer
in `local.md`, which git ignores.

## What each harness needs

| Harness | Needs |
|---|---|
| Claude Code | Auto mode, or approve its first reads of `~/.gemini` and your projects |
| Antigravity desktop app, or the CLI in `auto` mode | Read access to the folders below. Both run commands in a terminal sandbox that hides any path it doesn't mount. `auto` is the CLI's default mode since 1.5.7 |
| Antigravity CLI in another mode | Nothing more, unless `--sandbox` or `enableTerminalSandbox` turns its sandbox on |

Open this folder as the workspace. The sandbox hides other folders unless a
`read_file(<absolute path>)` rule mounts them. `<home>` below is the absolute path of
your home folder:

```text
read_file(<home>/.claude)
read_file(<home>/.gemini)
read_file(<a folder that holds the projects you watch>)
```

Add the last rule once for each folder that holds a project you watch, or your clone
of the plugin's repo.

- **CLI:** add them under `permissions.allow` in
  `~/.gemini/antigravity-cli/settings.json`, or with `/permissions`.
- **Desktop app:** Antigravity's docs show no settings page for these rules. When it
  asks to read one of these folders, edit the path in the prompt card to the whole
  folder before you allow it. This setup is not yet checked in the desktop app.

All of it needs `bash`, `git`, `jq` and `sqlite3`. When the `claude` command is on
your PATH, it lists Claude Code sessions with `claude agents --json`. Otherwise it
reads Claude Code's session files. If you set `CLAUDE_CONFIG_DIR`, it reads that
folder instead of `~/.claude`, so mount that folder in the rules above.

## Files

| Path | Holds |
|---|---|
| `SKILL.md` | What the manager session does |
| `bin/sessions` | Lists sessions in both harnesses |
| `bin/watch` | Waits for events in a build, then reports what's new |
| `bin/digest` | Summarizes one session's log |
| `bin/show` | Prints a log's entries at the positions `digest` names |
| `bin/keep` | Copies a run's logs into the run folder, before the harness deletes them |
| `bin/lib.sh` | Code the scripts share |
| `tests/` | The tests: a runner, shared helpers, and one file per script |
| `local.md` | Where your clone of the plugin's repo is. Git ignores it |
| `runs/` | Notes, one folder per run, and `history.md` across runs. Git ignores it |

## Checks

The scripts must run on macOS bash 3.2. Before a change, run the checks:

| To | Run |
|---|---|
| Check every script's syntax | `for f in bin/*; do bash -n "$f"; done` |
| Lint every script | `shellcheck -x bin/*` |
| Run the tests | `/bin/bash tests/manager.test.sh` |
| Run one area, such as `sessions` | `/bin/bash tests/manager.test.sh sessions` |
| Run the tests whose names contain some text | `/bin/bash tests/manager.test.sh --match <text>` |

## License

The manager is under the MIT license, in `LICENSE`.
