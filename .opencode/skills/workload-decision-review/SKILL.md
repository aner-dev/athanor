---
name: workload-decision-review
description: "Trigger: new workload decisions, storage class choice, priority class, scrape kind, secret vehicle ESO or SOPS, onboarding analysis, app decisions review. Read-only census of repo standards per workload decision, returning verdicts for authoring skills."
license: Apache-2.0
metadata:
  author: "aner"
  version: "0.3.0"
  status: experimental
  tags: "onboarding,census,storage,secrets,observability,cilium,read-only"
---

# Workload Decision Review

## Activation Contract

Read-only analysis for a NEW workload (or new component) BEFORE manifests are
authored. Runs the standard censuses (cluster policy, metrics, secrets, storage,
priority) and returns one verdict per decision with file:line or live evidence.
Feeds `design-cilium-policy`, `app-template-workload`, `namespace-contract`,
`internal-app-exposure`. Never authors YAML here.

## Hard Rules

- **Read-only: zero edits.** Output is verdicts + evidence, never manifests.
- **Live-first, cached-fallback-with-warning.** `kubectl get ccnp -o yaml`
  (summarized; expect `ccnp-global-dns-egress`, `ccnp-global-zero-trust-baseline`,
  `ccnp-coredns-server`) when kubeconfig exists. Else read the 8 cached
  `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-*.yaml`
  and mark every live-dependent verdict PROVISIONAL (stale warning, never silent).
  Never run cluster reads blind in CI.
- **Never invent identifiers.** Class names only from
  `infrastructure/crds/system/storage-classes/storage-classes.yaml` (7 classes)
  and `priority-classes.yaml` (5 levels); secret paths only per ADR-048; label
  keys only from the `namespace-contract` guide.
- **No authoring.** CNP → `design-cilium-policy`; values → `app-template-workload`;
  namespace → `namespace-contract`. This skill decides WHAT, those decide HOW.
- **Schemas over memory.** `schemas/` vendors the API authorities (`cilium.io`,
  `gateway.networking.k8s.io`, `external-secrets.io`,
  `operator.victoriametrics.com`, Flux toolkits). Disputed fields (e.g. whether
  `namespaceSelector` exists in a CNP) are settled by grep in JSON, never recalled.

## Decision Gates

| Decision | Census | Default verdict |
|---|---|---|
| DNS egress block? | ADR-037 + `ccnp-global-dns-egress` present? | NEVER per-workload (inherited via CCNP) |
| CNP peers + selector lanes? | Live/cached CCNP + ADR-040/061 | Peer list + short/long lane forms; authoring delegated |
| Scrape kind? | Does the app expose Prometheus `/metrics`? (probe port, read upstream docs/config) | `VMServiceScrape` + `athanor.io/scrape-target: service` (VMAgent `serviceScrapeSelector`, `vmagent-metrics-collector.yaml:26-33`); `VMPodScrape` ONLY with no stable Service (`openbao-transit` precedent); no endpoint → NO scrape, recorded (Headplane negative precedent) |
| Metrics reachability (RED plane)? | Is the workload's namespace covered by the CCNP observability gate? (live `kubectl get ns -l athanor.io/metrics-scrape=true`, else cached namespace census + PROVISIONAL) | CCNP-covered-via-label → per-workload lane PROHIBITED (record CCNP owner `ccnp-vmagent-egress`/`ccnp-metrics-target-ingress` + live-proof gate below); uncovered → namespace label preferred, interim per-workload lane ONLY with convergence follow-up (remove lane + add label) |
| Secret vehicle? | Who owns the secret? | Rotation/operator-owned → read-only mount, NEVER ESO (headscale api-key precedent); app-owned → ESO + OpenBao (`openbao-store`, `cluster-secret-store-openbao.yaml`, atuin mold, Vault ceremony BEFORE manifests); SOPS NEVER for app secrets (bootstrap-layer only per ADR-032 — zero files under `apps/`) |
| StorageClass? | Is the data reconstructible? | Stateless → NO PVC; stateful single-node → `longhorn-strict-local` (zero network overhead, revision counter off, Retain safety); media → `longhorn-media-*`; multi-writer → `longhorn-rwx-shared`; never bare names, never `local-path-delete` for primary data |
| RustFS backup? | Canonical data (DB) vs session/cache? | DB/canonical → RustFS lane (ADR-047 4-bucket taxonomy, ADR-052 pattern); session/cache → Retain + Longhorn recurring snapshots; stateless → none. Ask, never assume |
| PriorityClass? | Stateful vs ephemeral pods? | Stateful data pods → `app-stateful`; stateless app pods → `app-ephemeral` (tier-mapping lives in `helmrelease-baseline`); NEVER `infra-*` for apps |
| Image pin? | Upstream tags/digests at decision time? | Tag pinned exact always (ADR-009 OCI-first, ADR-015 explicit pinning); digest too where the OCI source supports it (deSEC precedent); never `:latest`, never floating majors |
| Probes? | Real listener endpoints on the workload? | Liveness + readiness on real endpoints always (`app-template-workload` rule); headless daemons exempt ONLY with a documented `PROBE EXEMPTION` comment — never fake `httpGet` theater |

## Execution Steps

1. Load the `namespace-contract` guide + ADR-061 first (labels constrain everything
   downstream).
2. Census in order: cluster (live or cached+warning) → metrics-endpoint probe →
   sibling-secret census → storage/priority SSOT read.
3. Per decision: verdict + evidence + owner skill. Genuine unknowns go back to the
   parent as open questions — never assumed, never debated in loops.
4. Emit the verdict table with provenance per row (live vs cached vs file).

## Output Contract

Return: 10-row verdict table (decision / verdict / evidence / owner skill /
provenance), open questions for the parent, and the handoff list. State what was
cached-vs-live explicitly.

## RED vs Discovery + Live-Proof Gate (harvested 2026-10-14, CCNP egress fix)

Two planes, never confused: `athanor.io/metrics-scrape` on namespaces is the
RED plane (Cilium reachability — can vmagent's SYN arrive?); `athanor.io/scrape-target`
on scrape objects is the discovery plane (does VMAgent select this target?).
Either without the other is coherent and diagnosable: `0/0` targets on
`/targets` = discovery gap (selector matches nothing); `Policy denied` in
hubble + DOWN with timeouts = RED gap.

Gotcha — fail-closed lanes look green statically: lane 1b (`toEndpoints`
`scrape-target: service`) matched zero live pods because the value lives on
VMServiceScrape objects, not on pods (headscale `b502fa2` case study: static
gates green, network dead). Same class: ingress `endpointSelector` ANDing
pod-label + ns-label selected one pod cluster-wide while comments promised OR.
Static gates NEVER prove reachability.

Mandatory live-proof gate for every scrape verdict (user shell — sandbox has
no kubeconfig, never cluster-read blind):

```bash
curl -s http://localhost:8429/targets   # via vmagent port-forward; want state=up
hubble observe --verdict DROPPED --from-namespace victoriametrics \
  --from-label app.kubernetes.io/name=vmagent --since 1m   # want zero flows
```

Verdict `reachable` requires target UP *and* zero drops; record provenance
(live vs cached) per row. `connection refused` / `404` on an UP-network path
are workload-layer bugs (wrong port/path in chart or scrape), never policy —
route to the owning skill, never to `design-cilium-policy`.

## Promotion

Experimental: 1st use = headplane follow-up decisions. Promote to stable on the
3rd workload use; demote or merge if contradicted.

## References

- `schemas/` — vendored API authorities (see Hard Rules: schemas over memory).
- CCNP cached fallback: `infrastructure/controllers/core/networking/cilium/production/network-policies/`
- VMAgent selectors: `infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/vmagent-metrics-collector.yaml:26-33`
- ESO mold + store: `apps/atuin/base/security/external-secret.yaml`,
  `infrastructure/controllers/core/security/external-secrets/base/security/cluster-secret-store-openbao.yaml`
- Storage SSOT: `infrastructure/crds/system/storage-classes/storage-classes.yaml`,
  `infrastructure/crds/system/priority-classes.yaml`
- ADR-037 (DNS), ADR-040/061 (selectors), ADR-048 (secret paths), ADR-047/052
  (buckets/backups), ADR-064 §5 + ADR-072/073 (secret family + precedent),
  ADR-032 (SOPS boundary).
