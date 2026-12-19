#!/usr/bin/env bash
# Holds the Python, Ruby and TypeScript senders to one behavior, against capture.py. Needs python3, ruby, node and jq.
cd "$(dirname "$0")" || exit 1
unset TINYEVAL_CALLS TINYEVAL_CALLS_URL TINYEVAL_CALLS_KEY
tmp=$(mktemp -d)
python3 capture.py "$tmp/seen" "$tmp/port" &
server=$!
trap 'kill $server 2>/dev/null; wait $server 2>/dev/null; rm -rf "$tmp"' EXIT
for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
url="http://127.0.0.1:$(cat "$tmp/port")"
fails=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

# Node before 23.6 strips types only with the flag.
strip=''
node --experimental-strip-types --no-warnings -e 1 2>/dev/null && strip=--experimental-strip-types
# Each records one call and waits for its post, then posts to $url/denied and prints what it raised.
py() {
  python3 -c 'import sys, tinyeval_record as t
th = t.record("support-chat", input="héllo\n\"quoted\"", output="Hi", cost=None)
th and th.join(10)
try: t.post(sys.argv[1] + "/denied", None, {})
except Exception as e: print("raised", e)' "$url"
}
rb() {
  ruby -I. -rtinyeval_record -e 'th = Tinyeval.record("support-chat", input: "héllo\n\"quoted\"", output: "Hi", cost: nil)
th&.join(10)
begin; Tinyeval.post("#{ARGV[0]}/denied", nil, {}); rescue => e; puts "raised #{e.message}"; end' "$url"
}
ts() {
  # shellcheck disable=SC2086 # $strip is a flag or nothing
  node $strip --no-warnings --input-type=module -e 'import { record, post } from "./tinyeval_record.ts";
await record({ call: "support-chat", input: "héllo\n\"quoted\"", output: "Hi", cost: undefined });
try { await post(process.argv[1] + "/denied", undefined, {}); } catch (e) { console.log("raised " + e.message); }' "$url"
}

want='{"call":"support-chat","input":"héllo\n\"quoted\"","output":"Hi"}'
calls() { jq -c 'select(.path == "/calls")' "$tmp/seen"; }
for lang in py rb ts; do
  : >"$tmp/seen"
  out=$(TINYEVAL_CALLS_URL="$url/calls" TINYEVAL_CALLS_KEY=k1 $lang 2>&1)
  ok "$lang: posts the call, without empty fields" '[ "$(calls | jq -c ".body == $want")" = true ]'
  ok "$lang: with the key, JSON and its own User-Agent" '[ "$(calls | jq -r "[.auth, .type, (.ua | startswith(\"tinyeval-record/\"))] | join(\" \")")" = "Bearer k1 application/json true" ]'
  ok "$lang: post raises with the status and body" '[[ $out == *"raised 401: no key"* ]]'

  : >"$tmp/seen"
  TINYEVAL_CALLS="$tmp/calls.$lang" TINYEVAL_CALLS_URL="$url/calls" $lang >/dev/null 2>&1
  ok "$lang: in an eval run, writes the file and posts nothing" '[ -z "$(calls)" ] && [ "$(jq -c ". == $want" "$tmp/calls.$lang")" = true ] && [ "$(wc -l <"$tmp/calls.$lang" | tr -d " ")" = 1 ]'

  : >"$tmp/seen"
  $lang >/dev/null 2>&1
  ok "$lang: with neither set, does nothing" '[ -z "$(calls)" ]'

  out=$(TINYEVAL_CALLS_URL=http://127.0.0.1:9/calls $lang 2>&1); code=$?
  ok "$lang: an unreachable URL is logged, not raised" '[ $code -eq 0 ] && [[ $out == *"tinyeval: couldn'"'"'t send the call support-chat"* ]]'
done

[ $fails -eq 0 ] && echo "all tests passed" || { echo "$fails failed"; exit 1; }
