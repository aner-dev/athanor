#!/usr/bin/env bash
# Smoke for the fetch stack. Run after starting crw (port 3001) and searxng (port 8080).
# :3000 is reserved on the workstation (forgejo port-forward); CRW listens on :3001.
# Requires: curl, jq, podman (rootful or rootless). Exits non-zero on any failure.
set -euo pipefail

SEARXNG_URL="${SEARXNG_URL:-http://127.0.0.1:8080}"
CRW_URL="${CRW_URL:-http://127.0.0.1:3001}"

echo "== searxng /healthz =="
curl -fsS "$SEARXNG_URL/healthz" >/dev/null && echo "OK"

echo "== searxng search (1 query) =="
curl -fsS "$SEARXNG_URL/search?q=example&format=json" \
  | jq -e '.results | length > 0' >/dev/null && echo "OK"

echo "== crw scrape (1 url) =="
curl -fsS -X POST "$CRW_URL/v1/scrape" \
  -H 'Content-Type: application/json' \
  -d '{"url":"https://example.com","formats":["markdown"]}' \
  | jq -e '.data.markdown | length > 0' >/dev/null && echo "OK"

echo "== bounded RSS (best-effort; rootless cgroup delegation absent, see TIL 2026-11-06) =="
# Default: local rootless stats. Point PODMAN_ROOTFUL at a rootful socket only
# when one is actually serving (this host: podman-rootful-k3d is stopped).
PODMAN_STATS=(podman)
if [ -n "${PODMAN_ROOTFUL:-}" ]; then
  PODMAN_STATS=(podman --url "$PODMAN_ROOTFUL")
fi
for c in crw searxng; do
  rss="$("${PODMAN_STATS[@]}" stats --no-stream --format '{{.MemUsage}}' "$c" 2>/dev/null | awk '{print $1}')" || rss="n/a"
  echo "$c rss=${rss:-n/a (no stats socket)}"
done
echo "SMOKE GREEN"
