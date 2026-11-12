# ODD: qbittorrent ns-migration into media

Status: Active. Branch `feat/qbittorrent-ns-migration` from `forgejo/main`. Delivery: `ask-on-risk`.
Worktree: `~/workspaces/homelab.feat-qbit-ns-mig`. Read this file until `## Log` before any edit.

## Specs

- **S1** (user verbatim): "creo que debemos continuar y completar qbittorrent operations, hagamos eso"
- **S2** (user verbatim): "Migrar qBit a media" (slice elegido; desbloquea Navidrome sin compra VPN)
- **S3** (dependency, `odd/tasks/navidrome.md:4-7`): "Depends on: D2 (landed as `feat/qbittorrent-d2-single-mount`), `feat/prowlarr` merged (`media` ns exists), ns-migration of qBit into `media`, seed of `media/music`."
- **S4** (existing branch reality): `feat/qbittorrent-ns-migration` tip `4f7fba15` = move `apps/qbittorrent/*` → `apps/media/qbittorrent/*` + ADR-117 + ESO remoteRefs repoint to `k8s/media/qbittorrent`; `feat/qbittorrent-ns-migration-v2` empty (tip `19706609`); `main` still pins `namespace: qbittorrent` in `apps/qbittorrent/base/kustomization.yaml:8`.
- **S5** (doc-home gap): `apps/media/base/kustomization.yaml:4-7` says qBit "keeps its own namespace until a slice migrates it (not decided)" — girar a citado L0.5 antes del PR.

## Tasks

- [x] T1 — Doc-home (S5): already satisfied in branch (`apps/media/base/kustomization.yaml` cites L0.5/ADR-114); verified 2026-11-12, no edit needed.
- [ ] T2 — Merge `forgejo/main` into branch, resolve conflicts (S4): route inline; shared branch → merge only, never rebase (update-strategy rule 4). Conflict candidates: `apps/kustomization.yaml`, `apps/qbittorrent/base/{kustomization,networking/cnp}.yaml` (deleted in branch, modified in main by airvpn-prep T2/T3), `pf-update.py` rename-target, `docs/adr/117-*`, `docs/adr/INDEX.md`. Commit: TBD
- [ ] T3 — Verify manifests + ESO pairing names-only (S4): route inline; commit: n/a (verification)
- [ ] T4 — Push + PR via `gt`, retire empty `-v2` (S4): route inline; commit: TBD
- [ ] T5 — L1-L4 checks + base-integrity + ADR gate if touched (S4-S5): route inline; commit: with T4

## Log

- L1 (user verbatim): "hay un worktre de navidrome? quuiero continuar con su deployment"
- L2 (user verbatim): "creo que debemos continuar y completar qbittorrent operations, hagamos eso"
- L3 (user choice): "Migrar qBit a media"
- L4 (2026-11-12): branch `feat/qbittorrent-ns-migration` ahead 3 (`cb535f18` move, `6c51e446` ADR-117, `4f7fba15` ESO repoint), behind 94 vs `forgejo/main`; D2 single-mount + airvpn-prep #411 already in `main`; purchase slice stays out of scope.
- L5 (2026-11-12, scout qui-placement): merge `forgejo/main` into the branch CONFLICTS — qui (adopted post-fork) lives in ns `qbittorrent` whose Namespace object the branch deletes. Standards already decide: ADR-117:62 (per-app namespaces rejected), ADR-117:28 (move torrent plane into `media`), arr-stack-standards L0.5 (single `media` ns); qui is unnamed = genuine gap. qui's hard reason (PVC locality) now argues FOR `media`; its comments are stale (ADR-045 mis-cited — real single-owner rule is ADR-066 CRDs-only; "reversible in one move" moment is now). Recommendation: B (qui moves to `media`). Must-fix either way: qBit CNP `ingress: []` denies qui→qBit 8080; `check-namespaces.sh` fails on qui CNP dead-ns peer. Awaiting user verdict A/B before resolving the merge.

- L6 (2026-11-12, T2 merge resolution, verdict B executed): merge forgejo/main into branch. Ports from main: pf-update.py identical (staged as rename-target add), configMapGenerator qbittorrent-pf-update with namespace media, 1637/UDP lane additive next to 51820. qui moved apps/qui/{base,production} -> apps/media/qui/{base,production}; ns refs to media; ESO record k8s/media/qui (human broker + converge BEFORE merge); qBit URLs to qbittorrent.media.svc.cluster.local; qBit CNP ingress lane qui->8080 added. Deleted: apps/qbittorrent/base/{kustomization,networking/cnp}.yaml (superseded). Root: single ./media/production/ line.

- L7 (2026-11-12, T2 gates): kustomize 193/193 (fixed ReferenceGrant id collision: qui's grant renamed allow-internal-gateway-qui — prowlarr already owns that name in ns media), kubeconform 1734 valid/0 invalid, values-subset OK, namespaces PASS, ADR PASS, vocabulary clean. Human precondition BEFORE merge: broker k8s/media/qui contract entry + `mise run bao:converge` (SESSION_SECRET first).

- L8 (2026-11-12, T4/T5 evidence): merge commits a8b759f0 (conflict resolution + qui move, signed) + e1698d7a (prowlarr probes re-sync, signed); pushed 6c51e446..e1698d7a to forgejo. PR #396 retitled/rebodied, state open, mergeable yes, 13 checks pending. ESO pairing: qBit remoteRef k8s/media/qbittorrent in-branch since 4f7fba15; qui k8s/media/qui = human precondition (broker + converge + audit BEFORE merge). v2 NOT retired: live worktree at ../homelab.feat-qbit-ns-mig-v2 holds the branch (no remote ref) — human-owned cleanup.

- L9 (2026-11-12, contract ceremony DONE): broker accepted both payloads (qui random:b64-32 — adopt refused correctly, old record empty; qbit adopt declared, old values absent so purchase slice seeds them). Human removed the 2 stale `namespace: qbittorrent` payloads. Gates: validate-secrets-contract PASS, audit offline 0/0, audit --live 0 errors (+3 adopt-alias INFO warnings). Live records exist: k8s/media/qui (v1, value generated), k8s/media/qbittorrent (v1, pre-existing 13:35Z — owner to confirm). ESO sync itself proves post-merge (Flux), not here.
