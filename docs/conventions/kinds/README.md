# Per-kind file conventions

One file per Kubernetes kind that the repo **operates and renders**, holding the
repo's opinion on that kind: naming, which fields we always set, which we never set,
and the ADR that decided it.

Authority split (ADR-148) — never restate what a neighbour owns:

| Question | Home |
| --- | --- |
| "What does this field accept?" | `schemas/<group>/<kind>_<version>.json` — generated, grep it |
| "Does the cluster accept this object?" | `kubectl apply --dry-run=server` — required, because schemaless CRDs make `kubectl explain` lie |
| "What do we always do with this kind, and why?" | **this directory** |
| "Give me the skeleton" | the owning skill's `assets/*.json` snippet |

Order when sources disagree: the vendored schema wins on *shape*, the server-side
dry-run wins on *behaviour*, the ADR wins on *policy*.

## Rule

- A kind gets a file here when **the repo renders it and a human has to make a
  judgement call** about it. Kinds the repo never renders (created at runtime by an
  operator, e.g. Velero `Backup`/`Restore`) do not need one.
- One file = one kind, named `<lowercase-kind>.md` (`helm-release.md` for
  `HelmRelease`).
- Cite the deciding ADR; point at the vendored schema for fields; name the
  behavioural check. No generated tables, no field dumps — a file that has to be
  regenerated is not a contract doc.
- Add the row to the index below in the same change.

## Index — kinds with a contract

- [helm-release.md](helm-release.md) + [helm-repository.md](helm-repository.md):
  Helm source/instance naming and storage declarations in `spec.values`.
- Networking kinds (CNP, CCNP, HTTPRoute naming and network zones) live at the
  conventions root for now: [cilium-network-policy-manifests.md](../cilium-network-policy-manifests.md),
  [cilium-clusterwide-network-policy-manifest.md](../cilium-clusterwide-network-policy-manifest.md).
  Migrate them here if that set grows past two files.
- VictoriaMetrics CRDs keep their contract in
  [vm-crd-standard.md](../vm-crd-standard.md) (shape + discovery contract per kind).

## Coverage inventory (measured 2026-11-25)

Sixteen API groups have vendored schemas; four have a written contract. The gap is
the backlog, and it is deliberately not closed in one slice:

| Group | Rendered here | Contract | Gap |
| --- | --- | --- | --- |
| `helm.toolkit.fluxcd.io` | yes | `kinds/helm-*` | — |
| `cilium.io` | yes | `cilium-*` + `design-cilium-policy/references/` | — |
| `operator.victoriametrics.com` | yes | `vm-crd-standard.md` | — |
| `velero.io` | only `Schedule` | `docs/conventions/backup-lanes.md` (lane, not fields) | kind doc for `Schedule` |
| `external-secrets.io` | yes | none | **gap** |
| `postgresql.cnpg.io` | yes | none | **gap** |
| `cert-manager.io` | yes | none | **gap** |
| `trust.cert-manager.io` | yes | none | **gap** |
| `snapshot.storage.k8s.io` | yes | none (naming only, in the storage guide) | **gap** |
| `longhorn.io` | yes | none | **gap** |
| `gateway.networking.k8s.io` | yes | none (route naming lives in the cilium conventions) | **gap** |
| Flux `source`/`kustomize`/`image`/`notification`/`helm` toolkits | yes | partial (Helm only) | **gap** |
| `fluxcd.controlplane.io` | yes (`FluxInstance`) | none | **gap** |

Priority follows risk, not alphabet: credential and database kinds first (the two
lanes where a wrong field is expensive), then the storage kinds the backup standard
governs, then the rest.
