#!/usr/bin/env bash
# fetch-l4.sh — Track A observability gateway + aggregator (fetch-stack L4).
# Todo L4 (Exa/Tavily/OpenRouter rerank) pasa por acá para ser medido.
# Subcomandos:
#   log    — registra una llamada L4 (JSONL, sink del gateway)
#   report — agrega los JSONL del stack: conteos por provider/model/layer/exit
#            y p50/p99 de latency_ms (jq+sort, sin red, sin dependencias nuevas)
# Fuentes del report (ausentes = se saltean sin error; sin datos = "no data"):
#   $FETCH_L4_LOG     (default $XDG_STATE_HOME/fetch-stack/l4-calls.log)
#   $FINTECH_LOG      (default $XDG_STATE_HOME/fintech-watch/calls.log)
#   $FETCH_LOG        (default $XDG_STATE_HOME/fetch-stack/calls.log)
# Secrets: solo nombres (EXA_API_KEY, TAVILY_API_KEY, OPENROUTER_API_KEY). Nunca valores.
# Uso: fetch-l4.sh log --provider exa --model auto --queries 1 --credits 7 --latency-ms 450 --exit 0
#      fetch-l4.sh report
set -euo pipefail

STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
WATCH_LOG="${FETCH_L4_LOG:-$STATE_HOME/fetch-stack/l4-calls.log}"
FINTECH_LOG="${FINTECH_LOG:-$STATE_HOME/fintech-watch/calls.log}"
FETCH_LOG="${FETCH_LOG:-$STATE_HOME/fetch-stack/calls.log}"

usage() { echo "usage: fetch-l4.sh log --provider P --model M --queries N --credits C --latency-ms MS --exit E | fetch-l4.sh report | fetch-l4.sh [--help] [--dry-run]" >&2; }

log_call() { # $1=provider $2=model $3=queries $4=credits $5=latency_ms $6=exit
  mkdir -p "$(dirname "$WATCH_LOG")" 2>/dev/null || true
  printf '{"ts":"%s","provider":%s,"model":%s,"queries":%s,"credits":%s,"latency_ms":%s,"exit":%s}\n' \
    "$(date -u +%FT%TZ)" "$(jq -n --arg p "$1" '$p')" "$(jq -n --arg m "$2" '$m')" \
    "$3" "$4" "$5" "$6" >>"$WATCH_LOG" 2>/dev/null || true
}

# report: agrega los JSONL del stack. Sólo lee archivos locales; si un registro no
# trae provider/model/layer (fintech-watch y fetch-stack no los emiten) se agrupa
# por lo que sí trae. Percentiles nearest-rank sobre latency_ms numéricos.
report() {
  local f
  for f in "$WATCH_LOG" "$FINTECH_LOG" "$FETCH_LOG"; do
    if [ -r "$f" ] && [ -s "$f" ]; then
      :
    else
      echo "fetch-l4 report: source $f ausente o vacío (salteado)" >&2
    fi
  done
  {
    for f in "$WATCH_LOG" "$FINTECH_LOG" "$FETCH_LOG"; do
      [ -r "$f" ] && [ -s "$f" ] || continue
      jq -c --arg src "$f" 'if type == "object" then . + {_source: $src} else empty end' "$f" 2>/dev/null || true
    done
  } | jq -r -s '
    def pctl($p):
      (map(select((.latency_ms | type) == "number") | .latency_ms) | sort) as $s
      | ($s | length) as $n
      | if $n == 0 then "na"
        else (($n * $p / 100) | ceil) as $k
          | $s[(if $k < 1 then 0 else $k - 1 end) | (if . > ($n - 1) then $n - 1 else . end)]
        end;
    . as $a
    | if ($a | length) == 0 then
        "no data"
      else
        [ "records: \($a | length)",
          ($a | group_by(._source) | map("source: \(.[0]._source) \(length)")[]),
          ($a | map(select((.provider? // "") != "")) | group_by(.provider) | map("provider: \(.[0].provider) \(length)")[]),
          ($a | map(select((.model? // "") != "")) | group_by(.model) | map("model: \(.[0].model) \(length)")[]),
          ($a | map(select((.layer? // "") != "")) | group_by(.layer) | map("layer: \(.[0].layer) \(length)")[]),
          ($a | group_by(.exit) | map("exit: \(.[0].exit // "none") \(length)")[]),
          ($a | map(select((.latency_ms? // null) | type == "number"))
              | "latency_ms: p50=\(pctl(50)) p99=\(pctl(99)) n=\(length)")
        ] | .[]
      end'
}

for a in "$@"; do case "$a" in --help|-h) usage; exit 0;; --dry-run) echo "fetch-l4 dry-run: log=$WATCH_LOG (sin red, sin secretos)"; exit 0;; esac; done

[ "${1:-}" = "log" ] || [ "${1:-}" = "report" ] || { usage; exit 2; }
if [ "$1" = "report" ]; then
  [ $# -eq 1 ] || { usage; exit 2; }
  report
  exit 0
fi
shift
PROVIDER="" MODEL="" QUERIES=0 CREDITS=0 MS=0 EXIT=0
while [ $# -gt 0 ]; do case "$1" in --provider) PROVIDER="$2"; shift 2;; --model) MODEL="$2"; shift 2;; --queries) QUERIES="$2"; shift 2;; --credits) CREDITS="$2"; shift 2;; --latency-ms) MS="$2"; shift 2;; --exit) EXIT="$2"; shift 2;; *) usage; exit 2;; esac; done
[ -n "$PROVIDER" ] || { usage; exit 2; }
log_call "$PROVIDER" "$MODEL" "$QUERIES" "$CREDITS" "$MS" "$EXIT"
echo "fetch-l4 logged: provider=$PROVIDER model=$MODEL queries=$QUERIES credits=$CREDITS latency_ms=$MS exit=$EXIT"
