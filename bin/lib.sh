# shellcheck shell=bash
# lib.sh: shared by the scripts in bin/. Sourcing it runs nothing. Callers set
# ROOT to this repo first.

CLAUDE_HOME=${CLAUDE_CONFIG_DIR:-$HOME/.claude}

mtime_iso() {
  date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ 2> /dev/null || printf '%s' -
}

mtime_epoch() {
  date -r "$1" +%s 2> /dev/null || printf '0'
}

# log_start <log>: when the log's first entry with a time was written, or "-".
log_start() {
  local at=""
  [ -f "$1" ] && at=$(head -n 100 "$1" 2> /dev/null | jq -R -n -r 'first(inputs | fromjson? | objects
    | (.timestamp // .created_at) | strings | sub("\\.[0-9]+Z$"; "Z") | select(test("^[0-9-]+T[0-9:]+Z$")))' 2> /dev/null)
  printf '%s\n' "${at:--}"
}

# self_dir: the main checkout of this repo, whose sessions are the manager's own.
self_dir() {
  local common
  common=$(git --no-optional-locks -C "$ROOT" rev-parse --path-format=absolute --git-common-dir 2> /dev/null)
  case "$common" in
    */.git) printf '%s\n' "${common%/.git}" ;;
    *) printf '%s\n' "$ROOT" ;;
  esac
}

# run_dir <path>: the run folder's full path, when it lies under runs/.
run_dir() {
  local run=$1
  case "$run" in /*) ;; *) run="$ROOT/$run" ;; esac
  case "$run" in
    *..*) return 1 ;;
    "$ROOT"/runs/?*) printf '%s\n' "$run" ;;
    *) return 1 ;;
  esac
}

# prune_snaps: deletes copies left in runs/.snap/ by a script that was killed
# before its exit trap ran.
prune_snaps() {
  local d pid
  for d in "$ROOT"/runs/.snap/*/; do
    [ -d "$d" ] || continue
    pid=$(basename "$d")
    case "$pid" in '' | *[!0-9]*) continue ;; esac
    kill -0 "$pid" 2> /dev/null || rm -rf "$d"
  done
  rmdir "$ROOT/runs/.snap/tmp" 2> /dev/null
  return 0
}

# claude_log <session id>: the newest copy of the session's log. A session that
# enters a worktree moves its log, and a stale copy can stay behind.
claude_log() {
  local best="" f
  for f in "$CLAUDE_HOME"/projects/*/"$1".jsonl; do
    [ -f "$f" ] || continue
    if [ -z "$best" ] || [ "$f" -nt "$best" ]; then best=$f; fi
  done
  printf '%s\n' "$best"
}

# claude_child_status <meta file> <log>: a subagent's status: finished, stopped or
# busy. Claude Code never marks one that was interrupted as finished.
claude_child_status() {
  if [ "$(jq -r '.finished // false' "$1" 2> /dev/null)" = true ]; then
    printf 'finished\n'
  elif tail -n 1 "$2" 2> /dev/null | jq -e '.type == "user" and (.message.content
      | if type == "array" then .[0].text? // "" else . end
      | strings | startswith("[Request interrupted by user"))' > /dev/null 2>&1; then
    printf 'stopped\n'
  else
    printf 'busy\n'
  fi
}

# claude_live: one JSON object per running Claude Code session, with sid, cwd,
# name and status (busy, idle or waiting). It asks `claude agents --json`, the
# documented list. Without the claude command it reads the session registry,
# and when the command fails it says so on stderr first.
claude_live() {
  local out f pid
  if command -v claude > /dev/null 2>&1; then
    if out=$(claude agents --json < /dev/null 2> /dev/null) \
      && printf '%s' "$out" | jq -e 'type == "array"' > /dev/null 2>&1; then
      printf '%s' "$out" | jq -c '.[] | select((.sessionId // "") != "" and .pid != null)
        | {sid: .sessionId, cwd: (.cwd // ""), name: (.name // ""), status: (.status // "busy")}'
      return 0
    fi
    printf 'warn claude agents --json failed: read %s/sessions instead\n' "$CLAUDE_HOME" >&2
  fi
  for f in "$CLAUDE_HOME"/sessions/*.json; do
    [ -f "$f" ] || continue
    pid=$(jq -r '.pid // "" | tostring' "$f" 2> /dev/null)
    case "$pid" in '' | *[!0-9]*) continue ;; esac
    kill -0 "$pid" 2> /dev/null || continue
    jq -c 'select((.sessionId // "") != "")
      | {sid: .sessionId, cwd: (.cwd // ""), name: (.name // ""), status: (.status // "busy")}' "$f" 2> /dev/null
  done
}

AGY_QUERY="select conversation_id as id, title, agent_name as role, parent_conversation_id as parent,
  status, not_fully_idle as nfi, killed, workspace_uris as ws, source, last_modified_time as lm
  from conversation_summaries"

# agy_rows <snap folder>: a JSON array of Antigravity conversations, read from
# copies of both databases. Each has harness, id, parent, role, status (busy,
# idle or killed), folder, title, log and lm (an epoch, or null). The CLI's
# database never sets source, so a row is labeled by the database it came from,
# and the desktop database's copies of CLI rows are left out. Prints
# "fail <reason>" on stderr for a database it can't read. Returns 0 when it read
# one, 1 when there is none, and 2 when none could be read.
agy_rows() {
  local snap=$1 store harness base dir out all="" found=no read=no attempt
  for store in antigravity antigravity-cli; do
    base="$HOME/.gemini/$store"
    [ -f "$base/conversation_summaries.db" ] || continue
    found=yes
    harness=agy
    [ "$store" = antigravity ] || harness=agy-cli
    dir="$snap/$store"
    out=""
    for attempt in 1 2; do
      rm -rf "$dir"
      mkdir -p "$dir" || break
      cp "$base/conversation_summaries.db" "$dir/" 2> /dev/null || continue
      if [ -f "$base/conversation_summaries.db-wal" ]; then
        cp "$base/conversation_summaries.db-wal" "$dir/" 2> /dev/null || continue
      fi
      if out=$(sqlite3 -json "$dir/conversation_summaries.db" "$AGY_QUERY" 2> /dev/null); then
        out=${out:-[]}
        break
      fi
      out=""
      : "$attempt"
    done
    rm -rf "$dir"
    if [ -z "$out" ]; then
      printf 'fail cannot read %s\n' "$base/conversation_summaries.db" >&2
      continue
    fi
    read=yes
    all+=$(printf '%s' "$out" | jq -c --arg harness "$harness" --arg base "$base" '
      def hex: ascii_downcase | explode | map(if . >= 97 then . - 87 else . - 48 end) | .[0] * 16 + .[1];
      def decode: gsub("%(?<h>[0-9A-Fa-f]{2})"; [.h | hex] | implode);
      map(select($harness == "agy-cli" or .source != "CORTEX_TRAJECTORY_SOURCE_CLI")
        | {harness: $harness, id,
           parent: (if (.parent // "") == "" then "-" else .parent end),
           role: (if (.role // "") == "" then "-" else .role end),
           status: (if (.killed | tostring) == "1" then "killed"
             elif .status == "CASCADE_RUN_STATUS_RUNNING" or (.nfi | tostring) == "1" then "busy"
             else "idle" end),
           folder: ((.ws // "[]") | (try fromjson catch []) | (.[0] // "-") | sub("^file://"; "") | decode),
           title: ((.title // "") | gsub("[\t\n\r]"; " ")),
           log: "\($base)/brain/\(.id)/.system_generated/logs/transcript_full.jsonl",
           lm: ((.lm // "") | if startswith("0001") then null
             else (sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | sub(" "; "T") | try fromdateiso8601 catch null) end)})')
  done
  if [ "$read" = yes ]; then
    printf '%s' "$all" | jq -cs 'add // []'
    return 0
  fi
  printf '[]\n'
  [ "$found" = yes ] && return 2
  return 1
}

# agy_log <log>: the full log, or the short one when only it exists.
agy_log() {
  if [ -f "$1" ]; then
    printf '%s\n' "$1"
  elif [ -f "${1%_full.jsonl}.jsonl" ]; then
    printf '%s\n' "${1%_full.jsonl}.jsonl"
  else
    printf '%s\n' -
  fi
}

# plugin_scripts: the names of the plugin's scripts, joined with "|", from every
# installed copy of the plugin, or the names known when none is found.
plugin_scripts() {
  local f names=""
  for f in "$CLAUDE_HOME"/plugins/cache/*/emce-toolbox/*/bin/* "$HOME"/.gemini/config/plugins/emce-toolbox/bin/*; do
    [ -f "$f" ] && [ -x "$f" ] || continue
    case "$(basename "$f")" in *[!A-Za-z0-9_-]*) continue ;; esac
    names+="$(basename "$f")"$'\n'
  done
  names=$(printf '%s' "$names" | sort -u | paste -sd '|' -)
  printf '%s\n' "${names:-agy-review|build-status|claude-review|review-check|review-prep}"
}
