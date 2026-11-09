# ODD: feat/qbittorrent-server — L0 /data + L1 torrent-plane (gluetun + qBit)

Status: Active. Branch: `feat/qbittorrent-server` (stack: ex-`feat/arr-stack` #350 merged; base now `forgejo/main`).
Lane: `k3d-local-dev` for pre-merge validation if manifests touch CNP/Gateway edges; qBit has NO HTTPRoute so lane is namespace+CNP+storage only.
TDD: disabled (manifests/shell/docs; verify by effect, never invent RED). Delivery: `ask-on-risk`.
Worktree: `~/workspaces/homelab.feat-qbittorrent-server` (registered). Read this file until `## Log` before any edit.

## Specs

- S1 (goal, user verbatim): "quiero desplegar jellyfin y navidrome, pero, al menos un 'proto-infra' del 'arr stack' es el requisito previo cierto? o podria deploy jellyfin y descargar manual 5 pelis torrent para ROI de tiempo de uso?" → Verdict: Jellyfin movies-first with 5 manual movies for ROI; full *arr is phase 2.
- S2 (scope slice, user verbatim): "ok, pero no hay patrones fundamentales y bases arquitetonicas-funcionales que debamos pensar para TODO el arr stack quiza? ... quiza debemos hacer un 'feat/qbittorrent-server' antes que cualquier 'feat/arr'. eso pensé" → Verdict: L0 invariants first, then L1 `feat/qbittorrent-server` (gluetun+qBit) before any `feat/*arr`. This branch IS that slice.
- S3 (storage DECIDED): single PVC `longhorn-media-retain` (replica 1, xfs, Retain, allowVolumeExpansion) with `subPath: incomplete/ + complete/ + media/`; per-app sqlite on `longhorn-strict-local` apart; `incomplete/` no backup + qBit/cron cleanup, `complete/` snapshots only, `media/` Retain + snapshots. UID:GID `568:568` + `fsGroup` + `umask 002`. Never `local-path-delete` for primary data.
- S4 (exposure DECIDED): Tailnet + LAN for consumers only; `*arr`/qBit get NO HTTPRoute (Tailnet-only/port-forward). Roku uses `http://jellyfin.athanor.local` (port 80), never `https` (private CA not installable on RokuOS). DNS: DHCP → Blocky `.242`, wildcard `*.athanor.local → .241` verified live with `dig @.242`.
- S5 (VPN): NOT paid yet. gluetun deploys anyway in blocking mode (firewall kill-switch, no VPN = no internet) — stack stays deployed idle per burst model. Re-verify monthly-ticket price + PF docs immediately before buying; do NOT buy annual upfront.
- S6 (vehicle HARD CONSTRAINT, ADR-113): no vendor chart → bjw-s app-template (shared OCI pin); CNP NEVER from values (`check-values-subset` GATE); identity per ADR-085 (`extraSelectorLabels` on ≥5.3.0); CNP standalone molde ntfy; DNS inherited via `ccnp-global-dns-egress`.
- S7 (explicit NON-goals for this slice): NO qBitrr (parallel searcher, burns API hits), NO Jackett as base (Prowlarr is L2 SSOT; Generic Torznab only if a tracker is missing), NO autobrr/cross-seed now, NO VueTorrent/qui now (stock WebUI ships; qbit_manage is a LATER L1.5 slice). Prowlarr does NOT sync download clients — qBit is configured per *arr later.
- S8 (secrets): values never in git. VPN creds + qBit auth go via `secret/data/k8s/<ns>/...` contract entry (human applies with `secret-contract-proposal` block) → `mise run bao:converge` → `ExternalSecret` → `bao:audit --live`. SOPS never under `apps/`.

## Tasks

- [ ] T1 — Namespace + labels + CNP. Files: `apps/qbittorrent/base/namespace.yaml` (labels: `network-zone: apps`, `metrics-scrape`, `s3-client` if needed, `gateway` NONE, PSS restricted), `apps/qbittorrent/base/networking/cnp.yaml` (default-deny, gateway-Envoy ingress NOT needed — no route; egress world ONLY what qBit needs + DNS inherited, never `:53` explicit). Checks: L1 signal exit 0; L2 values-subset GATE pass; L3 kubeconform valid.
- [ ] T2 — `/data` PVC. Files: `apps/qbittorrent/base/storage/pvc-data.yaml` (`longhorn-media-retain`, size per growth headroom on 810GB `/home`, `allowVolumeExpansion: true`, own recurring-job group, never `default`). Checks: storage class from SSOT (never bare), L1-L3 green.
- [ ] T3 — HelmRelease app-template: gluetun sidecar (`NET_ADMIN`, `VPN_TYPE: wireguard`, `FIREWALL_INPUT_PORTS` for probes, `FIREWALL_OUTBOUND_SUBNETS` not overlapping tunnel, `strategy: Recreate` + `postStart ip rule del table 51820`) + qBit main (pinned image, UID/GID 568, probes on real WebUI endpoint + `PROBE EXEMPTION` only if headless) + port-forward sidecar reading `/tmp/gluetun/forwarded_port` via `emptyDir`. `VPN_PORT_FORWARDING_LISTENING_PORTS` FORBIDDEN with torrent clients. Checks: `helm show values` at pin for every key; schema-checked; L1-L3 green; values-review per key.
- [ ] T4 — Secret contract proposal (human applies). Output: YAML block for `secrets/contract.yaml` (VPN creds: provider config; qBit auth) + `ExternalSecret` manifest shape (names/refs only). Agent NEVER writes `secrets/contract.yaml`. Checks: `bao:converge` + `bao:audit --live` by human; names match `remoteRef.key: k8s/qbittorrent/...`.
- [ ] T5 — Verify by effect + PR. Live (post-merge lane rules apply; this slice is pre-merge so: k3d-local-dev disposable validation OR defer live curl to post-merge): qBit WebUI answers `http` on Service; kill-switch proven (no VPN = no egress); hardlink probe dir shared. Then PR with template body-file, L1 signal + L2/L3 evidence pasted, fresh-session review, merge from `gt` PR.

## Checks applicable to every task

`scripts/validate-kustomize.sh` (L1 signal, exit 0) → `scripts/validate-kubeconform.sh` (L2/L3, 0 invalid) → `check-values-subset.sh` GATE (no `networkpolicies` key anywhere) → `check-adr.sh` only if `docs/adr/**` touched. Priority: stateful pods `app-stateful`. Probes on real endpoints. Image tag pinned exact (+digest where OCI supports). No `Co-Authored-By`, every commit `git commit -S -s`.

## References (read before writing manifests)

- `docs/guides/arr-stack-standards.md` (L0→L4 dense, slice order) — in `main` via #350.
- `docs/conventions/chart-vehicle.md` + ADR-113 (vehicle doctrine) — in `main` via #351.
- Skills: `torrent-plane` (L1 traps), `workload-decision-review` (Chart vehicle row), `design-cilium-policy` (CNP), `bao-operator` + `secret-contract-proposal` (secret shape, human applies), `app-template-workload` + `helmrelease-baseline` (values + envelope), `k3d-local-dev` (disposable validation).
- Research (this branch): `docs/research/qbitrr-jackett.md` (why NOT qBitrr/Jackett now), `docs/research/qbittorrent-ui.md` (stock WebUI now).
- Standards: `storage-management.md` Q2e, `hardware-limits.md` (≤8000m/28Gi), `external-secrets-contract.md` (ADR-088), `kustomize-overlays.md` (base=shape).

## Log

- L1 — User verbatim (2026-11-09): "crea el ODD de exec en qbittorrent que ejecuto en sesionn fresca, vos tenes mucho contexto ya". Context: parent session holds full arr-stack census (storage/CNP/VPN/PKI episodes, PRs #350/#351/#353 merged). Fresh session starts cold: read this file until Log + listed references, then execute T1→T5 in order. T4 needs human hands (contract apply + VPN purchase pending). Approved scope: branch `feat/qbittorrent-server`, worktree `~/workspaces/homelab.feat-qbittorrent-server`.
