# Breaks: digest

Each break was made in a private copy of `tests/` and `bin/`, never in the working tree's `bin/`, and the copy's runner was run with `--match <text>`, where the text is a part of the test's name. Only the named test failed; where the text also matched a test in another area file, that test passed.

| Test | Break in `bin/digest` | Result |
|---|---|---|
| `test_digest_claude_log_every_section` | `unique_by(.id)` taken off the assistant messages (a repeated message id counted twice); then the gap threshold `> 600` made `> 6000`; then `compact_boundary` renamed; then `kind == "peer"` renamed; then the `queued_command` attachment test renamed | FAIL seen, each |
| `test_digest_antigravity_log_every_section` | `CHECKPOINT` dropped from the billed steps; then the non-zero exit test `!= "0"` made `!= "9"`; then `ERROR_MESSAGE` renamed in the api errors; then `CHECKPOINT` renamed in the compactions | FAIL seen, each |
| `test_digest_resumes_from_its_position_and_pairs_a_result_with_an_earlier_call` | the `calls_before` read skipped; then `[ "$from" -eq "$end" ]` made `-gt`; then `CALLS` made a pattern that matches nothing (orphan warning appears) | FAIL seen, each |
| `test_digest_caps_a_section_at_25_items_unless_all` | `CAP=25` made `30`; then `--all` left the cap on | FAIL seen, each |
| `test_digest_ends_output_over_150_lines_with_a_count_then_the_position_unless_all` | `LIMIT=150` made `200`; then `--all` left the limit on; then the `… <n> more` count off by one | FAIL seen, each |
| `test_digest_leaves_a_half_written_last_line_for_the_next_call` | `wc -l` replaced by `awk 'END{print NR}'`, which counts a last line with no newline | FAIL seen |
| `test_digest_to_stops_early_and_from_past_the_end_reads_from_the_start` | `end=$to` made `end=$total`; then the `--from` past-the-end test moved 100 lines out | FAIL seen, each |
| `test_digest_warns_when_the_format_may_have_changed` | the `$bad > 0` threshold made `> 5`; then `>= 200` made `>= 201`; then the orphan threshold made `> 5` | FAIL seen, each |
| `test_digest_refuses_bad_arguments_and_an_unreadable_log` | the `--from` number check taken out; then the `--to must not be before --from` check; then the `cannot read` check; then unknown flags skipped instead of refused | FAIL seen, each |
