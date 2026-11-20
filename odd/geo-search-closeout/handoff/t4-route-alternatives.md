# Handoff T4 — Valhalla alternatives and turn-by-turn in the viewer

Date: 2026-11-20. Route: inline parent + one bounded writer for `viewer-config.yaml`; lane `disposable-full`.

## What landed

- `apps/tiles/base/networking/viewer-config.yaml` now requests `alternates: MAX_ALTERNATES` (2) from Valhalla, accepts `alternates[].trip`, and draws primary + alternates as separate GeoJSON layers (`route-<i>` / `route-line-<i>`) with a three-color palette and distinct widths.
- `#route-info` renders one row per route: `más rápida` for the primary and `alternativa <i>` for each alternate, with km and duration. `#route-steps` renders the primary trip's `legs[0].maneuvers` instructions.
- At T4, `setArmed(false)` cleared every route layer/source and the step list; after the T7 merge into the typed A/B viewer this reset is owned by `clearRoutes()` in the typed submit path. The CORS-simple `text/plain;charset=UTF-8` POST and the existing probe/Photon/Nominatim code are untouched.
- `tests/scripts/test-tiles-route-alternatives.sh` is the structural RED/GREEN guard.

## Evidence

RED before the edit: 13 failures, including no `alternates` in the body, ignored `payload.alternates`, single `route-line` layer and no `más rápida` label (exit 1).

GREEN after the edit (parent re-ran all three):

```
PASS: Valhalla alternates and turn-by-turn are exposed in the viewer
PASS: mutable assets revalidate, probe exists, Photon and Nominatim intact
PASS: one ACAO per origin, set on geocode and owned by Photon on suggest
```

`mise exec -- yq '.' apps/tiles/base/networking/viewer-config.yaml` parsed (740 lines) and `node --check` on the extracted `app.js` exited 0. Static checks only: no browser or cluster rendering was exercised in this lane.

## What this does and does not answer

It answers “¿hay otra ruta?”: up to two real Valhalla alternatives are requested and drawn, and turn-by-turn instructions are visible. It does not add isochrones, via-points, traffic or a Google Maps-style draggable route — those remain product decisions, not bugs in the deployed stack.
