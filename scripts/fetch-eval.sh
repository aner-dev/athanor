#!/usr/bin/env bash
# fetch-eval.sh — corre el set de eval contra scripts/fetch-smart.sh y loguea compacto.
# Corre en el shell que tenga OPENROUTER_API_KEY (humano); el agente nunca ve la key.
# Cada query: top-5 + scores; fallos no abortan el set (quedan con exit != 0).
# Uso: ./scripts/fetch-eval.sh [queries.txt]  (default tests/fixtures/eval-queries.txt)
# Env: EVAL_TOP (default 5), EVAL_MAX (default 20, techo free-tier), EVAL_LOG (default state log).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QUERIES_FILE="${1:-$REPO/tests/fixtures/eval-queries.txt}"
TOP="${EVAL_TOP:-5}"
MAX="${EVAL_MAX:-20}"
LOG="${EVAL_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/fetch-smart/eval.log}"

[ -n "${OPENROUTER_API_KEY:-}" ] || { echo "fetch-eval: falta OPENROUTER_API_KEY en env (nunca la pegues en un chat)" >&2; exit 2; }
[ -f "$QUERIES_FILE" ] || { echo "fetch-eval: no existe $QUERIES_FILE" >&2; exit 2; }
mkdir -p "$(dirname "$LOG")"

n=0
while IFS= read -r q || [ -n "$q" ]; do
  [ -n "$q" ] || continue
  [ "$n" -lt "$MAX" ] || break
  t0=$(date +%s%N)
  if out="$("$REPO/scripts/fetch-smart.sh" "$q" --top "$TOP" 2>/dev/null)"; then code=0; else code=$?; fi
  ms=$(( ($(date +%s%N) - t0) / 1000000 ))
  line="$(printf '%s' "$out" | jq -c --arg q "$q" --argjson ms "$ms" --argjson code "$code" \
    '{query:$q, exit:$code, ms:$ms, top1:(.results[0] // null), top5:[.results[]?.url]}' 2>/dev/null \
    || printf '{"query":%s,"exit":%s,"ms":%s}' "$(jq -n --arg q "$q" '$q')" "$code" "$ms")"
  printf '%s\n' "$line" | tee -a "$LOG"
  n=$((n + 1))
done < "$QUERIES_FILE"
echo "fetch-eval done: $n queries -> $LOG"
