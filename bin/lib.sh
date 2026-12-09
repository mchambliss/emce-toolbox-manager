# shellcheck shell=bash
# lib.sh: shared by bin/sessions and bin/watch. Sourcing it runs nothing.

mtime_iso() {
  date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ 2> /dev/null || printf '%s' -
}

mtime_epoch() {
  date -r "$1" +%s 2> /dev/null || printf '0'
}

# claude_log <session id>: the newest copy of the session's log. A session that
# enters a worktree moves its log, and a stale copy can stay behind.
claude_log() {
  local best="" f
  for f in "$HOME"/.claude/projects/*/"$1".jsonl; do
    [ -f "$f" ] || continue
    if [ -z "$best" ] || [ "$f" -nt "$best" ]; then best=$f; fi
  done
  printf '%s\n' "$best"
}

# claude_live: one JSON object per running Claude Code session, with sid, cwd,
# name, status and host.
claude_live() {
  local f fields pid sid cwd name status reg host start
  for f in "$HOME"/.claude/sessions/*.json; do
    [ -f "$f" ] || continue
    fields=$(jq -r '[.pid, .sessionId, .cwd, .name, .status, .procStart, .hostSessionId] | map(. // "" | tostring | gsub("[\t\n\r]"; " ")) | join("\u001f")' "$f" 2> /dev/null) || continue
    IFS=$'\x1f' read -r pid sid cwd name status reg host <<< "$fields"
    case "$pid" in '' | *[!0-9]*) continue ;; esac
    kill -0 "$pid" 2> /dev/null || continue
    # A reused process id has a different start time. ps prints it like procStart, in UTC.
    start=$(TZ=UTC ps -p "$pid" -o lstart= 2> /dev/null | tr -s ' ' | sed 's/^ //; s/ $//')
    reg=$(printf '%s' "$reg" | tr -s ' ')
    [ -z "$reg" ] || [ "$start" = "$reg" ] || continue
    jq -nc --arg sid "$sid" --arg cwd "$cwd" --arg name "$name" --arg status "${status:-busy}" \
      --arg host "${host:--}" '$ARGS.named'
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
