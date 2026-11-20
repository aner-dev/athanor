# Handoff T3 — viewer cache policy and service probe

Date: 2026-11-20. Route: inline (parent), lane `disposable-full`.

## What landed

- `apps/tiles/base/networking/nginx-config.yaml`: exact locations for `/app.js`,
  `/index.html` and `/` now send `Cache-Control: no-cache`; the `/fonts/` range
  keeps its immutable cache. The root location retains the PMTiles CORS headers.
- `apps/tiles/base/networking/viewer-config.yaml`: added the “Probar servicios”
  button, `#probe-out` region, dark-mode styles and `wireProbe()`. The probe GETs
  `ROUTING + "/status"` and `GEOCODE + "/status"` with `cache: "no-store"`, so a
  failure is network/DNS/origin and never a preflight artifact.
- Photon autosuggest (`SUGGEST`, `fromPhoton`, `/api`) and the Nominatim submit
  path survived; this was the point of porting instead of replacing the viewer.
- `tests/scripts/test-tiles-viewer-cache-and-probe.sh`: static guard for all of
  the above, including the negative assertion that no cache rule leaks onto glyphs.

## Evidence

RED before the edit: nine failures, including `viewer has no 'Probar servicios'
button` and `nginx location /app.js lacks Cache-Control no-cache` (exit 1).

GREEN after the edit:

```
ok: app.js, index.html and / revalidate instead of blind browser reuse
ok: probe is present and Photon + Nominatim search survived the merge
PASS: mutable assets revalidate, probe exists, Photon and Nominatim intact
exit=0
```

Both ConfigMaps parse with `mise exec -- yq '.'`.

## Why this shape

The residual `fix/tiles-service-probe` branch predates Photon autosuggest: taking
its whole viewer would have silently removed a shipped feature. The useful parts
(cache policy + in-page probe) were ported into the current viewer instead.
