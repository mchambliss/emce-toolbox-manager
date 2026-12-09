# emce-toolbox manager

A companion to the emce-toolbox plugin, for
[Claude Code](https://github.com/mchambliss/emce-toolbox-claude) and
[Antigravity](https://github.com/mchambliss/emce-toolbox-agy). It watches sessions
that build with the plugin and gives evidence-based feedback on how the plugin is
doing. When you agree what to change, it writes a prompt for a session that tunes
the plugin.

It is not a plugin, and is never installed. Builds never see it: it reads their
logs, commits and ledgers, and writes nothing outside this folder.

## Start it

Open a new session in this folder, in either harness, and send:

```text
Read <path to this folder>/SKILL.md
```

It lists the running sessions and asks which to watch. It speaks at milestones,
such as a finished build, and whenever you ask.

The first time, it asks where your clones of the plugin's repos are. It saves the
answer in `local.md`, which git ignores.

## What each harness needs

| Harness | Needs |
|---|---|
| Claude Code | Auto mode, or approve its first reads of `~/.gemini` and your projects |
| Antigravity CLI | Nothing more, unless its terminal sandbox is on: `--sandbox`, `--mode=auto`, `enableTerminalSandbox` or `"agentMode": "auto"` |
| Antigravity desktop app, or a sandboxed CLI | Read access to the folders below. The sandbox is on by default in the desktop app, and hides any path it doesn't mount |

Open this folder as the workspace. The sandbox hides other folders unless a
`read_file(<absolute path>)` rule mounts them. `<home>` below is the absolute path of
your home folder:

```text
read_file(<home>/.claude)
read_file(<home>/.gemini)
read_file(<a folder that holds the projects you watch>)
```

Add the last rule once for each folder that holds a project you watch.

- **CLI:** add them under `permissions.allow` in
  `~/.gemini/antigravity-cli/settings.json`, or with `/permissions`.
- **Desktop app:** Antigravity's docs show no settings page for these rules. When it
  asks to read one of these folders, edit the path in the prompt card to the whole
  folder before you allow it. This setup is not yet checked in the desktop app.

All of it needs `bash`, `git`, `jq` and `sqlite3`.

## Files

| Path | Holds |
|---|---|
| `SKILL.md` | What the manager session does |
| `bin/sessions` | Lists sessions in both harnesses |
| `bin/watch` | Waits for events in a build, then reports what's new |
| `bin/digest` | Summarizes one session's log |
| `bin/lib.sh` | Code that `bin/sessions` and `bin/watch` share |
| `local.md` | Your clones of the plugin's repos. Git ignores it |
| `runs/` | Notes, one folder per run, and `history.md` across runs. Git ignores it |

## Checks

The scripts must run on macOS bash 3.2. Before a change, run:

```bash
for f in bin/*; do bash -n "$f"; done
```

```bash
shellcheck -x bin/*
```

## License

The manager is under the MIT license, in `LICENSE`.
