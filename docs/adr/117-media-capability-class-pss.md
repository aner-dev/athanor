# ADR-117: Capability-Class Privileged for the Media Namespace

- **Status:** Proposed
- **Date:** 2026-11-11
- **Deciders:** Aner
- **Technical Domain:** Security / PSS

## Context

L0.5 puts the whole arr family in one `media` namespace (PVC locality:
a claim cannot be mounted cross-namespace, ADR-114). The torrent plane
(gluetun) needs `NET_ADMIN` plus root uid plus writable rootfs — live-proven
post-#373/#374. PSS levels are namespace-wide, so one container's cap add
sets the admission level for every pod in the namespace. `media` currently
enforces `baseline` (`apps/media/base/namespace.yaml`), which the gluetun
pod violates at admission (`FailedCreate`, proven live).

All documented privileged precedents in-repo are *node-access* class
(hostPath/hostNetwork: longhorn, node-exporter, otel-collector, velero,
forgejo-runner). Gluetun is the first *capability-class* case: one cap add,
no node access. The rules describe only the first class, which is why #364
was discovered live rather than reviewed. There is no PSS ADR and no PSS
CI gate (`namespace-label-contract.md` excludes `pod-security.kubernetes.io/*`;
no script validates it).

## Decision

Move the torrent plane into `media` and set `media` to `enforce:
privileged` + `warn: restricted` (the existing qbittorrent pattern keeps
per-admission visibility of the stricter level's violations). Record
capability-class privileged (NET_ADMIN, no node access) as the second
justified privileged class alongside node-access. gluetun stays exactly as
scoped today: `drop ALL` + only `NET_ADMIN`, root uid, blocking firewall —
no `privileged: true`, no hostPath, no hostNetwork.

CNP does not substitute this decision: policy sees packets, not admission
(hostPath/hostNetwork/privileged/cap-adds are invisible to it). The
substitute guardrail is a CI gate that fails on `hostPath` / `hostNetwork` /
`hostPID` / `hostIPC` / `privileged: true` / `hostPort` anywhere under
`apps/media/` (pre-merge, not runtime — the repo has no policy engine by
explicit non-goal).

## Consequences

- No admission-time barrier remains for the 7 future family charts
  (Prowlarr/Radarr/Sonarr/Lidarr/Bazarr/Jellyfin/Navidrome); the CI gate is
  the only guardrail, and it is pre-merge, not runtime.
- `docs/testing/security-cadence.md` K01 must be reworded or it becomes a
  false claim for the media family.
- Rejected: keeping qBit in its own namespace (breaks ADR-114 — PVCs don't
  cross namespaces; RWX second volume breaks hardlinks; static-PV/NFS
  contraptions are unverified), plane-split proxy (fail-open kill-switch,
  unverified UDP path), dropping NET_ADMIN (deletes the real containment to
  satisfy an admission guardrail — inverted).
- Residual: the containment protecting the pod is gluetun's netfilter, whose
  mechanism is unproven until VPN purchase (S5); and a future second reason
  to split the namespace will be storage, not policy (ADR-094's argument).

## Considered Options

- `media` to `privileged` + `warn: restricted` + CI gate: adopted.
- Per-app namespaces: rejected — ADR-114 forbids (PVC locality + hardlinks).
- Proxy plane-split: rejected — fail-open, unverified.
- Drop the cap: rejected — removes real containment.

## Related ADRs

- ADR-094 (one level per namespace; Proposed, observability-scoped)
- ADR-114 (single shared `/data`, rejects per-ns PVC)
- ADR-032 (SOPS boundary; unrelated, cited to keep the secrets lane out)
