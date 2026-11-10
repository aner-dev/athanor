# Arr-stack pending operations analysis — hard gaps + skill backlog

Status: Active analysis. Base: `forgejo/main` @ session 2026-11-10. Companion: `docs/guides/trash-guides-principles.md` (theory), `docs/guides/arr-stack-standards.md` (shapes L0→L4).
Scope: What is missing/blocked in the arr-stack today + what to seed as agentic skills now vs after usage. No secret values.

## A. Hard gaps (observed, file:line)

Reference implementation today: only `apps/qbittorrent/` is LIVE (`apps/kustomization.yaml:24`). Zero manifests for sonarr/radarr/prowlarr/lidarr/bazarr/jellyfin/navidrome/recyclarr.

1. **PF incomplete — CLOSED 2026-11-10** — `pf-update` now POSTs `setPreferences` over loopback (stdlib urllib, `listen_port` + `random_port`/`upnp` false, 45s retry). Verify `bypass_local_auth` for localhost on first live reconcile.
2. **RecurringJob group — CLOSED 2026-11-10** — `apps/qbittorrent/base/storage/recurring-jobs.yaml` (daily snapshot retain 7 + weekly S3 backup retain 4, group `qbittorrent`, `longhorn-system`) wired pin-free from `production/kustomization.yaml` as a direct file resource (never through base's namespace pin). Single-volume tradeoff noted in-file: snapshots cover incomplete/ too until a cleanup cron lands.
3. **No Recyclarr / Guide-Sync, no quality-as-code, no naming-as-code** — TRaSH naming/quality only as prose (`arr-stack-standards.md:28-31`, `arr-movies-series/SKILL.md:17-20`). Nothing executable, nothing diffable.
4. **No VPN provider / credentials** — gluetun placeholder (`helm-release.yaml:56-63`), egress deferred (`cnp.yaml:44-60`). Stack idle by design (kill-switch without provider = no internet). Blocks any real download test.
5. **No consumers / internal routes** — no Jellyfin/Navidrome, no Gateway/HTTPRoute `*.athanor.local` for media. L4 unstarted.
6. **L0.5 namespace inconsistency** — `docs/guides/arr-stack-storage-strategy.md:73-82` declares single `media` ns DECIDED + migration of `qbittorrent-data`, but `:84-89` lists it Open and `apps/qbittorrent/base/namespace.yaml:4` still uses `qbittorrent`. No `media` ns in `infrastructure/`.
7. **ADR-114 not indexed — CLOSED 2026-11-10** — row added to `docs/adr/INDEX.md` Storage table (`check-adr.sh` PASS, 7/7).
8. **Vocabulary gap — CLOSED 2026-11-10** — `torrent-plane` / `media-stack` / `media-library` added as proposed terms to `ubiquitous-language.md`.
9. **Observability gap** — no `/metrics` declared nor absence-README for qbittorrent; no VMServiceScrape/VMRule for the stack.
10. **Capacity without model** — no RAM/CPU calc for full family (Prowlarr+Radarr+Sonarr+Lidarr+Jellyfin+Bazarr) vs `hardware-limits.md` (≤8000m/≤28Gi, ≤6000m/≤16GiB per workload, 810 GB disk).
11. **Lidarr/Bazarr sourcing gap** — TRaSH has no Lidarr guides and Bazarr scoring only (`trash-guides-principles.md: §8`). Davo's + `wiki.servarr.com` / `wiki.bazarr.media` not yet distilled into athanor procedure.

Live-cluster state NOT verified (no `kubectl` in this pass; adoption evidence is `apps/kustomization.yaml:24` only). Contract payload convergence (`secrets/contract.yaml:558`) unknown.

## B. Skill backlog — seed now + refine with usage (ambas)

Verdict on Q2: **ambas**. Seed now what is already known-greenfield (TRaSH automation, Prowlarr SSOT, troubleshooting triad), keep them `Proposed` until real usage promotes them. Usage will surface the functional gaps no doc can predict (PF edge cases, import-failed PUID/PGID, indexer capabilities, Beets/Lidarr split friction).

Seed now (T-tasks, Proposed):

- **T1 `arr-trash-apply`** — TRaSH-as-code lane: diff real profile/naming/CF vs recommended (`trash_compare_profile/trash_compare_naming` contract from `mcp-arr`), apply via Recyclarr/Guide-Sync CronJob, verify gate (hardlink check + Minimum-Score gate). Greenfield: nobody does apply/diff/verify as ordered procedure.
- **T2 `arr-prowlarr-ssot`** — indexer ownership: Add-and-Remove-Only vs Full Sync decision, sync verification, download-client boundary (Prowlarr does NOT sync clients). Depends on `qbitrr-jackett.md` verdict.
- **T3 `arr-triage`** — symptom→service→fix table (stuck 100%, no results, path-not-exist, import-failed, 403 mount, PF reset on DOWN). Pattern from `ddnetters/arr-media-stack`, reconciled against Servarr `openapi.json`.
- **T4 `arr-secrets-bridge`** — replace all `.env/export KEY=` patterns with OpenBao/ESO reads. Blocks every other skill on credential hygiene.
- **T5 vocabulary + ADR-114 close** — add arr/media terms to `ubiquitous-language.md`, index ADR-114, resolve `media` ns contradiction. Doc-only, unblocks L2+ slices.

After first usage (promote on evidence):

- **T6 `arr-music-split`** — extend `arr-music/SKILL.md` with Beets-writer vs Lidarr-mover friction observed in real imports (Write Tags, import.move/copy, work/mb_workid classical path).
- **T7 `arr-capacity`** — real RAM/CPU + 810 GB fit model once family is deployed (feeds `capacity-analyst` skill).
- **T8 `arr-observability`** — VMServiceScrape/VMRule or absence-READMEs once `/metrics` surface is probed live.

## C. Suggested slice order (from standards)

`data (L0 fix gaps 2+6) → torrent-plane PF (gap 1) + VPN creds (gap 4) → prowlarr (T2) → radarr movies-first (T1) → jellyfin L4 (gap 5)`; Sonarr/Lidarr/Navidrome fase 2 cookie-cutter. Each slice closes its gap + carries its tests/docs per work-unit commit.

## D. Next step

1. Close doc-only gaps (7+8) + decide `media` ns (6).
2. Fix PF POST (1) + add RecurringJob (2) — both small, understood, inline-able.
3. Seed T1–T5 as Proposed skills inheriting `trash-guides-principles.md`, promote T6–T8 only on usage evidence.
