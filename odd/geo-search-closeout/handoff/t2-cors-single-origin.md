# Handoff T2 — single ACAO on the geocode route

Date: 2026-11-20. Route: inline (parent), lane `disposable-full`.

## What landed

- `apps/geocode/base/networking/route-http.yaml`: the viewer origin is now a
  `ResponseHeaderModifier.set` instead of `add`; the stale comment claiming
  Nominatim sets no CORS headers was replaced with the measured reason.
  Methods/headers/Vary modifiers and the `nominatim:8080` backend are untouched.
- `tests/scripts/test-geo-cors-single-origin.sh`: static guard asserting exactly
  one ACAO declaration in the geocode route, that it lives under `set`, that the
  viewer origin and the rest of the CORS/backend contract survive, and that the
  suggest route still leaves ACAO to Photon's `-cors-origin`.

## Evidence

RED before the edit:

```
FAIL: geocode ACAO is under 'add' — Nominatim already emits *, so 'add' produces two values and the browser reports NetworkError (use 'set')
exit=1
```

GREEN after the edit:

```
ok: geocode ACAO is a single 'set' to the viewer origin; backend and CORS methods intact
ok: suggest HTTPRoute has no ACAO modifier; Photon owns its CORS header
PASS: one ACAO per origin, set on geocode and owned by Photon on suggest
exit=0
```

`mise exec -- yq '.' apps/geocode/base/networking/route-http.yaml` parses clean.

## Why this shape

Nominatim 5.3.3 emits `Access-Control-Allow-Origin: *` by default. Adding the exact
origin in the gateway produced two values; browsers reject that as a CORS failure
surfaced to the UI as `NetworkError when attempting to fetch resource.` Setting the
origin replaces the wildcard with one value and keeps the browser-side origin pin.
