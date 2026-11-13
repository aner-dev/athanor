# ODD: Lidarr L3b deployment + procedure (library manager, stable)

Status: Active. Date: 2026-11-13.
Branch `feat/lidarr-deployment` (base `forgejo/main`).
Lane: instant (local validators L1-L3; k3d only if CNP changes demand it; no live cluster).
Worktree: `~/workspaces/homelab.feat-lidarr-deployment` (registered). Fresh session: read until `## Log` before any edit.
Scope: Lidarr stable envelopes + import procedure + Beets split wiring. NO downloads until VPN month (loop waits VPN). NO qBit/slskd/navidrome changes (their lanes own them).
TDD: disabled (manifests/docs; verify by effect). Delivery: `ask-on-risk`.

## Specs

- **S1** (decided, memo ACCEPTED 2026-11-13): Lidarr **stable** channel (nightly is one-way DB migration; its only prize is plugins, not needed — soularr runs on stable).
- **S2** (roles): Prowlarr = indexer config-plane (sync level `Add and Remove Only`, categories music in indexer test; does NOT sync download clients). Lidarr = library manager: monitors artists/albums, grabs direct to qBit, imports, renames. Full map in research `lidarr-pipeline.md` (`feat/navidrome` branch until merged).
- **S3** (qBit handoff): one category `lidarr-music`; same filesystem download-dir↔root (else copy instead of hardlink — `Remote Path Mappings` only across containers); on client torrent removal the import is lost → pause, never remove; torrent failures are manual (no auto-redownload; `Remove and Blocklist` from queue).
- **S4** (tag-write, Modelo A ACCEPTED): `Write Tags: Never` + hardlink import; scrub OFF; never retag while seeding (rewrites shared inode, poisons seed). Beets owns work-level post-seed (`work`/`mb_workid`/`movement`/composer, Classical Extras + parentwork).
- **S5** (externals): Bandcamp/slskd acquisitions enter via `Wanted → Manual Import` only; never copy into root (bypasses pipeline, Lidarr won't pick up).
- **S6** (quality): Custom Formats exist (ReleaseTitle/ReleaseGroup/IndexerFlag/Source + `Minimum Custom Format Score`, Test Parsing); TRaSH has no Lidarr guides → distill Davo's community guide to own procedure + Min score forcing FLAC. Lossy (`mp3/m4a/ogg/opus`) collapses to `Unknown`.
- **S7** (envelope mold): `apps/media/qbittorrent/base/helm-release.yaml:374-384` — single `/data` mount (subPath triple = EXDEV, live-proven), `568:568`+`fsGroup`+`umask 002`, `/config` on `longhorn-strict-local` + recurring-job-group label. Namespace `media` (ADR-114 family).
- **S8** (secrets): names only, never values; ESO `lidarr-<responsibility>` per `external-secrets-contract.md` (closed vocabulary); T0 is click-ops + README unless an ESO ref is required (author decides at authoring, reading contract.yaml directly).
- **S9** (canary): tail test per `docs/guides/arr-stack-pipeline-canary.md` §1–§3 (copied below so this lane is self-contained): public FLAC fixtures with sha256, `flac -t` gate, import→tags→serve→cleanup, PASS = hash + gate 0 + no-extra-manual-import + verifiable tags + client playback + library unchanged.
- **S10** (open engineering, A2): Beets host undefined (pod/CronJob/off-cluster inbox) — T2 records options + decision, no silent pick.

## Tasks

- [ ] T0 — Lidarr envelope. Route: `apps/media/lidarr/{base,production}` + entry in `apps/media/production/kustomization.yaml`. Specs: S1, S7, S8.
- [ ] T1 — CF + Davo procedure. Route: own procedure doc (Min-score FLAC, release-group MBID search, duration-0/`Type: Unknown` handling, torrent failure loop, metadata-server health check). Specs: S2, S6.
- [ ] T2 — Beets split wiring. Route: `Write Tags: Never` verified + work-level ownership + A2 host decision recorded. Specs: S4, S10.
- [ ] T3 — Canary tail test. Route: fixtures F1/F2 (§S9) through import→tags→serve; record PASS/FAIL per step. Specs: S5, S9.
- [ ] T4 — Docs + close + PR. Route: README (idle-until-VPN, loop-waits-VPN, no-download ethics), pending-ops gap update, fresh-session review, push + `gt` PR (human unlock), merge from `gt` PR only. Record SHAs in Log.

## Checks (every task)

`validate-yaml.sh` (L1) → `validate-kustomize.sh` (L2) → `validate-kubeconform.sh` (L3) → `check-values-subset.sh` GATE → `validate-secrets-contract.sh` + `bao:audit` → `check-base-integrity.sh --base forgejo/main --all` pre-push → `check-odd-plan.sh` on this doc. Probes on real endpoints. `git commit -S -s`, no `Co-Authored-By`.

## Log

- L1 — 2026-11-13 (parent session): branch cut from `forgejo/main`; scope envelopes+procedure, zero downloads pre-VPN; Beets host (A2) left to T2; Davo distillation is T1's job; canary §S9 embedded so the lane never depends on an unmerged branch. Fresh session executes T0→T4.
