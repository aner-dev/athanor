# ODD: Radarr movies-first deployment + TRaSH procedure

Status: Active. Date: 2026-11-13.
Branch `feat/radarr-deployment` (base `forgejo/main`).
Lane: instant (local validators L1-L3; k3d only if CNP changes demand it; no live cluster).
Worktree: `~/workspaces/homelab.feat-radarr-deployment` (registered). Fresh session: read until `## Log` before any edit.
Scope: Radarr stable envelope + TRaSH-guided quality procedure, movies-first (5 pelis ROI). NO downloads until VPN month. NO Sonarr/Bazarr/Jellyfin changes (their lanes own them). NO qBit changes (frozen).
TDD: disabled (manifests/docs; verify by effect). Delivery: `ask-on-risk`.

## Specs

- **S1** (decided, `arr-stack-first-deployment.md`): movies-first — Radarr before Sonarr; 5-pelis ROI proves the chain (Prowlarr → Radarr → qBit → import → Jellyfin L4). Unlike Lidarr, TRaSH Guides EXIST for Radarr/Sonarr (`trash-guides-principles.md` + upstream) — distill, don't invent.
- **S2** (roles): Prowlarr syncs indexers (level `Add and Remove Only`, movie categories in test); Radarr = library manager: monitors movies, grabs to qBit category `radarr-movies`, imports, renames. Radarr owns its root folder; externals via Manual Import only.
- **S3** (quality, TRaSH order): file-size → naming → profiles → Custom Formats. CF score algebra (-10000 avoids, 10000 sentinel), quality > CFs, naming prevents loops. Profiles + CFs as code (JSON export in repo), not prose.
- **S4** (envelope mold): `apps/media/qbittorrent/base/helm-release.yaml:374-384` — single `/data` mount (subPath triple = EXDEV), `568:568`+`fsGroup`+`umask 002`, `/config` on `longhorn-strict-local` + recurring-job-group label. Namespace `media` (ADR-114 family). Chartless app-template per ADR-113; image `lscr.io/linuxserver/radarr` tag+digest pinned at authoring (same pattern as Prowlarr `apps/media/base/helm-release.yaml`).
- **S5** (naming): TRaSH naming prevents import loops; Jellyfin downstream reads the same layout (coordinate with L4 later, don't break it).
- **S6** (secrets): names only, never values; ESO `radarr-<responsibility>` closed vocabulary; T0 click-ops + README unless ESO required (authoring decision, reading contract.yaml directly).
- **S7** (idle ethics): zero downloads pre-VPN; acceptance = envelope healthy, indexers synced, wanted listed, nothing grabbed. Failed-download handling (SAB/NZB vs torrent-manual) documented in procedure for the VPN day.
- **S8** (downstream): Jellyfin L4 consumes Radarr's library later; this slice doesn't touch Jellyfin.

## Tasks

- [ ] T0 — Radarr envelope. Route: `apps/media/radarr/{base,production}` + entry in `apps/media/production/kustomization.yaml`. Specs: S4, S6.
- [ ] T1 — TRaSH procedure as code. Route: quality profiles + CF JSON + naming doc distilled from TRaSH Guides (cite source pages), movies-first 5-pelis list recorded. Specs: S1, S3, S5.
- [ ] T2 — Idle acceptance. Route: indexers synced via Prowlarr, wanted visible, queue empty, no grabs; CNP/route green. Specs: S2, S7.
- [ ] T3 — Docs + close + PR. Route: README (idle-until-VPN, movies-first ROI), pending-ops update, fresh-session review, push + `gt` PR (human unlock), merge from `gt` PR only. Record SHAs in Log.

## Checks (every task)

`validate-yaml.sh` (L1) → `validate-kustomize.sh` (L2) → `validate-kubeconform.sh` (L3) → `check-values-subset.sh` GATE → `validate-secrets-contract.sh` + `bao:audit` → `check-base-integrity.sh --base forgejo/main --all` pre-push → `check-odd-plan.sh` on this doc. `git commit -S -s`, no `Co-Authored-By`.

## Log

- L1 — 2026-11-13 (parent session): branch cut from `forgejo/main`; scope envelope+TRaSH-procedure, zero downloads pre-VPN; Jellyfin L4 downstream untouched; manga/comics research runs in parent (different shape, not *arr). Fresh session executes T0→T3.
