#!/usr/bin/env bash
# fetch-smart.sh — L3.5 "smart search": SearXNG → CRW → OpenRouter rerank → top-N.
#
# Pipeline (odd/tasks/fetch-l35-rerank.md T3, pilot; una invocación, sin estado compartido):
#   1. scripts/fetch.sh search "$query"      SearXNG (L0/L3, budget-zero) → RERANK_SEARCH_DEPTH candidatos
#   2. scripts/fetch.sh scrape <url>         CRW markdown (L0/L2)         → RERANK_DOC_DEPTH documentos
#   3. rerank OpenRouter (free-first)                                     → top --top (default 5)
#   4. stdout: {"query":"…","results":[{"title","url","score"}],"thin":false} + JSONL a $SMART_LOG
#      Una línea JSONL por llamada, con lo que hace diagnosticable un miss sin
#      re-correr la query (eval v2, docs/research/nucifraga-eval-methodology.md):
#      {ts,provider,model,layer,query,candidates,documents,results,
#       score_min,score_max,thin,latency_ms,exit}
#      score_min/score_max = extremos de score del top-N devuelto; null si no hubo results.
#      thin = true cuando la extracción devolvió menos de RERANK_MIN_DOCS documentos
#      (ver guard e); false en toda llamada que sí llegó al rerank. El campo es aditivo
#      y SIEMPRE presente en el envelope y en el JSONL: un consumidor puede leerlo sin
#      distinguir "ausente" de "false", y los envelopes previos {query,results} siguen
#      siendo válidos (sus consumidores leen .query/.results, no la igualdad del objeto).
#
# GUARDS (en este orden, TODOS antes de cualquier llamada de red):
#   a. RERANK_MODEL default `nvidia/nemotron-3.5-rerank-8b:free` (free-first; ver
#      docs/research/rerank-openrouter-roi-analysis.md §4).
#   b. Si RERANK_MODEL no termina en `:free` y RERANK_BUDGET_USD (default 0) no es > 0
#      → exit 3, mensaje de budget, cero red (fetch-strategy quota-guard: paid budget default ZERO).
#   c. RERANK_MAX_CALLS (default 30) = techo de llamadas por día UTC; al alcanzarlo → exit 3.
#   d. OPENROUTER_API_KEY sólo desde env; vacío → exit 2. Nunca se imprime, loguea ni
#      se reporta su longitud (ADR-009: la key vive en el harness, este proceso la recibe por env).
#   e. RERANK_MIN_DOCS (default 5) = piso de documentos para rerankear. Ya extraídos los
#      documentos y ANTES de cualquier llamada HTTP: si documents < RERANK_MIN_DOCS el
#      rerank NO se llama y la llamada termina como VEREDICTO, no como error:
#      stdout {"query":…,"results":[],"thin":true}, JSONL con exit=0 y thin=true, exit 0.
#      Motivo (eval v2): un miss de retrieval con 1-2 candidatos gasta una llamada del
#      techo free-tier para puntuar ruido; lo correcto es decirlo en el acto. Los guards
#      a-d siguen corriendo antes (son config, no red), y el registro thin cuenta para
#      RERANK_MAX_CALLS igual que una llamada fallida, porque calls_today cuenta registros.
#
# EXIT CODES: 0 ok (incluye el veredicto thin) | 1 upstream/rerank falló | 2 config/key faltante | 3 guard de budget/techo
#
# DEGRADACIÓN (Tier 1, odd/tasks/tui-harness-lab.md S1-S4): cuando este script
# abandona una capa en favor de otra y sigue, emite UN evento al sink común
# ($XDG_STATE_HOME/agent-events/degradation.jsonl, o $FETCH_EVENTS_SINK) y UNA línea
# legible a stderr vía scripts/fetch-events.sh: `fetch: downgrade <from>-><to> (<reason>, <n>ms)`.
#   guard_budget / guard_calls  L3.5 -> L3  budget_zero | max_calls   (rerank pagado abandonado)
#   build_documents             L2 -> L3    crw_miss                 (CRW miss, responde el snippet)
# Un cache-miss L0 normal NO es degradación y no emite. Los argumentos son códigos,
# números y hashes: nunca texto de query, URLs ni contenido (S4).
#
# TEST SEAMS (sin red; usados por tests/scripts/test-fetch-smart.sh):
#   CANDIDATES_FILE=/path/candidates.json   candidatos pre-enlatados, salta SearXNG+CRW
#                                           ({"results":[…]}, items {title,url,content})
#   RERANK_ENDPOINT=file:///path/fixture.json   salta el transporte HTTP y lee la respuesta
#
# VERIFICADO — RERANK_ENDPOINT, request shape y response shape:
#   Fuentes (docs oficiales de OpenRouter):
#     https://openrouter.ai/docs/api/api-reference/rerank/submit-a-rerank-request
#     https://openrouter.ai/docs/cookbook/evaluate-and-optimize/rag
#   POST https://openrouter.ai/api/v1/rerank   (default; RERANK_ENDPOINT lo overridea)
#   Headers: Authorization: Bearer $OPENROUTER_API_KEY  (sólo header, nunca en el body
#            ni en log), Content-Type: application/json.
#            Opcionales: HTTP-Referer, X-OpenRouter-Title.
#   Body: {"model":"<RERANK_MODEL>","query":"<query>","documents":["<doc>",…],"top_n":<N>}
#   Respuesta: {"id":"gen-rerank-…","model":"…",
#               "results":[{"index":<i>,"relevance_score":<s>,"document":{"text":"…"}}]}
#   El parser tolera `score` como alias de `relevance_score` y `data` como envoltura de
#   `results` (el snippet oficial llegó truncado). Guard riesgo/red: con el endpoint real
#   la seguridad sigue en los guards (b-d) — el endpoint no gasta solo: sin key exit 2,
#   paid sin budget exit 3, techo alcanzado exit 3, todo antes de cualquier red.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FETCH_SH="${FETCH_SH:-$SCRIPT_DIR/fetch.sh}"

STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
SMART_LOG="${FETCH_SMART_LOG:-$STATE_HOME/fetch-smart/calls.log}"

# Sink de degradación compartido (nunca puede romper la llamada: si el helper no está,
# el fetch sigue funcionando y simplemente no hay eventos).
FETCH_EVENTS_SH="${FETCH_EVENTS_SH:-$SCRIPT_DIR/fetch-events.sh}"
if [ -r "$FETCH_EVENTS_SH" ]; then
  # shellcheck source=scripts/fetch-events.sh
  . "$FETCH_EVENTS_SH"
else
  emit_degradation_event() { :; }
fi

RERANK_MODEL="${RERANK_MODEL:-nvidia/nemotron-3.5-rerank-8b:free}"
RERANK_BUDGET_USD="${RERANK_BUDGET_USD:-0}"
RERANK_MAX_CALLS="${RERANK_MAX_CALLS:-30}"
# Default verificado contra la doc de OpenRouter (ver bloque VERIFICADO del header);
# RERANK_ENDPOINT en el env lo overridea (file:// para tests, http://127.0.0.1:* local).
RERANK_ENDPOINT="${RERANK_ENDPOINT:-https://openrouter.ai/api/v1/rerank}"
RERANK_TIMEOUT="${RERANK_TIMEOUT:-30}"
RERANK_MIN_DOCS="${RERANK_MIN_DOCS:-5}"
RERANK_SEARCH_DEPTH="${RERANK_SEARCH_DEPTH:-30}"
RERANK_DOC_DEPTH="${RERANK_DOC_DEPTH:-10}"
RERANK_MAX_DOC_CHARS="${RERANK_MAX_DOC_CHARS:-4000}"

TOP=5
DRY_RUN=0
QUERY=""

usage() { echo "usage: fetch-smart.sh \"query\" [--top N] [--dry-run] [--help]" >&2; }

is_uint() { case "$1" in ''|*[!0-9]*) return 1;; *) return 0;; esac; }

ms_since() { echo $(( ($(date +%s%N) - $1) / 1000000 )); }

log_call() { # $1=candidates $2=documents $3=results $4=latency_ms $5=exit $6=score_min $7=score_max $8=thin $9=http_code — nunca falla la llamada
  local dir
  dir="$(dirname "$SMART_LOG")"
  mkdir -p "$dir" 2>/dev/null || return 0
  printf '{"ts":"%s","provider":"openrouter","model":%s,"layer":"L3.5","query":%s,"candidates":%s,"documents":%s,"results":%s,"score_min":%s,"score_max":%s,"thin":%s,"http_code":%s,"latency_ms":%s,"exit":%s}\n' \
    "$(date -u +%FT%TZ)" "$(jq -n --arg m "$RERANK_MODEL" '$m')" \
    "$(jq -n --arg q "$QUERY" '$q')" "$1" "$2" "$3" "${6:-null}" "${7:-null}" "$8" "${9:-null}" "$4" "$5" >>"$SMART_LOG" 2>/dev/null || true
}

# --- guards (orden fijo, todos antes de red) ---------------------------------
budget_positive() {
  awk -v v="$RERANK_BUDGET_USD" 'BEGIN { if (v !~ /^[0-9]+(\.[0-9]+)?$/) exit 1; exit !(v + 0 > 0) }'
}

calls_today() {
  local d c
  d="$(date -u +%F)"
  if [ ! -r "$SMART_LOG" ]; then printf '0'; return 0; fi
  c="$(grep -c -- "\"ts\":\"$d" "$SMART_LOG" 2>/dev/null || true)"
  printf '%s' "${c:-0}"
}

guard_budget() {
  case "$RERANK_MODEL" in
    *:free) return 0 ;;
  esac
  if budget_positive; then return 0; fi
  { echo "fetch-smart: RERANK_MODEL='$RERANK_MODEL' no termina en ':free' y RERANK_BUDGET_USD='$RERANK_BUDGET_USD' (budget-zero)."
    echo "  quota-guard: el budget pagado default es ZERO (skill fetch-strategy). Seteá RERANK_BUDGET_USD > 0"
    echo "  de forma explícita para el tier pagado (docs/research/rerank-openrouter-roi-analysis.md §2)"
    echo "  o usá un modelo ':free'. Abortado antes de cualquier llamada de red."; } >&2
  # El rerank pagado se abandona en favor de la cadena free/local: es un downgrade.
  emit_degradation_event "fetch-smart" "L3.5" "L3" "budget_zero" 0 3
  exit 3
}

guard_calls() {
  local n
  n="$(calls_today)"
  if [ "$n" -ge "$RERANK_MAX_CALLS" ]; then
    { echo "fetch-smart: techo RERANK_MAX_CALLS=$RERANK_MAX_CALLS alcanzado ($n llamadas hoy UTC en $SMART_LOG)."
      echo "  Techo free-tier del modelo ':free': 20 req/min y 50 req/día (rerank-openrouter-roi-analysis.md)."
      echo "  Abortado antes de cualquier llamada de red."; } >&2
    # Techo alcanzado: el rerank se abandona en favor de la cadena free/local.
    emit_degradation_event "fetch-smart" "L3.5" "L3" "max_calls" 0 3
    exit 3
  fi
}

guard_key() {
  if [ -z "${OPENROUTER_API_KEY:-}" ]; then
    { echo "fetch-smart: OPENROUTER_API_KEY no está seteada en el env."
      echo "  ADR-009: la key vive en el harness y este proceso la recibe por env; nunca se imprime"
      echo "  ni se loguea. Exportala en tu shell para esta ejecución."
      echo "  Abortado antes de cualquier llamada de red."; } >&2
    exit 2
  fi
}

validate_endpoint() {
  case "$RERANK_ENDPOINT" in
    file://*|https://*|http://127.0.0.1:*|http://localhost:*) return 0 ;;
    *) echo "fetch-smart: RERANK_ENDPOINT no soportado (https://…, http://127.0.0.1:<port>, o file:// para tests)" >&2; exit 2 ;;
  esac
}

# --- pipeline ----------------------------------------------------------------
load_candidates() { # stdout: array JSON de {title,url,content}, recortado a RERANK_SEARCH_DEPTH
  local raw
  if [ -n "${CANDIDATES_FILE:-}" ]; then
    [ -r "$CANDIDATES_FILE" ] || { echo "fetch-smart: CANDIDATES_FILE no legible: $CANDIDATES_FILE" >&2; exit 1; }
    raw="$(jq -c 'if type == "array" then . else (.results // []) end' "$CANDIDATES_FILE" 2>/dev/null)" \
      || { echo "fetch-smart: CANDIDATES_FILE no es JSON válido: $CANDIDATES_FILE" >&2; exit 1; }
  else
    [ -x "$FETCH_SH" ] || { echo "fetch-smart: fetch.sh no ejecutable en $FETCH_SH" >&2; exit 1; }
    raw="$("$FETCH_SH" search "$QUERY" 2>/dev/null | jq -c '.results // []')" \
      || { echo "fetch-smart: fetch.sh search agotó L0/L3 para: $QUERY" >&2; exit 1; }
  fi
  printf '%s' "$raw" | jq -c --argjson d "$RERANK_SEARCH_DEPTH" \
    '.[: $d] | map({title: (.title // ""), url: (.url // ""), content: (.content // "")})'
}

build_documents() { # $1=candidates json; stdout: array JSON de strings (documentos del rerank)
  local candidates="$1" n k i url md doc docs="[]" fallbacks=0 t0
  t0=$(date +%s%N)
  n="$(printf '%s' "$candidates" | jq 'length')"
  k="$RERANK_DOC_DEPTH"
  [ "$k" -le "$n" ] || k="$n"
  for ((i = 0; i < k; i++)); do
    url="$(printf '%s' "$candidates" | jq -r --argjson i "$i" '.[$i].url')"
    md=""
    if [ -z "${CANDIDATES_FILE:-}" ] && [ -n "$url" ]; then
      md="$("$FETCH_SH" scrape "$url" 2>/dev/null | jq -r '.markdown // empty' 2>/dev/null)" || md=""
      # CRW (L2) no trajo markdown: responde el snippet de SearXNG (L3) y la llamada
      # CONTINÚA. Ese switch es una degradación real, y se cuenta para el evento único
      # de la llamada (no un evento por documento: sin fan-out, sin ruido).
      if [ -z "$md" ]; then fallbacks=$((fallbacks + 1)); fi
    fi
    if [ -n "$md" ]; then
      doc="$(printf '%s' "$candidates" | jq -r --argjson i "$i" '"\(.[$i].title)\n\(.[$i].url)"')"$'\n\n'"${md:0:$RERANK_MAX_DOC_CHARS}"
    else
      # Sin markdown (CRW miss o seam CANDIDATES_FILE): se rerankea el snippet de SearXNG.
      doc="$(printf '%s' "$candidates" | jq -r --argjson i "$i" '"\(.[$i].title)\n\(.[$i].url)\n\(.[$i].content)"')"
      doc="${doc:0:$RERANK_MAX_DOC_CHARS}"
    fi
    docs="$(printf '%s' "$docs" | jq -c --arg d "$doc" '. + [$d]')"
  done
  if [ "$fallbacks" -gt 0 ]; then
    emit_degradation_event "fetch-smart" "L2" "L3" "crw_miss" "$(ms_since "$t0")" 0
  fi
  printf '%s' "$docs"
}

rerank() { # $1=documents json; stdout: respuesta JSON; return 1 si transporte/shape falla
  local docs="$1" payload resp f code body rc
  payload="$(jq -c -n --arg m "$RERANK_MODEL" --arg q "$QUERY" --argjson d "$docs" --argjson n "$TOP" \
    '{model: $m, query: $q, documents: $d, top_n: $n}')"
  case "$RERANK_ENDPOINT" in
    file://*)
      f="${RERANK_ENDPOINT#file://}"
      [ -r "$f" ] || { echo "fetch-smart: fixture de RERANK_ENDPOINT ilegible: $f" >&2; return 1; }
      resp="$(jq -c '.' "$f" 2>/dev/null)" \
        || { echo "fetch-smart: fixture de RERANK_ENDPOINT no es JSON: $f" >&2; return 1; }
      printf '%s' "$resp"
      ;;
    *)
      resp="$(curl -sS --max-time "$RERANK_TIMEOUT" -X POST \
        -H "Authorization: Bearer $OPENROUTER_API_KEY" \
        -H 'Content-Type: application/json' \
        -d "$payload" -w '\n%{http_code}' "$RERANK_ENDPOINT" 2>/dev/null)"
      rc=$?
      code="$(printf '%s' "${resp##*$'\n'}" | tr -cd '0-9')"
      body="${resp%$'\n'*}"
      case "$code" in ???) ;; *) code="000";; esac
      printf '%s\n' "$code"
      if [ "$rc" -ne 0 ] || [ "${code#2}" = "$code" ]; then
        echo "fetch-smart: rerank falló en $RERANK_ENDPOINT (model=$RERANK_MODEL, http=$code)" >&2
        return 1
      fi
      printf '%s' "$body" | jq -e . >/dev/null 2>&1 \
        || { echo "fetch-smart: respuesta de rerank no es JSON" >&2; return 1; }
      printf '%s\n%s' "$code" "$body"
      ;;
  esac
}

# --- main --------------------------------------------------------------------
while [ $# -gt 0 ]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --top) [ $# -ge 2 ] || { usage; exit 2; }; TOP="$2"; shift 2 ;;
    -*) usage; exit 2 ;;
    *) if [ "$1" = search ] && [ -z "$QUERY" ]; then shift
       elif [ -z "$QUERY" ]; then QUERY="$1"; shift
       else usage; exit 2; fi ;;
  esac
done

is_uint "$TOP" && [ "$TOP" -ge 1 ] || { echo "fetch-smart: --top requiere un entero >= 1" >&2; exit 2; }
is_uint "$RERANK_MAX_CALLS" || { echo "fetch-smart: RERANK_MAX_CALLS debe ser un entero" >&2; exit 2; }
is_uint "$RERANK_SEARCH_DEPTH" && [ "$RERANK_SEARCH_DEPTH" -ge 1 ] \
  || { echo "fetch-smart: RERANK_SEARCH_DEPTH debe ser un entero >= 1" >&2; exit 2; }
is_uint "$RERANK_DOC_DEPTH" && [ "$RERANK_DOC_DEPTH" -ge 1 ] \
  || { echo "fetch-smart: RERANK_DOC_DEPTH debe ser un entero >= 1" >&2; exit 2; }
is_uint "$RERANK_MIN_DOCS" \
  || { echo "fetch-smart: RERANK_MIN_DOCS debe ser un entero >= 0" >&2; exit 2; }
is_uint "$RERANK_MAX_DOC_CHARS" && [ "$RERANK_MAX_DOC_CHARS" -ge 1 ] \
  || { echo "fetch-smart: RERANK_MAX_DOC_CHARS debe ser un entero >= 1" >&2; exit 2; }

if [ "$DRY_RUN" -eq 1 ]; then
  echo "fetch-smart dry-run: model=$RERANK_MODEL endpoint=$RERANK_ENDPOINT budget_usd=$RERANK_BUDGET_USD max_calls=$RERANK_MAX_CALLS top=$TOP depth=$RERANK_SEARCH_DEPTH docs=$RERANK_DOC_DEPTH min_docs=$RERANK_MIN_DOCS log=$SMART_LOG candidates=${CANDIDATES_FILE:-<searxng+crw>} (sin red, sin secretos)"
  exit 0
fi

[ -n "$QUERY" ] || { usage; exit 2; }
guard_budget
guard_calls
guard_key
validate_endpoint

T0=$(date +%s%N)
candidates="$(load_candidates)" || exit 1
docs="$(build_documents "$candidates")"
n_candidates="$(printf '%s' "$candidates" | jq 'length')"
n_docs="$(printf '%s' "$docs" | jq 'length')"

# Guard thin: la extracción ya terminó y todavía no hubo ninguna llamada HTTP.
# Menos documentos que el piso es un veredicto ("este corpus no justifica un rerank"),
# no un error: exit 0, envelope con thin:true y el registro JSONL correspondiente.
if [ "$n_docs" -lt "$RERANK_MIN_DOCS" ]; then
  out="$(jq -c -n --arg q "$QUERY" '{query: $q, results: [], thin: true}')"
  printf '%s\n' "$out"
  log_call "$n_candidates" "$n_docs" 0 "$(ms_since "$T0")" 0 '' '' true null
  exit 0
fi

if raw="$(rerank "$docs")"; then
  case "$RERANK_ENDPOINT" in
    file://*) code_json=null; resp="$raw" ;;
    *) code="$(printf '%s' "$raw" | head -n 1)"; resp="$(printf '%s' "$raw" | tail -n +2)"
       case "$code" in [0-9][0-9][0-9]) code_json="\"$code\"";; *) code_json=null;; esac ;;
  esac
else
  code="$(printf '%s' "${raw:-}" | head -n 1 | tr -cd '0-9')"
  case "$code" in ???) code_json="\"$code\"";; *) code_json=null;; esac
  log_call "$n_candidates" "$n_docs" 0 "$(ms_since "$T0")" 1 '' '' false "$code_json"
  exit 1
fi

scores="$(printf '%s' "$resp" | jq -c '
  def items: (.results // .data) as $r
    | if ($r | type) == "object" then ($r.results // []) else ($r // []) end;
  items | map({index: (.index // 0), score: (.relevance_score // .score // 0)})')"
results="$(printf '%s' "$candidates" | jq -c --argjson s "$scores" --argjson k "$n_docs" --argjson top "$TOP" '
  .[: $k] as $c
  | [ range(0; ($c | length)) as $i
      | { title: $c[$i].title, url: $c[$i].url,
          score: (($s | map(select(.index == $i)) | .[0].score) // 0) } ]
  | sort_by(-.score) | .[: $top]')"

out="$(jq -c -n --arg q "$QUERY" --argjson r "$results" '{query: $q, results: $r, thin: false}')"
printf '%s\n' "$out"
# Extremos del top-N devuelto: el log debe explicar un score bajo sin re-correr la query.
score_extremes="$(printf '%s' "$results" | jq -c 'if length == 0 then {min: null, max: null} else {min: (map(.score) | min), max: (map(.score) | max)} end')"
log_call "$n_candidates" "$n_docs" "$(printf '%s' "$results" | jq 'length')" "$(ms_since "$T0")" 0 \
  "$(printf '%s' "$score_extremes" | jq -c '.min')" "$(printf '%s' "$score_extremes" | jq -c '.max')" false "$code_json"
