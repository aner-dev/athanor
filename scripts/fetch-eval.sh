#!/usr/bin/env bash
# fetch-eval.sh — corre el set de eval contra scripts/fetch-smart.sh y loguea compacto.
# Corre en el shell que tenga OPENROUTER_API_KEY (humano); el agente nunca ve la key.
# Cada query: top-5 + scores; fallos no abortan el set (quedan con exit != 0).
# Uso: ./scripts/fetch-eval.sh [queries.txt]  (default tests/fixtures/eval-queries.txt)
# Env: EVAL_TOP (default 5), EVAL_MAX (default 20, techo free-tier), EVAL_LOG (default state log).
#
# Línea de eval (JSONL, una por query) — eval v2, metodología en
# docs/research/nucifraga-eval-methodology.md:
#   {query,exit,ms,candidates,documents,top1,top5,score_min,score_max,low_confidence}
#   candidates/documents se leen del JSONL de fetch-smart ($FETCH_SMART_LOG): su stdout
#   queda en {query,results} y el conteo no está ahí. Eval es secuencial (un writer),
#   así que el último registro con esa query es el de esta llamada.
#   score_min/score_max = extremos de .results[].score (top-N); null sin results.
#   low_confidence = true si top1.score < 0.10 o si no hay score (sin results / llamada
#   rechazada): en el eval v1 esa banda correlacionó miss 4/4.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QUERIES_FILE="${1:-$REPO/tests/fixtures/eval-queries.txt}"
TOP="${EVAL_TOP:-5}"
MAX="${EVAL_MAX:-20}"
LOG="${EVAL_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/fetch-smart/eval.log}"
SMART_SH="$REPO/scripts/fetch-smart.sh"
SMART_LOG="${FETCH_SMART_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/fetch-smart/calls.log}"
LOW_SCORE=0.10

[ -n "${OPENROUTER_API_KEY:-}" ] || { echo "fetch-eval: falta OPENROUTER_API_KEY en env (nunca la pegues en un chat)" >&2; exit 2; }
[ -f "$QUERIES_FILE" ] || { echo "fetch-eval: no existe $QUERIES_FILE" >&2; exit 2; }
mkdir -p "$(dirname "$LOG")"

n=0
while IFS= read -r q || [ -n "$q" ]; do
  [ -n "$q" ] || continue
  [ "$n" -lt "$MAX" ] || break
  t0=$(date +%s%N)
  if out="$("$SMART_SH" "$q" --top "$TOP" 2>/dev/null)"; then code=0; else code=$?; fi
  ms=$(( ($(date +%s%N) - t0) / 1000000 ))
  # candidates/documents: el JSONL de fetch-smart, no su stdout.
  meta='{"candidates":null,"documents":null}'
  if [ -r "$SMART_LOG" ]; then
    seen="$(jq -c --arg q "$q" 'select(.query == $q) | {candidates, documents}' "$SMART_LOG" 2>/dev/null | tail -n 1 || true)"
    [ -z "$seen" ] || meta="$seen"
  fi
  # Una llamada rechazada no imprime stdout: se normaliza a null y la línea se emite igual.
  parsed="$(printf '%s' "$out" | jq -c '.' 2>/dev/null || true)"
  [ -n "$parsed" ] || parsed='null'
  line="$(jq -c -n --arg q "$q" --argjson ms "$ms" --argjson code "$code" \
    --argjson meta "$meta" --argjson low "$LOW_SCORE" --argjson out "$parsed" '
    ($out // {}) as $o
    | ($o.results // []) as $r
    | ([$r[]? | .score | numbers]) as $scores
    | {query: $q, exit: $code, ms: $ms,
       candidates: $meta.candidates, documents: $meta.documents,
       top1: ($r[0] // null), top5: [$r[]?.url],
       score_min: (if ($scores | length) == 0 then null else ($scores | min) end),
       score_max: (if ($scores | length) == 0 then null else ($scores | max) end),
       low_confidence: ((($scores | length) == 0) or ($r[0].score < $low))}')"
  printf '%s\n' "$line" | tee -a "$LOG"
  n=$((n + 1))
done < "$QUERIES_FILE"
echo "fetch-eval done: $n queries -> $LOG"
