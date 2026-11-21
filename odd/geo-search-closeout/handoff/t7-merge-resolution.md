# Handoff T7 — PR #757 merged first, #755 incorporated by merge

Date: 2026-11-20. Route: inline parent + one bounded writer for the conflicted viewer; lane `disposable-full`.

## What happened

The human decided PR #757 (`feat/maps-typed-ab`) merges first. It landed as
`forgejo/main = f3495f873` with implementation commit `ae39ed088`. The peer
session froze its branch and made no further tiles/geo changes.

This branch was already pushed and had an upstream
(`forgejo/fix/geo-search-closeout` at `4ad272f24`), so it is **shared**:
`docs/conventions/update-strategy.md` rule 4 forbids rewriting it. I fetched
`forgejo`, showed `git rev-parse @{u}` as evidence, and used
`git merge --no-ff forgejo/main` — never a rebase.

## Conflict resolution

`apps/tiles/base/networking/viewer-config.yaml` had seven conflict regions. The
writer combined both features instead of choosing a side:

- from #757: typed origin/destination inputs, `geocodeAddress`, shortest/fastest
  mode, `costing_options`, A/B pins and `fitBounds`;
- from #755: single-ACAO CORS fix context, no-cache/probe, `#route-steps`,
  `renderSteps`, alternate-route layers with swatches, and cache-buster.

Final `wireRoute` uses the typed form only, calls Valhalla with BOTH
`alternates: 2` and the mode's `costing_options`, returns
`{ primary, alternates }`, draws every returned trip, and renders maneuvers for
the primary route. Cache-buster is `/app.js?v=typed-alts`;
`tests/scripts/test-tiles-route-alternatives.sh` was updated to pin it and reject
the stale `probe`/`typed-ab` tokens.

Merge commit: `f65bef23c` — `merge(forgejo/main): incorporate typed A/B viewer before geo closeout`.

## Evidence after merge

- Focused guards: CORS, cache/probe and alternatives all PASS.
- `validate-changed.sh forgejo/main`: L2/L3 PASS (14 resources valid).
- `check-adr.sh --base forgejo/main`: PASS 7/7.
- `check-odd-plan.sh odd/tasks/geo-search-closeout.md`: PASS 1/FAIL 0.
- `testing:workload -- odd/geo-search-closeout/testing-plan.md`: FILLED.
- `yq` parse + `node --check` on embedded `app.js`: PASS.

The k3d/browser envelope is still INCOMPLETE for the same environment reason:
no cgroup delegation in this session. No merge of PR #755 was performed.
