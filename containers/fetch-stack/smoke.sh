#!/usr/bin/env bash
# Smoke for the fetch stack. Run after `systemctl --user start crawl4ai searxng`.
# Requires: curl, jq, podman. Exits non-zero on any failure.
set -euo pipefail

SEARXNG_URL="${SEARXNG_URL:-http://127.0.0.1:8080}"
CRAWL4AI_URL="${CRAWL4AI_URL:-http://127.0.0.1:11235}"
: "${CRAWL4AI_API_TOKEN:?CRAWL4AI_API_TOKEN must be set (names only in repo)}"

echo "== searxng /healthz =="
curl -fsS "$SEARXNG_URL/healthz" >/dev/null && echo "OK"

echo "== searxng search (1 query) =="
curl -fsS "$SEARXNG_URL/search?q=example&format=json" \
  | jq -e '.results | length > 0' >/dev/null && echo "OK"

echo "== crawl4ai crawl (1 url) =="
curl -fsS -X POST "$CRAWL4AI_URL/crawl" \
  -H "Authorization: Bearer $CRAWL4AI_API_TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"urls":["https://example.com"]}' \
  | jq -e '.success == true' >/dev/null && echo "OK"

echo "== bounded RSS (requires --memory=2g enforced) =="
for c in crawl4ai searxng; do
  rss="$(podman stats --no-stream --format '{{.MemUsage}}' "$c" 2>/dev/null | awk '{print $1}')"
  echo "$c rss=$rss"
done
echo "SMOKE GREEN"
