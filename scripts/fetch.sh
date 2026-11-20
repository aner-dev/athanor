#!/usr/bin/env bash
# fetch.sh — one-command local-first web fetching (fetch-strategy L0/L2/L3).
#   fetch.sh search "query"   -> SearXNG JSON envelope on stdout
#   fetch.sh scrape URL       -> CRW JSON envelope on stdout
# Paid path: none. Budget-zero is enforced here, not just in doctrine.
set -euo pipefail

SEARXNG_URL="${SEARXNG_URL:-http://127.0.0.1:8080}"
CRW_URL="${CRW_URL:-http://127.0.0.1:3001}"
FETCH_TIMEOUT="${FETCH_TIMEOUT:-30}"
CACHE_DIR="${FETCH_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fetch-stack}"
TTL=86400
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
FETCH_LOG="${FETCH_LOG:-$STATE_HOME/fetch-stack/calls.log}"

ms_since() {
  echo $(( ($(date +%s%N) - $1) / 1000000 ))
}

log_call() { # $1=cmd $2=arg $3=layer $4=results $5=latency_ms $6=exit — never fails the call
  local dir
  dir="$(dirname "$FETCH_LOG")"
  mkdir -p "$dir" 2>/dev/null || return 0
  printf '{"ts":"%s","cmd":%s,"arg":%s,"layer":"%s","results":%s,"latency_ms":%s,"exit":%s}\n' \
    "$(date -u +%FT%TZ)" "$(jq -n --arg c "$1" '$c')" "$(jq -n --arg a "$2" '$a')" \
    "$3" "$4" "$5" "$6" >>"$FETCH_LOG" 2>/dev/null || true
}

usage() {
  echo "usage: fetch.sh search \"query\" | fetch.sh search --content \"query\" | fetch.sh scrape URL" >&2
  exit 2
}

cache_key() {
  printf '%s' "$1" | sha256sum | awk '{print $1}'
}

cache_get() {
  local f
  f="$CACHE_DIR/$(cache_key "$1")"
  if [ -f "$f" ] && [ $(( $(date +%s) - $(stat -c %Y "$f") )) -lt "$TTL" ]; then
    cat "$f"
    return 0
  fi
  return 1
}

cache_put() {
  mkdir -p "$CACHE_DIR"
  printf '%s' "$2" > "$CACHE_DIR/$(cache_key "$1")"
}

exhausted() {
  echo "all local layers exhausted; paid path requires explicit budget (see fetch-strategy skill)" >&2
  exit 1
}

# URL normalization for deduplication, in jq: two URLs that normalize equal are
# the same page. `docs.cilium.io/en/stable/...` and `docs.cilium.io/en/v1.12/...`
# are the same document, and handing a caller four versions of it is noise, not
# coverage. Implemented in jq (not sed/awk) so markdown containing tabs or newlines
# can never corrupt the record boundaries.
JQ_DEDUPE='
def normurl:
  ((. // "") | tostring) as $raw
  | ($raw | ascii_downcase) as $u
  | ($u | sub("^https?://"; "") | sub("^www\\."; "") | sub("[?#].*$"; "") | sub("/+$"; "")) as $n
  | ($n | capture("^(?<h>[^/]+)(?<p>/.*)?$") // {h: $n, p: ""}) as $m
  | ($m.h + (($m.p // "") | gsub("/(en|es|de|fr|it|pt|ja|zh|ru)/(stable|latest|dev|master|main|v[0-9]+(\\.[0-9x]+)*)/"; "/") | gsub("/v[0-9]+(\\.[0-9x]+)*/"; "/") | sub("/+$"; "")));
def dedupe_by_url:
  reduce .[] as $r ([];
    if any(.[]; .__k == ($r.url | normurl)) then . else . + [$r + {__k: ($r.url | normurl)}] end)
  | map(del(.__k));
'

cmd_search() {
  local query="$1"
  local key="search:$query" cached body n out t0
  t0=$(date +%s%N)
  if cached="$(cache_get "$key")"; then
    n="$(printf '%s' "$cached" | jq -r '.results | length' 2>/dev/null || printf '0')"
    printf '%s\n' "$cached"
    log_call "search" "$query" "L0" "$n" "$(ms_since "$t0")" 0
    return 0
  fi
  if ! body="$(curl -fsS --max-time "$FETCH_TIMEOUT" --get \
      --data-urlencode "q=$query" --data-urlencode "format=json" \
      "$SEARXNG_URL/search" 2>/dev/null)"; then
    log_call "search" "$query" "L3" 0 "$(ms_since "$t0")" 1
    exhausted
  fi
  n="$(printf '%s' "$body" | jq -r '.results | length' 2>/dev/null || printf '0')"
  if [ "$n" -eq 0 ]; then
    log_call "search" "$query" "L3" 0 "$(ms_since "$t0")" 1
    exhausted
  fi
  # Host-less URLs are not results: `http:///go/v1/<blob>` has an empty host and
  # cannot be opened. Some engines (measured: brave, intermittent) answer with
  # relative redirect paths that SearXNG does not resolve. Drop them fail-closed
  # rather than handing the caller links it cannot use; the stderr line records
  # how many were dropped, and the JSON shape is unchanged.
  out="$(printf '%s' "$body" | jq -c "$JQ_DEDUPE"'
    {query, results: ([.results[] | select(((.url // "") | test("^https?://[^/]"))) | {title, url, content}] | dedupe_by_url)}')"
  local m
  m="$(printf '%s' "$out" | jq -r '.results | length' 2>/dev/null || printf '0')"
  if [ "$m" -eq 0 ]; then
    log_call "search" "$query" "L3" 0 "$(ms_since "$t0")" 1
    exhausted
  fi
  if [ "$m" -lt "$n" ]; then
    echo "fetch: dropped $((n - m)) result(s) with no host (empty-host redirects, e.g. brave /go/v1)" >&2
  fi
  cache_put "$key" "$out"
  printf '%s\n' "$out"
  log_call "search" "$query" "L3" "$m" "$(ms_since "$t0")" 0
}

# Search + extraction in one call (CRW /v1/search with scrapeOptions). Returns the
# SAME envelope as `search`, plus `content` per result. Falls back to the link-only
# path when CRW has no search backend configured or is unreachable, so a container
# that lost its CRW_SEARCH__SEARXNG_URL degrades instead of failing.
cmd_search_content() {
  local query="$1"
  local key="searchc:$query" cached body t0 md_chars limit
  md_chars="${FETCH_CONTENT_CHARS:-4000}"
  limit="${FETCH_CONTENT_LIMIT:-5}"
  t0=$(date +%s%N)
  if cached="$(cache_get "$key")"; then
    printf '%s\n' "$cached"
    log_call "search-content" "$query" "L3" "$(printf '%s' "$cached" | jq -r '.results | length')" "$(ms_since "$t0")" 0
    return 0
  fi
  if ! body="$(curl -fsS --max-time "$FETCH_TIMEOUT" -X POST \
      -H 'Content-Type: application/json' \
      -d "$(jq -nc --arg q "$query" --argjson l "$limit" \
            '{query: $q, limit: $l, scrapeOptions: {formats: ["markdown"]}}')" \
      "$CRW_URL/v1/search" 2>/dev/null)"; then
    cmd_search "$query" # CRW unreachable: degrade to links, never fail
    return
  fi
  if ! printf '%s' "$body" | jq -e '.success == true' >/dev/null 2>&1; then
    cmd_search "$query" # CRW has no search backend: same graceful degradation
    return
  fi
  out="$(printf '%s' "$body" | jq -c --arg q "$query" --argjson max "$md_chars" "$JQ_DEDUPE"'
    {query: $q, results: ([.data.results[]? | select(((.url // "") | test("^https?://[^/]"))) | {title: (.title // ""), url: (.url // ""), content: (((.markdown // .description // "") | tostring)[:$max])}] | dedupe_by_url)}')"
  if [ "$(printf '%s' "$out" | jq -r '.results | length')" -eq 0 ]; then
    log_call "search-content" "$query" "L3" 0 "$(ms_since "$t0")" 1
    exhausted
  fi
  cache_put "$key" "$out"
  printf '%s\n' "$out"
  log_call "search-content" "$query" "L3" "$(printf '%s' "$out" | jq -r '.results | length')" "$(ms_since "$t0")" 0
}

cmd_scrape() {
  local url="$1"
  local key="scrape:$url" cached payload body md out t0
  t0=$(date +%s%N)
  if cached="$(cache_get "$key")"; then
    md="$(printf '%s' "$cached" | jq -r '.markdown | length' 2>/dev/null || printf '0')"
    printf '%s\n' "$cached"
    log_call "scrape" "$url" "L0" "$md" "$(ms_since "$t0")" 0
    return 0
  fi
  payload="$(jq -n --arg u "$url" '{url: $u, formats: ["markdown"]}')"
  if ! body="$(curl -fsS --max-time "$FETCH_TIMEOUT" -X POST \
      -H 'Content-Type: application/json' -d "$payload" \
      "$CRW_URL/v1/scrape" 2>/dev/null)"; then
    log_call "scrape" "$url" "L2" 0 "$(ms_since "$t0")" 1
    exhausted
  fi
  md="$(printf '%s' "$body" | jq -r '.data.markdown // empty' 2>/dev/null)"
  if [ -z "$md" ]; then
    log_call "scrape" "$url" "L2" 0 "$(ms_since "$t0")" 1
    exhausted
  fi
  out="$(printf '%s' "$body" | jq -c '{url: $url, markdown: .data.markdown}' --arg url "$url")"
  cache_put "$key" "$out"
  printf '%s\n' "$out"
  log_call "scrape" "$url" "L2" "${#md}" "$(ms_since "$t0")" 0
}

[ $# -ge 1 ] || usage
case "$1" in
  search)
    case "${2:-}" in
      --content) [ $# -eq 3 ] || usage; cmd_search_content "$3" ;;
      *) [ $# -eq 2 ] || usage; cmd_search "$2" ;;
    esac ;;
  scrape) [ $# -eq 2 ] || usage; cmd_scrape "$2" ;;
  *) usage ;;
esac
