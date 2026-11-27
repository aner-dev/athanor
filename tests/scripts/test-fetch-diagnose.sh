#!/usr/bin/env bash
# tests/scripts/test-fetch-diagnose.sh — hermetic tests for scripts/fetch-diagnose.sh (T6a).
#
# Sin red, sin secretos:
#   - `classify` se testea pura con fixtures de headers/body (una por clase de muro):
#     fingerprint-1010, challenge (header cf-mitigated y marker en body), waf-1020,
#     drop (transporte rechazado), timeout (curl exit 28), ok, unknown.
#   - El camino end-to-end usa 127.0.0.1:1 (puerto cerrado, rechazo local instantáneo) y
#     CRW_URL=127.0.0.1:1, así que no hay red externa ni dependencia del entorno.
# Correr desde la raíz del repo: bash tests/scripts/test-fetch-diagnose.sh
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DIAG="$REPO/scripts/fetch-diagnose.sh"
SELF="$REPO/tests/scripts/test-fetch-diagnose.sh"

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT

# Nada de estado/cache dentro del worktree.
export XDG_STATE_HOME="$FIX/state"
export XDG_CACHE_HOME="$FIX/cache"
export FETCH_DIAGNOSE_TIMEOUT=5
export FETCH_DIAGNOSE_CONNECT_TIMEOUT=2
# CRW a un puerto cerrado: la sonda queda en crw:null sin depender de si CRW está levantado.
export CRW_URL="http://127.0.0.1:1"
export CRW_TIMEOUT=2
unset FETCH_CACHE_DIR 2>/dev/null || true

OUT=""
ERR=""
CODE=0
capture() { # corre "$@" desde la raíz del repo, guarda OUT/ERR/CODE
  local errf="$FIX/.stderr"
  CODE=0
  OUT="$( cd "$REPO" && "$@" 2>"$errf" )" || CODE=$?
  ERR="$(cat "$errf")"
}

contains() { # $1=haystack $2=needle $3=label
  if grep -qF -- "$2" <<<"$1"; then ok "$3"; else bad "$3 (missing: $2)"; fi
}

# ---------------------------------------------------------------- (a) syntax
for f in "$DIAG" "$SELF"; do
  if bash -n "$f" 2>/dev/null; then ok "bash -n $(basename "$f")"; else bad "bash -n $(basename "$f")"; fi
done
[ -x "$DIAG" ] && ok "fetch-diagnose.sh is executable" || bad "fetch-diagnose.sh is not executable"

# ------------------------------------------------------- (b) classify fixtures
# Un fixture de headers + body por clase. Las fixtures imitan lo que devuelve Cloudflare
# en cada muro; el body siempre incluye un SENTINEL que JAMÁS debe salir en la salida.
SENTINEL="SENTINEL-BODY-MUST-NOT-LEAK"

printf 'HTTP/2 403\r\nserver: cloudflare\r\ncf-ray: 8a1b2c3d4e5f-AMS\r\ncontent-type: text/html\r\n\r\n' \
  > "$FIX/h.1010"
printf '<html><head><title>Access denied</title></head><body><h1>Error</h1><p>%s</p><p>error code: 1010</p></body></html>' \
  "$SENTINEL" > "$FIX/b.1010"

printf 'HTTP/2 403\r\nserver: cloudflare\r\ncf-mitigated: challenge\r\n\r\n' > "$FIX/h.cfmit"
printf '<html><head><title>Just a moment...</title></head><body><div id="challenge-running">%s</div></body></html>' \
  "$SENTINEL" > "$FIX/b.cfmit"

printf 'HTTP/2 503\r\nserver: cloudflare\r\n\r\n' > "$FIX/h.marker"
printf '<html><head><title>Attention Required! | Cloudflare</title></head><body>%s</body></html>' \
  "$SENTINEL" > "$FIX/b.marker"

printf 'HTTP/2 403\r\nserver: cloudflare\r\n\r\n' > "$FIX/h.1020"
printf '<html><body><p>%s</p><p>error code: 1020</p></body></html>' "$SENTINEL" > "$FIX/b.1020"

printf 'HTTP/2 200\r\nserver: nginx\r\ncontent-type: text/html\r\n\r\n' > "$FIX/h.ok"
printf '<html><body><h1>docs</h1><p>%s</p></body></html>' "$SENTINEL" > "$FIX/b.ok"

printf '' > "$FIX/h.empty"
printf '' > "$FIX/b.empty"

printf 'HTTP/2 301\r\nserver: nginx\r\nlocation: https://example.test/\r\n\r\n' > "$FIX/h.301"
printf '<html><body>moved %s</body></html>' "$SENTINEL" > "$FIX/b.301"

CLS=""
CFERR=""
NOTES=""
classify_case() { # $1=headers $2=body $3=curl_exit $4=http_code -> CLS/CFERR/NOTES
  local out
  # shellcheck disable=SC1090 # el source es dinámico ($DIAG) y el propósito es exponer classify
  out="$( ( . "$DIAG"; classify "$1" "$2" "$3" "$4" ) 2>/dev/null )" || out=""
  CLS=""; CFERR=""; NOTES=""
  IFS='|' read -r CLS CFERR NOTES <<<"$out" || true
}

classify_case "$FIX/h.1010" "$FIX/b.1010" 0 403
[ "$CLS" = "fingerprint-1010" ] && ok "classify: body 1010 -> fingerprint-1010" \
  || bad "classify: body 1010 -> fingerprint-1010 (got '${CLS:-<empty>}')"
[ "$CFERR" = "1010" ] && ok "classify: fingerprint-1010 reports cf_error=1010" \
  || bad "classify: fingerprint-1010 reports cf_error=1010 (got '${CFERR:-<empty>}')"

classify_case "$FIX/h.cfmit" "$FIX/b.cfmit" 0 403
[ "$CLS" = "challenge" ] && ok "classify: cf-mitigated header -> challenge" \
  || bad "classify: cf-mitigated header -> challenge (got '${CLS:-<empty>}')"
if grep -qF "cf-mitigated header present" <<<"$NOTES"; then
  ok "classify: challenge notes name the cf-mitigated header"
else
  bad "classify: challenge notes name the cf-mitigated header (got: ${NOTES:-<empty>})"
fi

classify_case "$FIX/h.marker" "$FIX/b.marker" 0 503
[ "$CLS" = "challenge" ] && ok "classify: 'Attention Required' body marker -> challenge" \
  || bad "classify: 'Attention Required' body marker -> challenge (got '${CLS:-<empty>}')"

classify_case "$FIX/h.1020" "$FIX/b.1020" 0 403
[ "$CLS" = "waf-1020" ] && ok "classify: body 1020 -> waf-1020" \
  || bad "classify: body 1020 -> waf-1020 (got '${CLS:-<empty>}')"
[ "$CFERR" = "1020" ] && ok "classify: waf-1020 reports cf_error=1020" \
  || bad "classify: waf-1020 reports cf_error=1020 (got '${CFERR:-<empty>}')"

classify_case "$FIX/h.ok" "$FIX/b.ok" 0 200
[ "$CLS" = "ok" ] && ok "classify: 200 without markers -> ok" \
  || bad "classify: 200 without markers -> ok (got '${CLS:-<empty>}')"

classify_case "$FIX/h.empty" "$FIX/b.empty" 7 000
[ "$CLS" = "drop" ] && ok "classify: refused connection (curl 7) -> drop" \
  || bad "classify: refused connection (curl 7) -> drop (got '${CLS:-<empty>}')"

classify_case "$FIX/h.empty" "$FIX/b.empty" 28 000
[ "$CLS" = "timeout" ] && ok "classify: curl exit 28 -> timeout" \
  || bad "classify: curl exit 28 -> timeout (got '${CLS:-<empty>}')"

classify_case "$FIX/h.301" "$FIX/b.301" 0 301
[ "$CLS" = "unknown" ] && ok "classify: 301 without markers -> unknown" \
  || bad "classify: 301 without markers -> unknown (got '${CLS:-<empty>}')"
if grep -qF "301" <<<"$NOTES"; then
  ok "classify: unknown notes carry the http code"
else
  bad "classify: unknown notes carry the http code (got: ${NOTES:-<empty>})"
fi

# El body jamás sale: ni entero, ni en las notes, ni en el cf_error.
leaked=0
for case_pair in "h.1010 b.1010 0 403" "h.cfmit b.cfmit 0 403" "h.marker b.marker 0 503" \
                 "h.1020 b.1020 0 403" "h.ok b.ok 0 200" "h.301 b.301 0 301"; do
  # shellcheck disable=SC2086 # split deliberado de la tabla de casos
  set -- $case_pair
  classify_case "$FIX/$1" "$FIX/$2" "$3" "$4"
  if grep -qF "$SENTINEL" <<<"$CLS$CFERR$NOTES"; then leaked=1; fi
done
if [ "$leaked" -eq 0 ]; then
  ok "classify never echoes body content (markers only)"
else
  bad "classify never echoes body content (markers only)"
fi

# ------------------------------------------------------- (c) CLI contract
capture env -u CRW_URL bash "$DIAG" --help
if [ "$CODE" -eq 0 ] && grep -qF "usage:" <<<"$ERR"; then
  ok "--help exits 0 with usage"
else
  bad "--help exits 0 with usage (exit $CODE)"
fi

capture env -u CRW_URL bash "$DIAG"
if [ "$CODE" -eq 2 ] && grep -qF "usage:" <<<"$ERR"; then
  ok "missing URLs exits 2 with usage"
else
  bad "missing URLs exits 2 with usage (exit $CODE)"
fi

capture bash "$DIAG" --dry-run https://a.test/docs https://b.test/x
if [ "$CODE" -eq 0 ]; then ok "--dry-run exits 0"; else bad "--dry-run exits 0 (exit $CODE)"; fi
contains "$OUT" "dry-run" "--dry-run prints the dry-run banner"
contains "$OUT" "target: https://a.test/docs" "--dry-run lists the first target"
contains "$OUT" "target: https://b.test/x" "--dry-run lists the second target"
if grep -qF '"wall_class"' <<<"$OUT"; then
  bad "--dry-run emits no diagnostic JSON (network-free listing)"
else
  ok "--dry-run emits no diagnostic JSON (network-free listing)"
fi

# ------------------------------------- (d) end-to-end against a closed port
capture bash "$DIAG" "http://127.0.0.1:1/"
if [ "$CODE" -eq 0 ]; then
  ok "unreachable host still exits 0 (diagnosis never fails)"
else
  bad "unreachable host still exits 0 (exit $CODE)"
fi
if jq -e . >/dev/null 2>&1 <<<"$OUT"; then ok "one JSON line on stdout"; else bad "one JSON line on stdout"; fi
if jq -e '.wall_class == "drop"' >/dev/null 2>&1 <<<"$OUT"; then
  ok "closed port classifies as drop"
else
  bad "closed port classifies as drop (got: ${OUT:-<empty>})"
fi
if jq -e '.reachable == false and .http_code == "000" and .cf_error == null and .cf_mitigated == null' \
    >/dev/null 2>&1 <<<"$OUT"; then
  ok "closed port reports reachable=false, http_code 000, null CF fields"
else
  bad "closed port reports reachable=false, http_code 000, null CF fields (got: ${OUT:-<empty>})"
fi
if jq -e '.crw == null' >/dev/null 2>&1 <<<"$OUT"; then
  ok "CRW that does not answer yields crw:null (best-effort, not a failure)"
else
  bad "CRW that does not answer yields crw:null (got: ${OUT:-<empty>})"
fi

capture bash "$DIAG" "http://127.0.0.1:1/a" "http://127.0.0.1:1/b"
[ "$CODE" -eq 0 ] && ok "two targets exit 0" || bad "two targets exit 0 (exit $CODE)"
if [ "$(wc -l <<<"$OUT")" -eq 2 ]; then
  ok "one JSON line per target (2 targets -> 2 lines)"
else
  bad "one JSON line per target (2 targets -> 2 lines, got $(wc -l <<<"$OUT"))"
fi
if jq -s -e 'length == 2 and all(.[]; has("url") and has("reachable") and has("http_code")
      and has("cf_mitigated") and has("server") and has("cf_error") and has("wall_class")
      and has("notes") and has("crw"))' >/dev/null 2>&1 <<<"$OUT"; then
  ok "every line carries the full diagnosis schema"
else
  bad "every line carries the full diagnosis schema (got: ${OUT:-<empty>})"
fi

echo "RESULT: $FAIL failed, $PASS passed"
[ "$FAIL" -eq 0 ]
