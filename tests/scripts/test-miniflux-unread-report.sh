#!/usr/bin/env bash
# tests/scripts/test-miniflux-unread-report.sh — fixtures-only suite for
# scripts/miniflux-unread-report.sh. Stub curl serves fixed JSON; no network,
# no real token and no Miniflux mutation are involved.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
SCRIPT="$ROOT/scripts/miniflux-unread-report.sh"
BASE='http://fixture.invalid'
TOKEN='FAKE-unread-report-token-DO-NOT-PRINT-7c2a'
FEED_SECRET='FEED-URL-SECRET-DO-NOT-PRINT-9f31'
FEED_PASSWORD='FEED-PASSWORD-DO-NOT-PRINT-b4d2'

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok: %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }

[[ -f $SCRIPT ]] || die "missing script: ${SCRIPT#"$ROOT"/}"
for tool in jq rg; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is required"
done

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
export FIXTURE="$TMP"
export BASE
export EXPECTED_TOKEN="$TOKEN"
export CURL_LOG="$TMP/curl.log"
export ARGV_LOG="$TMP/curl.argv"
export ERR="$TMP/stderr"
export CATEGORIES="$TMP/categories.json"
export FEEDS="$TMP/feeds.json"
: >"$CURL_LOG"
: >"$ARGV_LOG"
: >"$ERR"

cat >"$CATEGORIES" <<'JSON'
[
  {"id":1,"title":"Politics / Diplomacy","hide_globally":false},
  {"id":2,"title":"Anime / Manga","hide_globally":true},
  {"id":3,"title":"Macro & Central Banks","hide_globally":false},
  {"id":4,"title":"Empty Category","hide_globally":false}
]
JSON

cat >"$FEEDS" <<JSON
[
  {"id":11,"user_id":2,"category_id":1,"title":"Council on Foreign Relations","feed_url":"https://fixture.invalid/cfr?token=$FEED_SECRET","password":"$FEED_PASSWORD","unread":600},
  {"id":12,"user_id":2,"category_id":1,"title":"Peterson Institute (PIIE)","feed_url":"https://fixture.invalid/piie","unread":400},
  {"id":21,"user_id":2,"category_id":2,"title":"Manga Updates","feed_url":"https://fixture.invalid/manga","unread":300},
  {"id":31,"user_id":2,"category_id":3,"title":"Federal Reserve — Press","feed_url":"https://fixture.invalid/fed","unread":200}
]
JSON

cat >"$TMP/bin/curl" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
token_ok=0
method=''
url=''
header_file=''
printf '%s\n' "$*" >>"$ARGV_LOG"
while (($#)); do
  case $1 in
    -sS|-s|-f|-fsS) shift ;;
    --config)
      shift
      [[ ${1-} == - ]] || exit 47
      shift || true
      while IFS= read -r line; do
        if [[ $line == 'header = "X-Auth-Token: '* && $line == *'"' ]]; then
          got=${line#header = \"X-Auth-Token: }
          got=${got%\"}
          [[ $got == "$EXPECTED_TOKEN" ]] || exit 49
          token_ok=1
        fi
      done
      ;;
    -X) method=$2; shift 2 ;;
    -D) header_file=$2; shift 2 ;;
    -w) shift 2 ;;
    http://*|https://*) url=$1; shift ;;
    *) shift ;;
  esac
done
((token_ok == 1)) || exit 49
[[ $method == GET ]] || exit 48
path=${url#"$BASE"}
printf '%s\t%s\n' "$method" "$path" >>"$CURL_LOG"
case "$path" in
  /v1/categories) body=$(<"$CATEGORIES") ;;
  /v1/feeds) body=$(<"$FEEDS") ;;
  '/v1/entries?status=unread&limit=1')
    if [[ ${FAIL_PATH-} == entries ]]; then
      printf 'HTTP/1.1 500 Internal Server Error\n\n' >"$header_file"
      printf '%s\n%s\n' "$EXPECTED_TOKEN" 500
      exit 0
    fi
    printf 'HTTP/1.1 200 OK\nX-Total-Count: %s\n\n' "${HEADER_TOTAL:-1500}" >"$header_file"
    body='[{"id":99,"status":"unread"}]'
    ;;
  *) printf 'unexpected path %s\n' "$path" >&2; exit 48 ;;
esac
printf '%s\n%s\n' "$body" 200
STUB
chmod +x "$TMP/bin/curl"
export PATH="$TMP/bin:$PATH"

ARGS=(--report)
XTRACE=0
run() {
  set +e
  local -a runner=(bash)
  [[ $XTRACE == 1 ]] && runner+=(-x)
  OUT=$(env "$@" "${runner[@]}" "$SCRIPT" "${ARGS[@]}" 2>"$ERR")
  RC=$?
  set -e
}

EXPECTED_REPORT=$(cat <<'EOF'
total_unread=1500
category id=1 title="Politics / Diplomacy" feeds=2 unread=1000
category id=2 title="Anime / Manga" feeds=1 unread=300
category id=3 title="Macro & Central Banks" feeds=1 unread=200
category id=4 title="Empty Category" feeds=0 unread=0
feed id=11 category_id=1 title="Council on Foreign Relations" unread=600
feed id=12 category_id=1 title="Peterson Institute (PIIE)" unread=400
feed id=21 category_id=2 title="Manga Updates" unread=300
feed id=31 category_id=3 title="Federal Reserve — Press" unread=200
window_days=30
entries_per_day=50
triage_budget_per_day=55
EOF
)

# --- exact report ------------------------------------------------------------
run MINIFLUX_API_KEY="$TOKEN" MINIFLUX_URL="$BASE"
if ((RC == 0)) && [[ $OUT == "$EXPECTED_REPORT" ]]; then
  ok 'report prints exact total, category/feed rows and backlog arithmetic'
else
  bad "exact report: rc=$RC out=$OUT err=$(<"$ERR")"
fi

calls=$(cut -f1,2 "$CURL_LOG" | paste -sd, -)
expected_calls=$'GET\t/v1/categories,GET\t/v1/feeds,GET\t/v1/entries?status=unread&limit=1'
if [[ $calls == "$expected_calls" ]]; then
  ok 'only the three authorized GET endpoints are requested'
else
  bad "endpoint calls: $calls"
fi
if ! rg -q $'^(POST|PUT|PATCH|DELETE)\t' "$CURL_LOG"; then
  ok 'no write endpoint is called'
else
  bad 'write endpoint called'
fi

if ! rg -Fq "$TOKEN" <<<"$OUT" && ! rg -Fq "$TOKEN" "$ERR" &&
   ! rg -Fq "$TOKEN" "$ARGV_LOG" && ! rg -Fq "$TOKEN" "$CURL_LOG" &&
   ! rg -Fq "$FEED_SECRET" <<<"$OUT" && ! rg -Fq "$FEED_PASSWORD" <<<"$OUT"; then
  ok 'token, feed URL secret and feed password never appear in stdout/stderr/curl argv'
else
  bad 'secret material leaked'
fi

# --- configurable window ------------------------------------------------------
ARGS=(--report --days 7)
: >"$ERR"
run MINIFLUX_API_KEY="$TOKEN" MINIFLUX_URL="$BASE"
if ((RC == 0)) && [[ $OUT == *'window_days=7'* ]] &&
   [[ $OUT == *'entries_per_day=215'* ]] &&
   [[ $OUT == *'triage_budget_per_day=236'* ]]; then
  ok '--days 7 recalculates the 10%-headroom budget from the same backlog'
else
  bad "days arithmetic: rc=$RC out=$OUT err=$(<"$ERR")"
fi

for bad_days in 0 abc 3651; do
  ARGS=(--report --days "$bad_days")
  : >"$ERR"
  run MINIFLUX_API_KEY="$TOKEN" MINIFLUX_URL="$BASE"
  if ((RC != 0)) && [[ $(<"$ERR") == *'--days must be'* ]]; then
    :
  else
    bad "invalid --days $bad_days: rc=$RC err=$(<"$ERR")"
  fi
done
ok 'invalid --days values are rejected before any API call'

# --- guards -------------------------------------------------------------------
: >"$CURL_LOG"
ARGS=(--report)
run MINIFLUX_API_KEY= MINIFLUX_URL="$BASE"
if ((RC != 0)) && [[ $(<"$ERR") == *'MINIFLUX_API_KEY is required'* ]] && [[ ! -s $CURL_LOG ]]; then
  ok 'missing key fails before any API call'
else
  bad "missing key guard: rc=$RC err=$(<"$ERR")"
fi

ARGS=(--help)
: >"$ERR"
run
if ((RC == 0)) && [[ $OUT == *'--report'* ]] && [[ $OUT == *'--check'* ]] &&
   [[ $OUT == *'--days'* ]]; then
  ok '--help documents report, check and days without requiring a key'
else
  bad "help: rc=$RC out=$OUT"
fi

ARGS=(--report)
XTRACE=1
: >"$ERR"
: >"$ARGV_LOG"
run MINIFLUX_API_KEY="$TOKEN" MINIFLUX_URL="$BASE"
XTRACE=0
if ((RC == 0)) && ! rg -Fq "$TOKEN" "$ERR" && ! rg -Fq "$TOKEN" "$ARGV_LOG"; then
  ok 'token stays absent from stderr and curl argv under bash -x'
else
  bad 'token leaked under xtrace'
fi

# --- API error and consistency ------------------------------------------------
ARGS=(--report)
: >"$ERR"
run MINIFLUX_API_KEY="$TOKEN" MINIFLUX_URL="$BASE" FAIL_PATH=entries
if ((RC != 0)) && [[ $(<"$ERR") == *'API error: GET /v1/entries?status=unread&limit=1 -> HTTP 500'* ]] &&
   [[ -z $OUT ]] && ! rg -Fq "$TOKEN" "$ERR"; then
  ok 'HTTP error reports status only and never echoes the response body'
else
  bad "API error: rc=$RC out=$OUT err=$(<"$ERR")"
fi

ARGS=(--check)
: >"$ERR"
run MINIFLUX_API_KEY="$TOKEN" MINIFLUX_URL="$BASE"
if ((RC == 0)) && [[ $OUT == "$EXPECTED_REPORT"$'\nconsistency=ok' ]]; then
  ok '--check adds a passing feed-sum consistency line'
else
  bad "check ok: rc=$RC out=$OUT err=$(<"$ERR")"
fi

ARGS=(--check)
: >"$ERR"
run MINIFLUX_API_KEY="$TOKEN" MINIFLUX_URL="$BASE" HEADER_TOTAL=1400
if ((RC == 1)) && [[ $OUT == *'total_unread=1400'* ]] &&
   [[ $OUT == *'consistency=mismatch'* ]]; then
  ok '--check exits 1 when the header total disagrees with feed unread counts'
else
  bad "check mismatch: rc=$RC out=$OUT err=$(<"$ERR")"
fi

printf 'RESULT: %s passed, %s failed\n' "$PASS" "$FAIL"
if ((FAIL > 0)); then exit 1; fi
