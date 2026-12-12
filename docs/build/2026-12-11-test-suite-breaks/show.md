# Breaks: show

Each break was made in a private copy of `tests/` and `bin/`, never in the working tree's `bin/`, and the copy's runner was run with `--match <test>`. Only the named test failed, except where noted.

| Test | Break in `bin/show` | Result |
|---|---|---|
| `test_show_prints_single_positions_and_ranges_for_both_formats` | awk range test `NR >= first[i]` made `NR > first[i]` | FAIL seen |
| `test_show_marks_a_line_that_is_not_json_and_prints_the_rest` | the text `not an entry this reads` changed | FAIL seen |
| `test_show_default_cuts_a_long_field_and_a_long_entry` | `FIELD=2000` made `3000`; then separately `ENTRY=10000` made `20000` | FAIL seen, both |
| `test_show_default_leaves_a_field_of_1900_whole` | `FIELD=2000` made `1000` | FAIL seen |
| `test_show_default_stops_before_the_entry_that_passes_10000_bytes` | `LIMIT=10000` made `20000` | FAIL seen |
| `test_show_prints_the_first_entry_even_when_it_alone_passes_the_limit` | `.count == 0 or` taken out of the `open` test | FAIL seen |
| `test_show_brief_cuts_fields_at_200_and_entries_at_800` | `--brief` set `FIELD=2000`; then separately `ENTRY=8000` | FAIL seen, both |
| `test_show_brief_prints_every_entry_of_a_range_the_default_stops_in` | `--brief` set the default `FIELD=2000 ENTRY=10000` | FAIL seen |
| `test_show_full_cuts_and_stops_nothing` | `--full` left `LIMIT=10000`; then `ENTRY=10000`; then `FIELD=2000` | FAIL seen, each |
| `test_show_refuses_conflicting_repeated_and_unknown_flags_and_bad_positions` | the `[ -z "$caps" ] \|\| usage` check taken out | FAIL seen |
| `test_show_fails_on_a_position_past_the_end_and_cuts_a_range_to_it` | the `no position` check taken out | FAIL seen |
| `test_show_does_not_count_a_half_written_last_line_as_a_position` | `wc -l` replaced by `awk 'END{print NR}'`, which counts a last line with no newline; the `1-5` run now also fails with that break, and with `show` made to exit 1 | FAIL seen |
| `test_show_fails_on_a_log_it_cannot_read` | the `cannot read` check taken out | FAIL seen |
