# Audiobookshelf (spoken library)

`audiobookshelf.athanor.local` → ABS 2.38.0, internal gateway only, native
login (no Authelia in v1 — OIDC wiring is a future lane).

## Layout

- `/config` — own PVC `longhorn-strict-local` 2Gi (sqlite: users, libraries,
  listening progress). Daily snapshot + weekly S3 backup (`storage/`).
- `/audiobooks`, `/podcasts` — subPaths RW of the family claim
  `qbittorrent-data` (fed by the youtube-vendor audio-only preset).
- Probes on `GET /ping`. No `/metrics` in v1 (declared absence).

## v1 boundaries (deliberate, all reversible with new authorization)

- NO external metadata providers and NO podcast RSS auto-download → no world
  egress (CNP has no egress lanes). The library is fed locally with NFO.
- Native auth, single catch-all route rule, no header strips (nothing trusted).
- Scans: ABS scans on start; batch off-peak. No scheduled scan wired.

## Preconditions (human/ops, before first start)

1. `media/audiobooks` and `media/podcasts` exist in `qbittorrent-data`,
   owned 568:568.
2. Imperative Longhorn Volume label enrolling the /config volume in the
   `audiobookshelf` group (labels on the PVC do NOT propagate — measured).
3. Create the admin user in the UI; the progress poller (T9) needs its token
   via the host-plane (OpenBao), never in the repo.

## Follow-ups (recorded, never silent)

- OIDC/ext-auth wiring (route edge-split like navidrome).
- Egress lanes if a metadata provider or RSS download is ever enabled.
- `values-review` render at PR time (owner skill).
