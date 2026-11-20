#!/usr/bin/env bash
# tests/scripts/test-tiles-route-alternatives.sh
#
# Structural guard for the route UI closeout (2026-11-20): the viewer must ask
# Valhalla for alternate routes, draw every returned route, and show the
# turn-by-turn maneuvers of the primary trip. Valhalla already supports
# `alternates` (0..3) with `alternates[].trip` in the response; the gap was in
# the browser, not in the routing service.
#
# Static check by design: no cluster, no browser, no kubeconfig.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VIEWER="${VIEWER_CONFIG:-$ROOT/apps/tiles/base/networking/viewer-config.yaml}"

fail() { echo "FAIL: $*" >&2; FAILED=1; }
ok()   { echo "ok: $*"; }
FAILED=0

[ -f "$VIEWER" ] || { echo "FAIL: missing $VIEWER" >&2; exit 1; }
code() { sed 's/[[:space:]]*#.*//' "$1" | sed '/^[[:space:]]*$/d'; }
view="$(code "$VIEWER")"

# --- 1. the request asks for alternates ------------------------------------
printf '%s\n' "$view" | grep -q 'const MAX_ALTERNATES = 2' \
  || fail "viewer has no MAX_ALTERNATES=2 cap"
printf '%s\n' "$view" | grep -q 'alternates: MAX_ALTERNATES' \
  || fail "Valhalla /route body does not request alternates"
printf '%s\n' "$view" | grep -q 'payload.alternates' \
  || fail "viewer ignores Valhalla's alternates[] response"

# --- 2. every returned route gets its own rendered layer -------------------
printf '%s\n' "$view" | grep -q 'route-line-' \
  || fail "viewer still draws a single route-line layer"
printf '%s\n' "$view" | grep -q 'ROUTE_COLORS' \
  || fail "no palette distinguishes the primary route from alternates"
printf '%s\n' "$view" | grep -q 'más rápida' \
  || fail "primary route is not labelled as the fastest one"

# --- 3. turn-by-turn instructions are visible ------------------------------
printf '%s\n' "$view" | grep -q 'id="route-steps"' \
  || fail "viewer has no route-steps region for maneuvers"
printf '%s\n' "$view" | grep -q 'function renderSteps' \
  || fail "viewer does not render maneuver instructions"
printf '%s\n' "$view" | grep -q '\.maneuvers' \
  || fail "viewer never reads trip.legs[0].maneuvers"
printf '%s\n' "$view" | grep -q 'm.instruction' \
  || fail "maneuver instruction text is not used"

# --- 4. the cache-buster moved with app.js ---------------------------------
printf '%s\n' "$view" | grep -q '/app.js?v=alts' \
  || fail "app.js cache-buster was not bumped for the alternatives UI"
if printf '%s\n' "$view" | grep -q '/app.js?v=probe'; then
  fail "stale ?v=probe URL survived; browsers would reuse the previous script"
fi

# --- 5. the earlier contracts survive --------------------------------------
printf '%s\n' "$view" | grep -q 'id="probe"' \
  || fail "the service probe was lost while wiring alternatives"
printf '%s\n' "$view" | grep -q 'new URL("/api", SUGGEST)' \
  || fail "Photon autosuggest was lost while wiring alternatives"
printf '%s\n' "$view" | grep -q 'text/plain;charset=UTF-8' \
  || fail "the CORS-simple routing POST header was lost"

if [ "$FAILED" -eq 0 ]; then
  ok "alternates are requested, drawn and summarized; maneuvers render"
fi

if [ "$FAILED" -ne 0 ]; then
  echo "FAIL: route alternatives UI is incomplete — see odd/tasks/geo-search-closeout.md L3" >&2
  exit 1
fi
echo "PASS: Valhalla alternates and turn-by-turn are exposed in the viewer"
