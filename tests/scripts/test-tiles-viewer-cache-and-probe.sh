#!/usr/bin/env bash
# tests/scripts/test-tiles-viewer-cache-and-probe.sh
#
# Regression guard for the 2026-11-19 "the fix did not reach the browser" and
# "is it the browser or the server?" incidents. app.js/index.html are mutable
# and must revalidate; the viewer must carry an in-page service probe; and the
# Photon autosuggest slice must survive the merge of both (the branch that
# introduced the probe predates autosuggest).
#
# Static check by design: no cluster, no browser, no kubeconfig.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
NGINX="${NGINX_CONFIG:-$ROOT/apps/tiles/base/networking/nginx-config.yaml}"
VIEWER="${VIEWER_CONFIG:-$ROOT/apps/tiles/base/networking/viewer-config.yaml}"

fail() { echo "FAIL: $*" >&2; FAILED=1; }
ok()   { echo "ok: $*"; }
FAILED=0

for f in "$NGINX" "$VIEWER"; do
  [ -f "$f" ] || { echo "FAIL: missing $f" >&2; exit 1; }
done

code() { sed 's/[[:space:]]*#.*//' "$1" | sed '/^[[:space:]]*$/d'; }
ngx="$(code "$NGINX")"
view="$(code "$VIEWER")"

# --- 1. mutable viewer assets revalidate -----------------------------------
for loc in '/app.js' '/index.html' '/'; do
  block="$(printf '%s\n' "$ngx" | awk -v target="location = $loc {" '
    index($0, target) { inside=1 }
    inside { print }
    inside && /^[[:space:]]*}/ { exit }
  ')"
  printf '%s\n' "$block" | grep -q 'Cache-Control "no-cache" always' \
    || fail "nginx location $loc lacks Cache-Control no-cache; a stale app.js makes a deployed fix look broken"
done
if [ "$FAILED" -eq 0 ]; then ok "app.js, index.html and / revalidate instead of blind browser reuse"; fi

# --- 2. glyphs stay immutable (the no-cache carve-out must not leak) -------
printf '%s\n' "$ngx" | grep -q 'location /fonts/' \
  || fail "nginx lost the immutable /fonts/ location"
printf '%s\n' "$ngx" | grep -q 'Cache-Control "public, max-age=31536000, immutable"' \
  || fail "glyph ranges lost their immutable cache header"

# --- 3. the page carries an in-browser service probe -----------------------
printf '%s\n' "$view" | grep -q 'id="probe"' \
  || fail "viewer has no 'Probar servicios' button"
printf '%s\n' "$view" | grep -q 'wireProbe()' \
  || fail "viewer does not call wireProbe()"
printf '%s\n' "$view" | grep -q 'probe-out' \
  || fail "viewer has no probe output region"
printf '%s\n' "$view" | grep -q 'ROUTING + "/status"' \
  || fail "probe does not check Valhalla's /status"
printf '%s\n' "$view" | grep -q 'GEOCODE + "/status"' \
  || fail "probe does not check Nominatim's /status"

# --- 4. the probe merge must not erase Photon or search --------------------
printf '%s\n' "$view" | grep -q 'const SUGGEST = "https://suggest.athanor.local"' \
  || fail "Photon autosuggest was lost while porting the probe"
printf '%s\n' "$view" | grep -q 'function fromPhoton' \
  || fail "Photon-to-Nominatim row adapter was lost"
printf '%s\n' "$view" | grep -q 'new URL("/api", SUGGEST)' \
  || fail "Photon /api prefix request was lost"
printf '%s\n' "$view" | grep -q 'new URL("/search", GEOCODE)' \
  || fail "Nominatim submit search was lost"
printf '%s\n' "$view" | grep -q '/app.js?v=' \
  || fail "app.js URL lost its cache-buster"

if [ "$FAILED" -eq 0 ]; then
  ok "probe is present and Photon + Nominatim search survived the merge"
fi

if [ "$FAILED" -ne 0 ]; then
  echo "FAIL: viewer cache/probe shape is incomplete — see odd/tasks/geo-search-closeout.md L4" >&2
  exit 1
fi
echo "PASS: mutable assets revalidate, probe exists, Photon and Nominatim intact"
