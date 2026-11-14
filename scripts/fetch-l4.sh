#!/usr/bin/env bash
# fetch-l4.sh — Track A observability gateway (skeleton).
# Todo L4 (Exa/Tavily/OpenRouter rerank) pasa por acá para ser medido.
# Hoy: solo logging + budget guard, sin llamadas reales (skeleton).
# Secrets: solo nombres (EXA_API_KEY, TAVILY_API_KEY, OPENROUTER_API_KEY). Nunca valores.
# Uso: fetch-l4.sh log --provider exa --model auto --queries 1 --credits 7 --latency-ms 450 --exit 0
set -euo pipefail

STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
WATCH_LOG="${FETCH_L4_LOG:-$STATE_HOME/fetch-stack/l4-calls.log}"

usage() { echo "usage: fetch-l4.sh log --provider P --model M --queries N --credits C --latency-ms MS --exit E | fetch-l4.sh [--help] [--dry-run]" >&2; }

log_call() { # $1=provider $2=model $3=queries $4=credits $5=latency_ms $6=exit
  mkdir -p "$(dirname "$WATCH_LOG")" 2>/dev/null || true
  printf '{"ts":"%s","provider":%s,"model":%s,"queries":%s,"credits":%s,"latency_ms":%s,"exit":%s}\n' \
    "$(date -u +%FT%TZ)" "$(jq -n --arg p "$1" '$p')" "$(jq -n --arg m "$2" '$m')" \
    "$3" "$4" "$5" "$6" >>"$WATCH_LOG" 2>/dev/null || true
}

for a in "$@"; do case "$a" in --help|-h) usage; exit 0;; --dry-run) echo "fetch-l4 dry-run: log=$WATCH_LOG (sin red, sin secretos)"; exit 0;; esac; done

[ "${1:-}" = "log" ] || { usage; exit 2; }
shift
PROVIDER="" MODEL="" QUERIES=0 CREDITS=0 MS=0 EXIT=0
while [ $# -gt 0 ]; do case "$1" in --provider) PROVIDER="$2"; shift 2;; --model) MODEL="$2"; shift 2;; --queries) QUERIES="$2"; shift 2;; --credits) CREDITS="$2"; shift 2;; --latency-ms) MS="$2"; shift 2;; --exit) EXIT="$2"; shift 2;; *) usage; exit 2;; esac; done
[ -n "$PROVIDER" ] || { usage; exit 2; }
log_call "$PROVIDER" "$MODEL" "$QUERIES" "$CREDITS" "$MS" "$EXIT"
echo "fetch-l4 logged: provider=$PROVIDER model=$MODEL queries=$QUERIES credits=$CREDITS latency_ms=$MS exit=$EXIT"
