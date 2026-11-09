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

usage() {
  echo "usage: fetch.sh search \"query\" | fetch.sh scrape URL" >&2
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

cmd_search() {
  local query="$1"
  local key="search:$query" cached body n out
  if cached="$(cache_get "$key")"; then
    printf '%s\n' "$cached"
    return 0
  fi
  if ! body="$(curl -fsS --max-time "$FETCH_TIMEOUT" --get \
      --data-urlencode "q=$query" --data-urlencode "format=json" \
      "$SEARXNG_URL/search" 2>/dev/null)"; then
    exhausted
  fi
  n="$(printf '%s' "$body" | jq -r '.results | length' 2>/dev/null || printf '0')"
  if [ "$n" -eq 0 ]; then
    exhausted
  fi
  out="$(printf '%s' "$body" | jq -c '{query, results: [.results[] | {title, url, content}]}')"
  cache_put "$key" "$out"
  printf '%s\n' "$out"
}

cmd_scrape() {
  local url="$1"
  local key="scrape:$url" cached payload body md out
  if cached="$(cache_get "$key")"; then
    printf '%s\n' "$cached"
    return 0
  fi
  payload="$(jq -n --arg u "$url" '{url: $u, formats: ["markdown"]}')"
  if ! body="$(curl -fsS --max-time "$FETCH_TIMEOUT" -X POST \
      -H 'Content-Type: application/json' -d "$payload" \
      "$CRW_URL/v1/scrape" 2>/dev/null)"; then
    exhausted
  fi
  md="$(printf '%s' "$body" | jq -r '.data.markdown // empty' 2>/dev/null)"
  if [ -z "$md" ]; then
    exhausted
  fi
  out="$(printf '%s' "$body" | jq -c '{url: $url, markdown: .data.markdown}' --arg url "$url")"
  cache_put "$key" "$out"
  printf '%s\n' "$out"
}

[ $# -ge 1 ] || usage
case "$1" in
  search) [ $# -eq 2 ] || usage; cmd_search "$2" ;;
  scrape) [ $# -eq 2 ] || usage; cmd_scrape "$2" ;;
  *) usage ;;
esac
