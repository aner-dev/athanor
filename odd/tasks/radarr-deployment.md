# ODD: Radarr movies-first deployment + TRaSH procedure

Status: Active. Date: 2026-11-13.
Branch `feat/radarr-envelope` (base `forgejo/main`); the earlier doc-only branch `feat/radarr-deployment` is superseded — see L2.
Lane: live (envelope verified on the cluster by effect: API key, root folder, storage invariants; local validators L1-L3; k3d only if CNP shape demands it).
Worktree: `~/workspaces/homelab.feat-radarr-envelope` (registered). Fresh session: read until `## Log` before any edit.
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

- **S9** (TRaSH vehicle, DECIDED 2026-11-15 by the operator): "D1: si , JSon vendorizado + script." The quality profile and Custom Format JSONs are **vendored in the repo** with their provenance (source URL + retrieval date) in the file header, and applied by a `mise run radarr:profiles` script against Radarr's API — idempotent, offline, and the diff is the review surface. Recyclarr was considered and rejected: it fetches its templates over HTTPS, so under the current FQDN egress defect it would be a pod that can never populate anything, and it adds a workload for a job a script does. Click-ops was rejected because nothing verifies it and it rots silently.

## Tasks

- [ ] T0 — Radarr envelope. Route: `apps/media/radarr/{base,production}` + entry in `apps/media/production/kustomization.yaml`. Specs: S4, S6.
- [ ] T1 — TRaSH procedure as code. Route: quality profiles + CF JSON + naming doc distilled from TRaSH Guides (cite source pages), movies-first 5-pelis list recorded. Specs: S1, S3, S5.
- [ ] T2 — Idle acceptance. Route: indexers synced via Prowlarr, wanted visible, queue empty, no grabs; CNP/route green. Specs: S2, S7.
- [ ] T3 — Docs + close + PR. Route: README (idle-until-VPN, movies-first ROI), pending-ops update, fresh-session review, push + `gt` PR (human unlock), merge from `gt` PR only. Record SHAs in Log.

## Checks (every task)

`validate-yaml.sh` (L1) → `validate-kustomize.sh` (L2) → `validate-kubeconform.sh` (L3) → `check-values-subset.sh` GATE → `validate-secrets-contract.sh` + `bao:audit` → `check-base-integrity.sh --base forgejo/main --all` pre-push → `check-odd-plan.sh` on this doc. `git commit -S -s`, no `Co-Authored-By`.

## Log

- L1 — 2026-11-13 (parent session): branch cut from `forgejo/main`; scope envelope+TRaSH-procedure, zero downloads pre-VPN; Jellyfin L4 downstream untouched; manga/comics research runs in parent (different shape, not *arr). Fresh session executes T0→T3.

- L2 — 2026-11-15 (lane moved, and three decisions opened): the doc arrived here alone on the old branch, so this lane was cut fresh from `forgejo/main` and the doc commit was cherry-picked (signature re-applied: a cherry-pick alone does not carry GPG). Base integrity PASS; slice so far 34 authored lines. Rationalisation against the current tree: the envelope mold is app-agnostic and already proven by Lidarr (single `/data` mount with no subPath — `dev=2048` and an identical inode measured across `/data/torrents/complete` and `/data/media/music`; `/config` on `longhorn-strict-local` with the ADR-098 keep annotation and a per-app recurring-job group), and the Prowlarr peer half has a written precedent at `apps/media/base/networking/cnp.yaml:167-181` (Prowlarr pushes the indexer sync into the library manager; reciprocal ingress half lives in the app). **Three decisions are open and belong to the operator, not to momentum**: (D1) how TRaSH is applied — vendored profile/CF JSON plus a `mise` apply script, a Recyclarr CronJob, or click-ops with a recorded checklist — noting Recyclarr fetches its templates over HTTPS, i.e. it would be dead on arrival under the FQDN defect; (D2) whether T2's indexer-sync acceptance is deferred, since Prowlarr cannot sync anything until the datapath hand-off lands; (D3) whether the additive peer halves go into the Prowlarr CCNP and the qBittorrent CNP despite S4's "NO qBit changes (frozen)" — Cilium admits a connection only when both ends allow, so without them Radarr is born `POLICY_DENIED`. What CAN be proven with zero metadata egress: envelope health, the contract-generated API key, root-folder creation, the storage invariants, and the quality profile plus Custom Formats applied through Radarr's own API.
- L3 — 2026-11-15 (D1 closed, and the scope of "what Radarr is" clarified): D1 decided in favour of **vendored JSON + an apply script** (S9). D2 and D3 are still open. One consequence worth recording because it removes work rather than adding it: unlike music, movies carry no embedded metadata worth rewriting, so the tag-ownership problem that forced the Beets design (retagging rewrites the inode, which breaks the seed) **does not exist here** — Radarr is the only writer of the library and it never needs a second tag tool.

- L4 — 2026-11-15 (research closed, and it lives outside this repo): the cinema metadata/enrichment research is written and curated in the personal vault at `~/pkm/anexos/fuentes-cine/` (index + five documents: Letterboxd discarded, Picard-analogues rejected, the curated critical/scientific source research, the DuckDB harness, and the arr-stack implications). Two conclusions bind this lane. **(1) Nothing writes metadata inside `/data/media`** — rewriting a file to embed tags creates a new inode and orphans the seeded torrent, which is the exact invariant measured in L16 (`dev=2048`, identical inode, link count 2); Jellyfin resolves metadata from sidecars and TMDB, so the write buys nothing. **(2) Radarr is blind without TMDB**, so "Radarr cannot find the movie" is a question about the FQDN egress plane, not about Radarr configuration — record that as the first diagnostic step. Nothing here changes a manifest, a CNP or a contract: the knowledge layer stays in the vault, and the library keeps files plus identity. Sonarr stays out of scope: TV adds nothing to a movies-first ROI and its acceptance is blocked by the same defect.
