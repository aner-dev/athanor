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
printf '%s\n' "$view" | grep -Fq '/app.js?v=typed-alts' \
  || fail "app.js cache-buster is not /app.js?v=typed-alts"
if printf '%s\n' "$view" | grep -Fq '/app.js?v=probe'; then
  fail "stale ?v=probe URL survived; browsers would reuse the previous script"
fi
if printf '%s\n' "$view" | grep -Fq '/app.js?v=typed-ab'; then
  fail "stale ?v=typed-ab URL survived; browsers would reuse the previous script"
fi

# --- 5. the earlier contracts survive --------------------------------------
printf '%s\n' "$view" | grep -q 'id="probe"' \
  || fail "the service probe was lost while wiring alternatives"
printf '%s\n' "$view" | grep -q 'new URL("/api", SUGGEST)' \
  || fail "Photon autosuggest was lost while wiring alternatives"
printf '%s\n' "$view" | grep -q 'text/plain;charset=UTF-8' \
  || fail "the CORS-simple routing POST header was lost"

# --- 6. the merge keeps BOTH the typed A/B slice and the alternates slice ---
raw="$(cat "$VIEWER")"
if printf '%s\n' "$raw" | grep -Eq '^(<<<<<<<|=======|>>>>>>>)'; then
  fail "unresolved conflict markers remain in $VIEWER"
fi
for needle in 'id="route-form"' 'id="route-origin"' 'id="route-destination"' \
  'id="route-mode"' 'value="fast"' 'value="shortest"' \
  '.route-fields input, .route-fields select, #route-form button' \
  '.route-fields label'; do
  printf '%s\n' "$raw" | grep -Fq -- "$needle" || fail "typed form lost $needle"
done
printf '%s\n' "$raw" | grep -Fq '#route-info .swatch' \
  || fail "route-info lost its color swatch style"
for needle in 'async function geocodeAddress(q, limit)' \
  'function clearMarkers()' 'function pin(lngLat, color)' \
  'function pointFrom(row)' 'function renderSteps(trip)' \
  'm.instruction' 'wireProbe()'; do
  printf '%s\n' "$view" | grep -Fq -- "$needle" || fail "shared viewer contract lost $needle"
done

has() { printf '%s\n' "$2" | grep -Fq -- "$1"; }
route="$(printf '%s\n' "$view" | awk '/function wireRoute\(map\) \{/{inside=1} inside{print} inside && /^    \}/{exit}')"
route_raw="$(printf '%s\n' "$raw" | awk '/function wireRoute\(map\) \{/{inside=1} inside{print} inside && /^    \}/{exit}')"
[ -n "$route" ] || fail "wireRoute body could not be extracted"
if printf '%s\n' "$route" | grep -Eq 'btn|armed|setArmed|map\.on\("click"'; then
  fail "wireRoute still selects origin/destination by map click instead of typed input"
fi
for needle in 'async function route(from, to, mode)' \
  'alternates: MAX_ALTERNATES' 'costing_options: mode === "shortest"' \
  'function clearRoutes()' 'map.removeLayer(layerId)' 'map.removeSource(sourceId)' \
  'function drawRoutes(primary, alternates, mode)' \
  'const trips = [primary].concat(' \
  'decodePolyline(trip.legs[0].shape, 6)' \
  'ROUTE_COLORS[i % ROUTE_COLORS.length]' \
  'fmtKm(trip.summary.length)' 'fmtDuration(trip.summary.time)' \
  '"más rápida"' '"más corta"' '"alternativa " + i' \
  'renderSteps(primary)' 'map.fitBounds(' \
  'geocodeAddress(originText, 1)' 'geocodeAddress(destText, 1)' \
  'await route(from, to, mode)' 'clearMarkers();' \
  'drawRoutes(result.primary, result.alternates, mode)'; do
  has "$needle" "$route" || fail "wireRoute lost $needle"
done
for needle in 'pin([from.lng, from.lat], "#16a34a")' \
  'pin([to.lng, to.lat], "#dc2626")'; do
  has "$needle" "$route_raw" || fail "submit flow lost $needle"
done

# The submit path must geocode first, then route, clear, draw and pin.
line_of() { printf '%s\n' "$route" | grep -nF -- "$1" | head -1 | cut -d: -f1; }
a="$(line_of 'geocodeAddress(originText, 1)')"
b="$(line_of 'geocodeAddress(destText, 1)')"
r="$(line_of 'await route(from, to, mode)')"
c="$(line_of 'clearMarkers();')"
d="$(line_of 'drawRoutes(result.primary, result.alternates, mode)')"
p="$(line_of 'pin([from.lng, from.lat]')"
prev=0
for n in "$a" "$b" "$r" "$c" "$d" "$p"; do
  case "$n" in
    ''|*[!0-9]*) fail "submit flow does not geocode -> route -> clear -> draw -> pin in order" ;;
    *) [ "$n" -gt "$prev" ] \
         || fail "submit flow does not geocode -> route -> clear -> draw -> pin in order" ;;
  esac
  [ -n "$n" ] && prev="$n"
done

if [ "$FAILED" -eq 0 ]; then
  ok "alternates are requested, drawn and summarized; maneuvers render"
fi

if [ "$FAILED" -ne 0 ]; then
  echo "FAIL: route alternatives UI is incomplete — see odd/tasks/geo-search-closeout.md L3" >&2
  exit 1
fi
echo "PASS: Valhalla alternates and turn-by-turn are exposed in the viewer"
