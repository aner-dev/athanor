# Namespace Label Contract

Companion to [labels-taxonomy.md](labels-taxonomy.md) (cluster-wide label layers) and
[ADR-061](../adr/061-cilium-peer-selector-standard.md) (WHEN to use short vs long peer selectors).
This document answers a narrower question: **which labels may appear on a `namespace.yaml`,
who owns each one, and what consumes it.** Anything not in the tables below does not belong
on a Namespace object.

## 1. Ownership split

| Plane | Owner | How it lands on the Namespace | Policy role |
|-------|-------|-------------------------------|-------------|
| Machinery | Kustomize `labels:` transformer (the app's base kustomization, ADR-045/058) | Injected at build time into the rendered manifest, applied by Flux | Identity/ownership inventory. Never hand-written. Never gate access on these — they describe, they don't authorize. |
| Capability | Human, literally in `namespace.yaml` | Written by the app author, applied by Flux | Access grants. Every row in §2 is read by at least one Cilium selector, Gateway selector, or scrape discovery rule. |
| Platform admission | Human, literally in `namespace.yaml` | Written by the app author | Pod Security Standards, operator flags. Unrelated to network policy; listed in §3 only to keep them out of §2. |

Rule of thumb: if removing the label changes **what the namespace may reach**, it is capability.
If it changes **what the namespace is called or who owns it**, it is machinery.

## 2. Capability inventory (human-owned, the checklist)

| Label | Obligation | Values (locked) | Consumed via | Notes |
|-------|-----------|-----------------|--------------|-------|
| `athanor.io/network-zone` | MANDATORY on every namespace | `apps`, `infra`, `storage`, `observability` (see anomalies) | Long: `namespace.labels.athanor.io/network-zone` in CNP/CCNP | Missing label fails closed and silent. This is the single most load-bearing label in the cluster. |
| `athanor.io/s3-client` | Conditional — only if the namespace consumes RustFS S3 | `"true"` | Long, both directions, in `ccnp-rustfs-s3-access` (+ pod-level `athanor.io/requires-s3`) | Onboarding a client = adding this label. Zero policy edits (ADR-051 zero-drift). |
| `athanor.io/gateway` | Conditional — only if the namespace attaches HTTPRoutes | `internal`, `external` | Gateway `allowedRoutes.namespaceSelector` (`cilium-internal` uses `All`; `cilium-external` selects `gateway: external`) | Wrong value = routes silently unattached. |
| `athanor.io/metrics-scrape` | Conditional — only if the namespace opts into scrape gating | `"true"` | Long in `ccnp-infra-observability-baseline` and blackbox CNP (see anomalies) | Distinct from pod-level `athanor.io/scrape-target` (VMPodScrape discovery). Do not confuse the two planes. |

## 3. Not capability (do not gate on these)

- Machinery: `app.kubernetes.io/*`, `athanor.io/environment`, `athanor.io/owner`, `athanor.io/criticality`, `athanor.io/role`, `athanor.io/component`, `athanor.io/layer`, `kustomize.toolkit.fluxcd.io/*`.
- Admission/operator: `pod-security.kubernetes.io/*`, `reloader.stakater.com/auto`.
- Automatic (Kubernetes): `kubernetes.io/metadata.name` — mirrored by Cilium as
  `namespace.labels.kubernetes.io/metadata.name`; identity questions should use the short form
  (`k8s:io.kubernetes.pod.namespace`, ADR-061) instead.

## 4. Relation to the short/long standard (ADR-061)

Every capability row above is consumed through the **long** lane: matching on these labels is
matching on category, never on identity. Exact-namespace pinning (Flux, DNS, KEDA) uses the
**short** lane and appears in no table here — there is nothing to inventory about a name.
The WHEN rule (singleton → short, open set → long, both → AND) lives in ADR-061 and is not
duplicated here; this contract is the key inventory that rule operates on.

## 5. New-namespace onboarding checklist

1. Declare `athanor.io/network-zone` (mandatory — pick from the locked enum).
2. Declare conditional labels the workloads need (`s3-client`, `gateway`, `metrics-scrape`).
3. Pod-level grants (fail-closed tax — namespace label alone authorizes NOTHING):
   S3 writers set `athanor.io/requires-s3: "true"` on the exact writing pods
   (CNPG `Cluster.inheritedMetadata.labels` for barman backups, CronJob/pod
   template elsewhere) — `ccnp-rustfs-s3-access` ANDs namespace `s3-client`
   with pod `requires-s3` in BOTH directions, so unlabeled writers are DENIED.
   CNPG instances set `athanor.io/db-engine: "postgresql"` the same way
   (`ccnp-cnpg-instance-baseline` endpointSelector). Never use the retired
   `networking.athanor.local/db-provider` key — it matches no selector.
4. Run `scripts/check-namespaces.sh` (contract verifier, same pattern as `check-adr.sh`).
5. Validate with `kubectl apply --dry-run=server` (cluster must be reachable).

## 6. Enforcement script spec (for the owning worktree)

`scripts/check-namespaces.sh` must verify, over `apps/` + `infrastructure/`:

1. Every `namespace.yaml` declares `athanor.io/network-zone` with a value from the locked enum.
2. Every capability label on a namespace belongs to the §2 allowlist (typo guard — the cluster
   fails closed and silent on `s3-cliet`, the script must fail loud).
3. Cross-reference both directions: every long-form selector key used in a CNP/CCNP
   (`namespace.labels.<key>`) exists on at least one namespace (dead-selector detection);
   every capability label declared is consumed somewhere (orphan warning).
4. Reject the non-canonical `io.kubernetes.pod.namespace.labels.*` variant (see anomalies) —
   canonical long form is `io.cilium.k8s.namespace.labels.*`, canonical short form is
   `k8s:io.kubernetes.pod.namespace`.

## 7. Known anomalies (verify before trusting)

- **FIXED 2026-10-06 (non-canonical variant):** `io.kubernetes.pod.namespace.labels.athanor.io/metrics-scrape`
  matched neither canonical form. Normalized to `io.cilium.k8s.namespace.labels.athanor.io/metrics-scrape`
  in `infrastructure/controllers/extended/observability/blackbox-exporter/base/networking/cnp.yaml:31` and
  `ccnp-infra-observability-baseline.yaml:71`. Verifier `scripts/check-namespaces.sh`
  (§6.4) rejects the old variant. CLOSED.
- **Zone-enum drift:** `labels-taxonomy.md` lists `edge/infra/observability/workloads`; live
  `namespace.yaml` files declare `apps/infra/storage`. The enum in §2 follows live state; reconcile
  the taxonomy doc.
- **CLOSED 2026-10-06 (dead zone selector):** exactly ONE `namespace.yaml` declares
  `network-zone: observability` (`apps/observability/grafana/base/namespace.yaml:7`;
  verified live: no namespace carries the value). Verdict: KEEP the Grafana label (harmless,
  future-facing) and do NOT relabel the infra-zone exporters (out of blast radius, changes
  policy selection). `victoriametrics`/`blackbox-exporter`/`node-exporter` (all `infra` zone)
  are scraped via `metrics-scrape` (RED plane) + `scrape-target` (discovery plane), not via zone.
  The Grafana→vmsingle rule stays gated on the zone and matches nothing until a second
   observability namespace lands — safe direction, documented expectation. CLOSED.
- **S3 writers pending pod labels (2026-10-06, DENIED-under-zero-trust):** 15 namespaces
  declare `s3-client`, but only `forgejo-db` and `linkding-db` Cluster pods carry
  pod-level `requires-s3` (the provable in-scope barman writers). Writers outside
  this task's Route paths (velero, openbao, longhorn, victoriametrics, atuin, ntfy,
  headscale-operator, flux-operator, forgejo-runner, external-secrets, cnpg-system,
  atlas, rustfs itself) have ZERO
  `requires-s3` pods, so their S3 writes are DENIED once zero-trust enforces.
  Deliberately NOT widened to namespace-only (needs user decision — namespace-only
  admits every pod in a client namespace). Fix-forward per writer: prove the exact
  writing pod spec, label it, repeat. Onboarding (§5.3) now documents the tax.
- **Port-map home (2026-10-06):** the infra-controllers port→workload map lives in
  `ccnp-infra-controllers` `spec.description` (verified live 2026-10-06: 13 ports kept,
  `8181` dropped dead, `9234`/`9879` re-homed to a future kube-system health lane).
  The next port addition updates that description field; the map is not duplicated here.
