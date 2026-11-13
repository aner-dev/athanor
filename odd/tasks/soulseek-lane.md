# ODD: feat/soulseek-lane — slskd + soularr idle (Lidarr loop waits L3b)

Status: Active. Branch: `feat/soulseek-lane` (base `forgejo/main`).
Worktree: `~/workspaces/homelab.feat-soulseek-lane` (registered). Fresh session starts here: read this file until `## Log` before any edit.
Lane: pure k8s envelopes, NO downloads (ethics: never P2P without VPN — paid month not bought). Full wanted→import loop waits L3b Lidarr; this slice lands idle-but-healthy.
TDD: disabled (manifests/docs; verify by effect). Delivery: `ask-on-risk`.

## Specs (self-contained; research lives in `feat/navidrome` until merged)

- S1 (decided, memo ACCEPTED 2026-11-13): bridge = **soularr** (`mrusse/soularr`, script por intervalo `SCRIPT_INTERVAL`, `DownloadedAlbumsScan` + poll ≤3600s); Lidarr **stable**; Tubifarry deferred (nightly + Codec Tinker sin backup); aurral OPEN deep-analysis running in parent session (replacement candidate, not slice scope).
- S2 (slskd): daemon + UI + API `/api/v0` (`X-API-Key`, roles+CIDR, JWT alt), Swagger flag `feature.swagger`, `/metrics`, webhooks; image `slskd/slskd` tag+digest from registry at authoring (ghcr sighting unverified — verify); state `/app` PVC `longhorn-strict-local` + `keep`; share-cache `disk` if node tight (~512Mi–1Gi, ceiling 2Gi); `soulseek.listen_port` static **50300**; websockets/SignalR → proxy must `Upgrade`; NO `X-Forwarded-For` support (auth/IPs at edge, not CIDR-behind-ingress); VPN integration optional and does NOT route traffic.
- S3 (soularr): needs slskd (URL + API key `readwrite`+) AND Lidarr API (wanted) — Lidarr absent in this slice → soularr lands configured, acceptance is config+reachability, loop stays pending. Requires same UID/GID + shared view of slskd download dir (same PVC/`fsGroup`); `run.sh` guard skips overlapping runs silently (monitorear).
- S4 (identity/network, per ADR-113/085): chartless app-template; `568:568`+`fsGroup`+`UMASK 002`+`Recreate`+probes; UI/API routes `*.athanor.local` internal-gateway/websecure; CNP ingress fromEntities ingress + family lane; **egress OPEN QUESTION (T1)**: Soulseek peer transfers go to arbitrary IPs/ports (unlike Navidrome DNS-only) — resolve CNP egress story at authoring (documented decision, no silent wide-open).
- S5 (scope): NO downloads, NO VPN wiring for traffic (idle until paid month), NO Lidarr manifests (L3b lane owns them), NO YouTube/stream-ripper backends, NO Codec Tinker anywhere, secrets via ESO/contract (Soulseek creds + API keys — names only, never values).
- S6 (ADR follow-up): engines A-vs-B (soularr accepted) gets an ADR via `adr-author` (ADR-053/055 + INDEX atómico) — task T5, not inline prose.

## Tasks

- [ ] T0 — slskd envelope: `apps/media/slskd/base/` (helm-release pinned, storage `/app`, networking route+cnp, README). Checks L1-L3 + values-subset + secrets-contract.
- [ ] T1 — Egress decision (authoring, documented): peer-transfer egress vs default-deny. Options on table, decision recorded in T1 log + CNP. No wide-open without written reason.
- [ ] T2 — soularr envelope: `apps/media/soularr/base/` (image verified at authoring, `SCRIPT_INTERVAL`, shared PVC view, Lidarr URL placeholder pointing at future L3b, README with idle semantics). Checks L1-L3 + gates.
- [ ] T3 — Idle acceptance (post-merge, NO downloads): slskd API `/swagger` + `/metrics` reachable on LAN/Tailnet; queue empty; soularr logs show clean skip (no Lidarr = no wanted, no crash-loop); hardlink probe unaffected.
- [ ] T4 — Docs: README per app (idle-until-VPN, loop-waits-L3b, no-download ethics line); lane recorded in pending-ops (gap: loop pending L3b + VPN month).
- [ ] T5 — ADR engines via `adr-author` + close + PR (fresh-session review; push/`gt` PR need human unlock; merge from `gt` PR only). Record SHAs in Log.

## Checks (every task)

kustomize L1 → kubeconform L2/L3 → `check-values-subset.sh` GATE → `validate-secrets-contract.sh` → `check-base-integrity.sh --base forgejo/main` pre-push. Probes on real endpoints. `git commit -S -s`, no `Co-Authored-By`.

## References (read before manifests)

- Skills: `workload-decision-review` (WHAT), `app-template-workload` + `helmrelease-baseline`, `design-cilium-policy` (CNP + T1 egress), `k3d-local-dev` if needed, `adr-author` (T5), `torrent-plane` (soulseek notes), `arr-music` (import split, L3b-owned).
- Molds: `apps/media/qui/base/networking/`; sibling lane `feat/navidrome` docs (soulseek-lane.md, lidarr-pipeline.md, memo Q1Q2Q3 — copy verbatim specs from §S2/S3 above if that branch is unavailable; do not invent).
- Standards: `storage-management.md`, `kustomize-overlays.md`, ADR-113/085, `torrent-provider-criteria.md` (N/A to Soulseek users, note it).

## Log

- L1 — 2026-11-13 (parent session): branch cut from `forgejo/main`; scope idle-by-ethics; aurral deep-analysis runs in parent (Q3 OPEN, out of slice); ADR engines pending T5. Fresh session executes T0→T5. No VPN, no downloads, no Lidarr manifests in this slice.
