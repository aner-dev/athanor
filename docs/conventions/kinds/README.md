# Per-kind file conventions

One file per Kubernetes kind that the repo **operates and renders**, holding the
repo's opinion on that kind: naming, which fields we always set, which we never set,
and the ADR that decided it.

**Terminology.** A **Kind** is the *type* of API object — the value of the `kind:` field (`Cluster`,
`ExternalSecret`); a **CRD** declares a new Kind, and a **CR** is one instance of it. This directory
documents Kinds — not CRDs, not objects. `kind` alone is ambiguous (`Cluster` exists in several groups),
so identify an object by **GVK**: `postgresql.cnpg.io/v1, Kind=Cluster` — the key
`schemas/<group>/<kind>_<version>.json` / `scripts/check-schema-coverage.sh` already use. (`kind`, the
Kubernetes-in-Docker CLI, is an unrelated homonym — this repo uses k3d.)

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
- [cluster.md](cluster.md): CNPG `Cluster` — one strict-local class for data and WAL, the
  Barman stanza, `inheritedMetadata` Velero exclusion, single-node shape.
- [external-secret.md](external-secret.md): ESO `ExternalSecret` — mount-relative
  `k8s/<ns>/<app>` keys, the FORMA contract, ESO vs an operator-owned Secret.
- Networking kinds (CNP, CCNP, HTTPRoute naming and network zones) live at the
  conventions root for now: [cilium-network-policy-manifests.md](../cilium-network-policy-manifests.md),
  [cilium-clusterwide-network-policy-manifest.md](../cilium-clusterwide-network-policy-manifest.md).
  Migrate them here if that set grows past two files.
- VictoriaMetrics CRDs keep their contract in
  [vm-crd-standard.md](../vm-crd-standard.md) (shape + discovery contract per kind).

## Coverage inventory (measured 2026-11-25)

Sixteen API groups have vendored schemas; six have a written contract. The gap is
the backlog, and it is deliberately not closed in one slice:

| Group | Rendered here | Contract | Gap |
| --- | --- | --- | --- |
| `helm.toolkit.fluxcd.io` | yes | `kinds/helm-*` | — |
| `cilium.io` | yes | `cilium-*` + `design-cilium-policy/references/` | — |
| `operator.victoriametrics.com` | yes | `vm-crd-standard.md` | — |
| `velero.io` | only `Schedule` | `docs/conventions/backup-lanes.md` (lane, not fields) | kind doc for `Schedule` |
| `external-secrets.io` | yes | [kinds/external-secret.md](external-secret.md) | — |
| `postgresql.cnpg.io` | yes | [kinds/cluster.md](cluster.md) | — |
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
