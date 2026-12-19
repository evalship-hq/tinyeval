# -c grades the calls in test/fixtures/calls.jsonl with the each_call lines; a normal run grades only the test case.
ask() { : >"${ASKED:-/dev/null}"; echo "asked"; }

test_case "a normal run's test case" "hi"
  contains "asked"

each_call support-chat
  not_contains "refund approved"
  judge "Says the 30-day limit"

each_call classify
  equals "refund"

each_call unicode
  equals "$(printf 'café 😀 "q" a\\b\nnext')"
