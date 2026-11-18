#!/usr/bin/env bash
# fintech-watch.sh — watcher diario Takenos/Wallbit (Track A de odd/tasks/fintech-observability.md).
# Usa scripts/fetch.sh (L0/L2/L3, budget-zero). Nunca llama L4 pagado.
# Secrets: solo nombres (NTFY_URL, WALLBIT_API_KEY). Nunca imprime valores.
# Cron ejemplo: 30 7 * * * /home/aner/workspaces/homelab/scripts/fintech-watch.sh --cron >/dev/null 2>&1
set -euo pipefail

SEARXNG_URL="${SEARXNG_URL:-http://127.0.0.1:8080}"
CRW_URL="${CRW_URL:-http://127.0.0.1:3001}"
CACHE_DIR="${FINTECH_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fintech-watch}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
WATCH_LOG="${FINTECH_LOG:-$STATE_HOME/fintech-watch/calls.log}"
DRY_RUN=0
CRON=0

URLS=(
  "https://takenos.com/inversiones"
  "https://help.takenos.com/en/articles/14462953-que-son-los-paquetes"
  "https://help.takenos.com/en/articles/18302229-que-es-el-paquete-chips-para-ia"
  "https://developer.wallbit.io/docs"
  "https://help.wallbit.io/es/articles/13706842-api-publica-wallbit-for-agents"
)

usage() { echo "usage: fintech-watch.sh [--cron] [--dry-run] [--help]" >&2; }

log_call() { # $1=url $2=layer $3=results $4=latency_ms $5=exit
  mkdir -p "$(dirname "$WATCH_LOG")" 2>/dev/null || true
  printf '{"ts":"%s","url":%s,"layer":"%s","results":%s,"latency_ms":%s,"exit":%s}\n' \
    "$(date -u +%FT%TZ)" "$(jq -n --arg u "$1" '$u')" "$2" "$3" "$4" "$5" >>"$WATCH_LOG" 2>/dev/null || true
}

notify() { # $1=msg — requiere NTFY_URL, sino exit 2 (contrato watcher-author)
  if [ -z "${NTFY_URL:-}" ]; then
    echo "NTFY_URL unset; sink externo requerido (athanor-services)" >&2
    exit 2
  fi
  curl -fsS --max-time 15 -d "$1" "$NTFY_URL" >/dev/null
}

for a in "$@"; do case "$a" in --cron) CRON=1;; --dry-run) DRY_RUN=1;; --help|-h) usage; exit 0;; *) usage; exit 2;; esac; done
[ "$CRON" -eq 1 ] && exec >/dev/null 2>&1

FETCH_SH="$(dirname "$0")/fetch.sh"
if [ "$DRY_RUN" -eq 1 ]; then
  echo "fintech-watch dry-run: ${#URLS[@]} urls, cache=$CACHE_DIR log=$WATCH_LOG"
  [ -x "$FETCH_SH" ] || { echo "fetch.sh no ejecutable en $FETCH_SH" >&2; exit 1; }
  exit 0
fi

mkdir -p "$CACHE_DIR"
changed=0
for u in "${URLS[@]}"; do
  t0=$(date +%s%N)
  key="$(printf '%s' "scrape:$u" | sha256sum | awk '{print $1}')"
  f="$CACHE_DIR/$key"
  if ! body="$("$FETCH_SH" scrape "$u" 2>/dev/null)"; then
    ms=$(( ($(date +%s%N) - t0) / 1000000 ))
    log_call "$u" "L2-miss" 0 "$ms" 1
    continue # 403/timeout = dato, no fatal de cron
  fi
  ms=$(( ($(date +%s%N) - t0) / 1000000 ))
  n="$(printf '%s' "$body" | jq -r '.markdown | length' 2>/dev/null || printf '0')"
  log_call "$u" "L2" "$n" "$ms" 0
  if [ -f "$f" ] && ! cmp -s <(printf '%s' "$body") "$f"; then changed=$((changed+1)); fi
  printf '%s' "$body" > "$f"
done

if [ "$changed" -gt 0 ]; then
  notify "fintech-watch: $changed urls cambiaron (takenos/wallbit). Revisar $WATCH_LOG"
fi
echo "fintech-watch done: ${#URLS[@]} urls, changed=$changed"
