#!/usr/bin/env bash
# tests/scripts/test-geo-cors-single-origin.sh
#
# Static regression guard for the tiles search bar `NetworkError` (2026-11-20).
#
# The browser rejects a response with two Access-Control-Allow-Origin values.
# Nominatim 5.3.3 emits `access-control-allow-origin: *` by default
# (NOMINATIM_CORS_NOACCESSCONTROL=yes), so the gateway MUST replace that value
# with the exact viewer origin (`set:`), not append a second one (`add:`).
# Photon already sets its own ACAO with `-cors-origin`, so the suggest route
# must keep having no ACAO ResponseHeaderModifier at all.
#
# This is a static check by design: no cluster, no kubeconfig, no browser.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GEO_ROUTE="${GEO_ROUTE:-$ROOT/apps/geocode/base/networking/route-http.yaml}"
SUGGEST_ROUTE="${SUGGEST_ROUTE:-$ROOT/apps/suggest/base/networking/route-http.yaml}"

fail() { echo "FAIL: $*" >&2; FAILED=1; }
ok()   { echo "ok: $*"; }
FAILED=0

for f in "$GEO_ROUTE" "$SUGGEST_ROUTE"; do
  [ -f "$f" ] || { echo "FAIL: missing $f" >&2; exit 1; }
done

# Comments explain intent; matching them would make prose indistinguishable
# from the key coming back. Strip comments and blank lines before asserting.
code() { sed 's/[[:space:]]*#.*//' "$1" | sed '/^[[:space:]]*$/d'; }

geo="$(code "$GEO_ROUTE")"
suggest="$(code "$SUGGEST_ROUTE")"

# --- 1. geocode: exactly one ACAO, and it is a `set`, never an `add` --------
count="$(printf '%s\n' "$geo" | grep -c 'Access-Control-Allow-Origin')"
[ "$count" -eq 1 ] \
  || fail "geocode HTTPRoute has $count Access-Control-Allow-Origin declarations; expected exactly 1"

section="$(printf '%s\n' "$geo" | awk '
  /^[[:space:]]*(set|add):[[:space:]]*$/ { section=$1; sub(":", "", section) }
  /Access-Control-Allow-Origin/ { print section; exit }
')"
[ "$section" = "set" ] \
  || fail "geocode ACAO is under '${section:-no modifier}' — Nominatim already emits *, so 'add' produces two values and the browser reports NetworkError (use 'set')"

printf '%s\n' "$geo" | grep -q 'value: "https://tiles.athanor.local"' \
  || fail "geocode ACAO no longer pins the viewer origin https://tiles.athanor.local"

# --- 2. the rest of the CORS contract and the backend stay intact ----------
printf '%s\n' "$geo" | grep -q 'Access-Control-Allow-Methods' \
  || fail "geocode HTTPRoute lost Access-Control-Allow-Methods"
printf '%s\n' "$geo" | grep -q 'Vary' \
  || fail "geocode HTTPRoute lost the Vary: Origin modifier"
printf '%s\n' "$geo" | grep -q 'name: nominatim' \
  || fail "geocode HTTPRoute lost its nominatim backendRef"
printf '%s\n' "$geo" | grep -q 'port: 8080' \
  || fail "geocode HTTPRoute lost the nominatim :8080 backend port"
if [ "$section" = "set" ]; then
  ok "geocode ACAO is a single 'set' to the viewer origin; backend and CORS methods intact"
fi

# --- 3. suggest: Photon owns its ACAO; the gateway must not add another ----
if printf '%s\n' "$suggest" | grep -q 'Access-Control-Allow-Origin'; then
  fail "suggest HTTPRoute adds an ACAO header — Photon already sets one via -cors-origin; this is the duplicate-origin bug we just fixed on geocode"
else
  ok "suggest HTTPRoute has no ACAO modifier; Photon owns its CORS header"
fi
printf '%s\n' "$suggest" | grep -q 'name: photon' \
  || fail "suggest HTTPRoute lost its photon backendRef"
printf '%s\n' "$suggest" | grep -q 'port: 2322' \
  || fail "suggest HTTPRoute lost the photon :2322 backend port"

if [ "$FAILED" -ne 0 ]; then
  echo "FAIL: geo CORS headers are not in the single-origin shape — see odd/tasks/geo-search-closeout.md L2" >&2
  exit 1
fi
echo "PASS: one ACAO per origin, set on geocode and owned by Photon on suggest"
