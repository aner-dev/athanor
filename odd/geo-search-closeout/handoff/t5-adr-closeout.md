# Handoff T5 — ADR-132 capability closeout

Date: 2026-11-20. Route: inline parent + one bounded writer for the two ADR files; lane `disposable-full`.

## What landed

- `docs/adr/132-decloud-geo-stack.md`: content added while the ADR was still
  `Proposed`, then `Status` flipped to `Accepted` with a `Last Reviewed:
  2026-11-20` line; original `Date:` and Technical Domain preserved. The Decision
  table now marks Tiles, Labels, Search/geocode and Routing as shipped/current and
  Imagery as Phase 3 / not started. Decisions, alternatives and both debt notes
  are untouched.
- New `## Current capability matrix (2026-11-20)` and `## Feature-parity answer`:
  search, routing with up to two alternates and maneuver lists are shipped;
  isochrones are service-only; via-points/traffic/draggable routes/Google-style
  ranking are out of scope; OSM-the-data is distinct from openstreetmap.org, whose
  simple A→B routing is delegated to FOSS engines.
- `docs/adr/INDEX.md`: the single ADR-132 row mirrors Accepted; no other row changed.

## Evidence

`bash scripts/check-adr.sh --base forgejo/main` → exit 0, all checks 1–7 OK over
130 ADR files and 128 INDEX rows, including INDEX-vs-file consistency and base
collision. Parent re-ran the same command and inspected the two-file diff.

## Why this order

The adr-author skill forbids rewriting Accepted content, so the capability
sections were added before the status flip. No supersession exists, so the INDEX
chain section needed no edit; only the row status and notes moved.
