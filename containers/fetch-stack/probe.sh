#!/usr/bin/env bash
# probe.sh — daily per-engine presence snapshot for the fetch stack (T4 feed).
# Same query set every run; appends one JSON line per (query, engine) to the log.
# Empty results are DATA (presence miss), not failure: exit 0 if SearXNG answered
# at least once, 1 only when the stack itself is unreachable.
#
# Cron (daily, main checkout — log path fixed via PROBE_LOG if you want another):
#   30 6 * * * /home/aner/workspaces/homelab/containers/fetch-stack/probe.sh >/dev/null 2>&1
#
# Log default: ${XDG_STATE_HOME:-$HOME/.local/state}/fetch-stack/engine-probe.log
# Read it back: jq -s 'group_by(.engine) | map({engine: .[0].engine, runs: length, hits: map(select(.results > 0)) | length})' "$log"
set -euo pipefail

SEARXNG_URL="${SEARXNG_URL:-http://127.0.0.1:8080}"
LOG="${PROBE_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/fetch-stack/engine-probe.log}"
QUERIES=("Cilium Gateway API" "SearXNG settings.yml" "Podman release notes")
ENGINES=(duckduckgo mojeek wikipedia wikidata brave bing google)

mkdir -p "$(dirname "$LOG")"
any_ok=0

for q in "${QUERIES[@]}"; do
  for e in "${ENGINES[@]}"; do
    s=$(date +%s%N)
    out="$(curl -fsS -m 20 -G "$SEARXNG_URL/search" \
      --data-urlencode "q=$q" --data-urlencode "format=json" \
      --data-urlencode "engines=$e" 2>/dev/null)" || {
      e2=$(date +%s%N)
      printf '{"ts":"%s","query":%s,"engine":"%s","exit":1,"results":-1,"latency_ms":%d}\n' \
        "$(date -u +%FT%TZ)" "$(jq -n --arg q "$q" '$q')" "$e" $(( (e2 - s) / 1000000 )) >>"$LOG"
      continue
    }
    e2=$(date +%s%N)
    n="$(printf '%s' "$out" | jq -r '.results | length' 2>/dev/null || printf 'ERR')"
    any_ok=1
    printf '{"ts":"%s","query":%s,"engine":"%s","exit":0,"results":%s,"latency_ms":%d}\n' \
      "$(date -u +%FT%TZ)" "$(jq -n --arg q "$q" '$q')" "$e" "$n" $(( (e2 - s) / 1000000 )) >>"$LOG"
  done
done

echo "probe done: ${#QUERIES[@]} queries x ${#ENGINES[@]} engines -> $LOG (any_ok=$any_ok)"
[ "$any_ok" -eq 1 ]
