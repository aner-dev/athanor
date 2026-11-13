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

## Amendment (2026-11-13): Compensation Stack, Occupants, CI Gate Spec

The Decision above is unchanged (ADR-053 §3). This section records what
compensates for the privileged level, who occupies the namespace, and the
gate the Decision promised at `:30-42` but never specified.

### 1. Compensation stack

Admission no longer bounds pod shape, so five controls carry the blast
radius. Each has an owner and an enforcement point, and none substitutes
another:

| # | Control | Bounds | Authority | Enforced |
|---|---|---|---|---|
| C1 | Workload RBAC floor: own SA in Git, `automountServiceAccountToken: false` on SA and pod, zero bindings by default, token opt-in justified per workload | what the pod's identity may ask the apiserver | ADR-120 | pre-merge review |
| C2 | Per-workload CNP over `ccnp-global-zero-trust-baseline` default-deny, namespace-prefixed selectors | which packets flow | ADR-041 / 061 / 086 | runtime, Cilium datapath |
| C3 | `ResourceQuota` + `LimitRange` per namespace | aggregate consumption: cpu, memory, pods, claims, storage | ADR-120 | admission |
| C4 | Pre-merge `media` gate — the six shapes PSS no longer rejects | privileged/hostPath/hostNetwork/hostPID/hostIPC/hostPort, cap adds, escalation, seccomp | this ADR (spec in §3) | CI, pre-merge |
| C5 | Capability narrowing *inside* the exception: gluetun stays `drop ALL` + only `NET_ADMIN`, uid 0, no `privileged: true`, no hostPath, no hostNetwork; `warn: restricted` keeps the stricter level's violations visible | the privilege actually granted, as opposed to the level the namespace allows | this ADR | admission warning + review |

The three `media` releases also run as root with a writable rootfs and a
fixed cap allowlist (LSIO s6 preinit, `apps/media/base/helm-release.yaml:96-118`;
qbittorrent and qui carry the same mold). That is deliberate and measured,
not an oversight — which is exactly why C1/C3 exist: with shape spent, the
identity and the consumption number are the only bounds Git still owns.

What the stack does **not** cover, stated so nobody infers more: a container
that stays inside its caps can still reach every peer its CNP allows (C2 is
L3/L4 except where L7 rules exist); quota bounds consumption, never the
intent behind it; and the containment protecting the torrent plane remains
gluetun's netfilter, whose mechanism is unproven until the VPN purchase
(Residual, above).

### 2. Occupants

| Occupant | State | Privileged need of its own | Identity |
|---|---|---|---|
| prowlarr | deployed (`apps/media/base/`) | none — plain workload in a privileged namespace | chart-default SA, zero bindings |
| qbittorrent (gluetun + qbit) | deployed (`apps/media/qbittorrent/`) | the exception itself: `NET_ADMIN`, uid 0, writable rootfs on gluetun | chart-default SA, zero bindings |
| qui | deployed (`apps/media/qui/`) | none | chart-default SA, zero bindings |
| audiobookshelf | decided (ADR-121), not deployed | none expected | ADR-120 base shape |
| the remaining family charts named in Consequences (Radarr/Sonarr/Lidarr/Bazarr/Jellyfin/Navidrome) | future | none expected | ADR-120 base shape |

Admission rule for a new occupant: it inherits `privileged` (PSS is
namespace-wide, ADR-094) and must land with C1 + C2 + C4 satisfied. A new
capability requirement is an **amendment to this ADR**, never a values-file
change — that is the failure mode #364 recorded.

### 3. CI gate spec (pointer, not implementation)

Naming hazard resolved first: `scripts/check-media.sh` already exists and
guards `docs/media/` **assets** (SVG/PNG only, 512 KiB cap, well-formedness,
no dangling refs), wired as the `media-signal` job in
`.forgejo/workflows/pr-gate.yaml`. It has nothing to do with the `media`
namespace, so the namespace gate is `scripts/check-media-namespace.sh`.

- **Job:** `media-namespace` in `.forgejo/workflows/pr-gate.yaml`, inserted
after `scrape-contract`, **path-scoped** so it only runs on its own PRs:
diff over `apps/media/`, `docs/adr/117-*`, the gate script, and
`tests/security/media-pss-baseline.yaml`.
- **Shape:** vendored checkout + verbatim `if: failure()` retry; mise setup
`kustomize kubeconform yamllint kube-linter yayamlls yq jq python`; then
`mise exec -- bash scripts/check-media-namespace.sh --baseline tests/security/media-pss-baseline.yaml`.
- **Baseline:** `tests/security/` does not exist yet — creating it belongs
to the gate slice. The baseline ships empty (empty = zero findings) and a
**stale** entry is itself a failure, per the baseline doctrine.
- **Rules:** zero `privileged` / `hostPath` / `hostNetwork` / `hostPID` /
`hostIPC` / `hostPort` anywhere under `apps/media/`; every container
`drop: [ALL]` with `add` a subset of a per-container allowlist; every
controller `allowPrivilegeEscalation: false` + explicit seccomp
`RuntimeDefault`; the namespace keeps `enforce: privileged` + `warn: restricted`;
one SA per workload with `automountServiceAccountToken: false` on SA **and**
pod; zero `Role`/`RoleBinding`/`ClusterRole`/`ClusterRoleBinding` under
`apps/media/`; every HelmRelease has a `networking/cnp.yaml` whose
`endpointSelector` matches that app's kustomize labels with no family-wide
wildcard; `ResourceQuota` + `LimitRange` present with sums under the
recorded ceiling; the HelmRelease set is a subset of the occupancy table in
§2; every `remoteRef.key` starts with `k8s/media/`.
- **Why a parser, not a linter:** `kube-linter` never sees these objects —
`scripts/validate-kubelinter.sh` Phase 0 skips HelmRelease-kind files as
opaque, and `.kube-linter.yaml:24-27` excludes `host-network` /`privileged-container` / `privilege-escalation-container` for the vendored CNI.
The values file has to be parsed.
- **Toolchain:** CI image only (`grep find sed awk python3`, no `rg`),
guarded by `tests/scripts/test-gates-image-tools.sh`.
- **Wiring order:** SIGNAL (`continue-on-error: true`) with the promotion
condition written next to it, then GATE after a recorded green streak on
`main` and a measured 8-20s runtime. A checker with no baseline mechanism
cannot be wired as a GATE at all (`AGENTS.md`, CI-gate doctrine).

## Considered Options

- `media` to `privileged` + `warn: restricted` + CI gate: adopted.
- Per-app namespaces: rejected — ADR-114 forbids (PVC locality + hardlinks).
- Proxy plane-split: rejected — fail-open, unverified.
- Drop the cap: rejected — removes real containment.

## Related ADRs

- ADR-094 (one level per namespace; Proposed, observability-scoped)
- ADR-120 (Cluster Workload RBAC and Resource Floor — C1/C3 of the stack)
- ADR-121 (Audiobook engine choice — the next occupant of `media/`, inherits this admission level)
- ADR-114 (single shared `/data`, rejects per-ns PVC)
- ADR-032 (SOPS boundary; unrelated, cited to keep the secrets lane out)
