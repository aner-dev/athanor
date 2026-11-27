# T2: RSS retention research

Covered specs: S1-S5. Branch `docs/miniflux-rss-retention` from `forgejo/main` `825b79544`.

## Deliverable

`docs/research/miniflux-rss-retention.md` is answer-first and states the verdict immediately: with upstream defaults there is no multi-year accumulation of RSS entries, so no weekly/monthly DB wipe is justified. It documents:

- exact cleanup defaults (60d read, 180d unread, 24h frequency, 10000 batch, 30d sessions), `-1` opt-out and `miniflux -run-cleanup-tasks`;
- physical `DELETE` plus tombstone `INSERT`, survival of starred/shared entries, no per-feed retention, and `EntryDate=max-age:30d` as pre-ingest filtering;
- a bounded steady-state model (about 180 days of ingest plus starred/shared, tombstones, icons and sessions), with upstream size anecdotes explicitly labelled as anecdotes;
- local state: no `CLEANUP_*` overrides, 5Gi+3Gi sizing, missing Barman/off-site backup, and no prior retention decision;
- a measurement checklist because vmsingle has only `scrape_*` metadata for job `miniflux` today, with a 50%-of-5Gi trigger;
- delete/prune authorization doctrine from `AGENTS.md:62` and ADR-115 §4.

`docs/research/INDEX.md` gained one newest-first row in "Other research". No other file was touched.

## Evidence

- Lane commit: `06cede196131d484ecff5957e41e0b8728514c7f` (%G?=G).
- Research commit: `a140c0b73adb235595567d7cb21e16eff96b0ebb` (%G?=G).
- `git diff --check`: clean.
- `scripts/check-doc-links.sh`: 8 findings before and after, all pre-existing in unrelated `docs/` files; no new finding from either edited file. The checker exits 1 because its baseline is empty, not because of this change.
- `scripts/check-odd-plan.sh`: PASS.

## Out of scope

No manifest, cluster, secret or data mutation. The research explicitly refuses to authorize a wipe.
