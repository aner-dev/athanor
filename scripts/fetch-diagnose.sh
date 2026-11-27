#!/usr/bin/env bash
# fetch-diagnose.sh — L3.5 wall diagnosis: measure the 403, never bypass it.
# (odd/tasks/fetch-l35-rerank.md T6a; alimenta la decisión "fingerprint vs rerank".)
#
# PARA QUÉ: un miss de retrieval con 403 no dice QUÉ muro lo produjo. Este script lo mide
# por target y lo emite como una línea JSON, para que la decisión (fingerprint/impersonate,
# challenge, WAF, drop) se tome con evidencia y no por guess.
#
# CÓMO MIDE (y por qué no evade):
#   - UN SOLO GET por target, con el `curl` default del sistema. Sin reintentos, sin
#     rotación de IP/proxy, sin User-Agent spoofeado, sin resolver interstitials/challenges.
#   - Un 1010, un 1020 o un challenge se REPORTA y se deja ahí. Nunca se reintenta un
#     challenge con otro header/IP: medir es el objetivo, evadir sería otra tarea (y otra
#     decisión de confianza).
#   - NUNCA imprime el cuerpo: del body sólo se buscan marcadores fijos (abajo) y se
#     nombran; el resto del body, sus tamaños y sus valores no salen del proceso.
#
# SALIDA: una línea JSON por target (stdout), en el orden de los argumentos:
#   {"url","reachable","http_code","cf_mitigated","server","cf_error","wall_class","notes","crw"}
#     reachable     true iff hubo respuesta HTTP (curl exit 0 y http_code != 000)
#     http_code     string de 3 dígitos ("200", "403", "000" si no hubo respuesta)
#     cf_mitigated  valor del header `cf-mitigated` o null si está ausente
#     server        valor del header `server` o null si está ausente
#     cf_error      1010 | 1020 | null (el código Cloudflare detectado en el body)
#     crw           sonda best-effort a $CRW_URL/v1/scrape: {ok,http_code} | {ok:false,error} | null
#
# wall_class (primera regla que matchea gana, en este orden exacto):
#   body `error code: 1010`                        -> fingerprint-1010  (bloqueo de fingerprint/integridad)
#   header cf-mitigated presente, o marker de
#     challenge en body (`Just a moment`,
#     `Attention Required`, `cf-challenge`)        -> challenge
#   body `error code: 1020`                        -> waf-1020         (regla de firewall del WAF)
#   curl exit 28 / sin respuesta por timeout       -> timeout
#   conexión rechazada/reset sin body              -> drop
#   2xx sin markers                                -> ok
#   resto (403/404/5xx sin markers, etc.)          -> unknown  (+ notes con el código)
# El orden importa: una página 1010 también puede traer "Attention Required"; el
# fingerprint se reporta como causa raíz y no se disfraza de challenge.
#
# CRW (best-effort, no es fallo): un POST corto a $CRW_URL/v1/scrape con formats=["markdown"]
# mide si el extractor local ve el target desde otro camino. Si CRW no responde (transporte
# caído o sin respuesta dentro de CRW_TIMEOUT) el campo es null y el diagnóstico sigue: que el
# extractor no esté levantado no invalida la medición del muro. Cuando CRW SÍ contesta, su
# veredicto se reporta tal cual: {ok:false, error} incluye el http code de CRW, que es
# evidencia distinta (el extractor falló) de la del muro (el target bloqueó).
#
# EXIT CODES: 0 siempre (diagnóstico de cualquier veredicto, incluido host inalcanzable)
#             | 2 error de uso.
#
# WATCHER CONTRACT: no aplica. `docs/conventions/watcher-scripts.md` gobierna watchers que
# vigilan estado externo con push ntfy; esto es un diagnóstico que corre el operador a mano,
# sin estado estable que vigilar, sin transición y sin sink. Por eso no hay `--cron`, ni
# state file, ni NTFY_URL (un modo silencioso aquí borraría justamente la evidencia).
#
# TEST SEAMS (sin red; ver tests/scripts/test-fetch-diagnose.sh):
#   - `classify <headers-file> <body-file> <curl-exit> <http-code>` es pura y testeable con
#     fixtures: imprime "<wall_class>|<cf_error>|<notes>". Se sourcea el script (el `main`
#     está guardado por BASH_SOURCE) y se llama la función dentro de un subshell.
#   - `--dry-run` lista los targets sin tocar la red.
#   - `CRW_URL` apuntable a un puerto cerrado (127.0.0.1:1) para forzar crw:null.
set -euo pipefail

DIAG_TIMEOUT="${FETCH_DIAGNOSE_TIMEOUT:-15}"
DIAG_CONNECT_TIMEOUT="${FETCH_DIAGNOSE_CONNECT_TIMEOUT:-5}"
CRW_URL="${CRW_URL:-http://127.0.0.1:3001}"
# 15s: medido en vivo (2026-11-14), CRW puede tardar ~10s por target antes de contestar;
# con un budget más corto el campo cae a crw:null y se pierde el motivo real (p.ej. un 500).
CRW_TIMEOUT="${CRW_TIMEOUT:-15}"

# Marcadores de interstitial Cloudflare buscados en el body. Sólo se nombra el que matchea.
CHALLENGE_MARKERS=('Just a moment' 'Attention Required' 'cf-challenge')

usage() {
  cat >&2 <<'EOF'
usage: fetch-diagnose.sh <url> [<url> ...] [--dry-run] [--help]

Un GET por target (curl default, un intento, sin rotación ni resolución de challenges).
Una línea JSON por target:
  {url, reachable, http_code, cf_mitigated, server, cf_error, wall_class, notes, crw}
wall_class: ok | fingerprint-1010 | challenge | waf-1020 | drop | timeout | unknown
crw: sonda best-effort a $CRW_URL/v1/scrape (null si CRW no responde; no es fallo).

--dry-run   lista los targets sin tocar la red.
Exit 0 siempre salvo error de uso (2). Mide muros; nunca los evade.
EOF
}

# header_value <headers-file> <lowercase-name> -> primera ocurrencia, CRLF y espacios afuera
header_value() {
  local h="$1" want="$2"
  [ -r "$h" ] || { printf ''; return 0; }
  awk -v want="$want" '
    { line = $0; sub(/\r$/, "", line)
      if (index(tolower(line), want ":") == 1) { sub(/^[^:]*:[ \t]*/, "", line); print line; exit } }
  ' "$h" 2>/dev/null || true
}

# body_cf_error <body-file> -> 1010 | 1020 | "" (1010 gana si ambos aparecen)
body_cf_error() {
  local b="$1"
  [ -r "$b" ] || { printf ''; return 0; }
  if grep -aqF -- 'error code: 1010' "$b" 2>/dev/null; then printf '1010'; return 0; fi
  if grep -aqF -- 'error code: 1020' "$b" 2>/dev/null; then printf '1020'; return 0; fi
  printf ''
}

# body_challenge_marker <body-file> -> primer marcador de CHALLENGE_MARKERS que aparezca, o ""
body_challenge_marker() {
  local b="$1" m
  [ -r "$b" ] || { printf ''; return 0; }
  for m in "${CHALLENGE_MARKERS[@]}"; do
    if grep -aqF -- "$m" "$b" 2>/dev/null; then printf '%s' "$m"; return 0; fi
  done
  printf ''
}

# classify <headers-file> <body-file> <curl-exit> <http-code>
# stdout: "<wall_class>|<cf_error>|<notes>"  — pura, sin red, testeable con fixtures.
# Las notes sólo nombran marcadores fijos y códigos; jamás el cuerpo.
classify() {
  local h="$1" b="$2" rc="$3" code="$4"
  local cf_error marker cf_mitigated cls notes

  cf_error="$(body_cf_error "$b")"
  if [ "$cf_error" = "1010" ]; then
    printf 'fingerprint-1010|1010|body has fixed marker "error code: 1010" (fingerprint/integrity block)\n'
    return 0
  fi

  cf_mitigated="$(header_value "$h" 'cf-mitigated')"
  if [ -n "$cf_mitigated" ]; then
    cf_mitigated="$(printf '%s' "$cf_mitigated" | tr -cd '[:print:]' | cut -c1-48)"
    printf 'challenge||cf-mitigated header present: %s\n' "$cf_mitigated"
    return 0
  fi

  marker="$(body_challenge_marker "$b")"
  if [ -n "$marker" ]; then
    printf 'challenge||challenge marker in body: %s\n' "$marker"
    return 0
  fi

  if [ "$cf_error" = "1020" ]; then
    printf 'waf-1020|1020|body has fixed marker "error code: 1020" (WAF firewall rule deny)\n'
    return 0
  fi

  if [ "$rc" = "28" ]; then
    printf 'timeout||curl exit 28 (max-time reached, no HTTP response)\n'
    return 0
  fi

  if [ "$code" = "000" ] || [ -z "$code" ]; then
    case "$rc" in
      0)  printf 'timeout||curl exit 0 but no HTTP response (http_code 000)\n' ;;
      7|52|56) printf 'drop||connection refused/reset, empty body (curl exit %s)\n' "$rc" ;;
      *)  printf 'unknown||transport failure without HTTP response (curl exit %s)\n' "$rc" ;;
    esac
    return 0
  fi

  case "$code" in
    2??) printf 'ok||http %s without Cloudflare wall markers\n' "$code" ;;
    *)   printf 'unknown||http %s without Cloudflare wall markers\n' "$code" ;;
  esac
}

# probe_crw <url> <body-out> <stderr-out> -> JSON object, o `null` si CRW no responde
probe_crw() {
  local url="$1" out="$2" errf="$3" payload rc code
  payload="$(jq -c -n --arg u "$url" '{url: $u, formats: ["markdown"]}')"
  code="$(curl -s -o "$out" -w '%{http_code}' \
      --connect-timeout 2 --max-time "$CRW_TIMEOUT" \
      -X POST -H 'Content-Type: application/json' -d "$payload" \
      "$CRW_URL/v1/scrape" 2>"$errf")" && rc=0 || rc=$?
  code="$(printf '%s' "$code" | tr -cd '0-9')"
  case "$code" in ???) ;; *) code=000 ;; esac
  # Sin respuesta del transporte: CRW no está levantado. null y se sigue (no es fallo).
  if [ "$rc" -ne 0 ] || [ "$code" = "000" ]; then
    printf 'null'
    return 0
  fi
  case "$code" in
    2??)
      if [ -n "$(jq -r '.data.markdown // empty' "$out" 2>/dev/null | head -c 1)" ]; then
        jq -c -n --arg c "$code" '{ok: true, http_code: $c}'
      else
        jq -c -n --arg e "CRW http $code without markdown payload" '{ok: false, error: $e}'
      fi
      ;;
    *)
      jq -c -n --arg e "CRW http $code from $CRW_URL/v1/scrape" '{ok: false, error: $e}'
      ;;
  esac
}

# diagnose_url <url> <tmpdir> <index> -> one JSON line on stdout
diagnose_url() {
  local url="$1" dir="$2" i="$3"
  local h="$dir/h.$i" b="$dir/b.$i" e="$dir/e.$i"
  local rc code line cls cf_error notes reachable_tf cf_mitigated server crw

  code="$(curl -s -D "$h" -o "$b" \
      --connect-timeout "$DIAG_CONNECT_TIMEOUT" --max-time "$DIAG_TIMEOUT" \
      -w '%{http_code}' "$url" 2>"$e")" && rc=0 || rc=$?
  code="$(printf '%s' "$code" | tr -cd '0-9')"
  case "$code" in ???) ;; *) code=000 ;; esac
  [ -e "$b" ] || : >"$b"
  [ -e "$h" ] || : >"$h"

  line="$(classify "$h" "$b" "$rc" "$code")"
  IFS='|' read -r cls cf_error notes <<<"$line"
  notes="$(printf '%s' "${notes:-}" | tr -d '|')"

  if [ "$rc" -eq 0 ] && [ "$code" != "000" ]; then reachable_tf=true; else reachable_tf=false; fi

  cf_mitigated="$(header_value "$h" 'cf-mitigated' | tr -cd '[:print:]')"
  server="$(header_value "$h" 'server' | tr -cd '[:print:]')"
  crw="$(probe_crw "$url" "$dir/cb.$i" "$dir/ce.$i")"

  jq -c -n \
    --arg url "$url" \
    --argjson reachable "$reachable_tf" \
    --arg http_code "$code" \
    --arg cf_mitigated "$cf_mitigated" \
    --arg server "$server" \
    --argjson cf_error "${cf_error:-null}" \
    --arg wall_class "$cls" \
    --arg notes "$notes" \
    --argjson crw "$crw" \
    '{url: $url,
      reachable: $reachable,
      http_code: $http_code,
      cf_mitigated: (if $cf_mitigated == "" then null else $cf_mitigated end),
      server: (if $server == "" then null else $server end),
      cf_error: $cf_error,
      wall_class: $wall_class,
      notes: $notes,
      crw: $crw}'
}

main() {
  local -a urls=()
  local dry=0 u tmp i

  while [ $# -gt 0 ]; do
    case "$1" in
      --help|-h) usage; exit 0 ;;
      --dry-run) dry=1; shift ;;
      -*) usage; exit 2 ;;
      *) urls+=("$1"); shift ;;
    esac
  done

  [ "${#urls[@]}" -ge 1 ] || { usage; exit 2; }

  if [ "$dry" -eq 1 ]; then
    echo "fetch-diagnose dry-run: targets=${#urls[@]} timeout=${DIAG_TIMEOUT}s connect=${DIAG_CONNECT_TIMEOUT}s crw=$CRW_URL (sin red)"
    for u in "${urls[@]}"; do echo "target: $u"; done
    exit 0
  fi

  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  i=0
  for u in "${urls[@]}"; do
    i=$((i + 1))
    diagnose_url "$u" "$tmp" "$i"
  done
  exit 0
}

# El main sólo corre como ejecutable; sourceado (tests) expone classify/probe_crw sin red.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
