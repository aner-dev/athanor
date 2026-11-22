# T1-T2: storage and resource documentation

Covered specs: S1, S2, S3, S4. Branch `docs/miniflux-storage-resources` from `forgejo/main` `465d683b6`.

## Change

`apps/miniflux/base/README.md` now contains:

- **Storage strategy and rationale**: Miniflux is stateless with state in PostgreSQL; CNPG is mandatory because PostgreSQL is an input requirement and the repo's canonical lane, sqlite is reserved for small single-writer control-plane state, `longhorn-postgres` 5Gi data + 3Gi WAL follows the linkding precedent, and the missing Barman payload is an explicit deviation rather than a claim of compliance.
- **Resource management**: authored requests/limits for `miniflux` and `miniflux-gost`, no declared CNPG resources, and measured CPU/working-set numbers from vmsingle with exact queries, timestamp and the unhealthy-app caveat.
- Removal of the stale `miniflux/v2` / `PENDING_DIGEST` claims now that PR #800 pinned `miniflux/miniflux:2.3.5` by digest.

## Evidence

- Lane commit: `fdefecb6004a614cab97ebcfc3af75818cbfbbd2` (%G?=G).
- Docs commit: `9b7302e166c40d22f01c0e1d8dd8a51b1be9b24c` (%G?=G).
- `git diff --check`: clean.
- `scripts/check-doc-links.sh`: 8 findings, none in `apps/miniflux/base/README.md`. All 8 are pre-existing dead references in unrelated files under `docs/`; the checker reported `baseline 0 | NEW 8`, so this is repo debt, not introduced here. This gate must be recorded red in the PR body and must not be claimed as green.
- `scripts/check-adr.sh`: n/a, no ADR changed.

## Out of scope

No manifest, live cluster or secret change. Resource numbers will be re-measured after the DB ingress path is fixed and feed polling reaches steady state.
