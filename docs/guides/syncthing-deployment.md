# No Syncthing workload exists yet — house deployment shape (pre-deployment reference)

**Answer first:** There is no Syncthing workload in this repo today (`rg -l -i syncthing apps infrastructure docs tests src contracts tofu` → exit 1, zero matches at the time of writing). This page records the house deployment shape only. It is a pre-deployment reference, **not approval to deploy**: no manifest, chart value, CNP, PVC or endpoint is authored here. Any future deployment still goes through `workload-decision-review` before authoring and `pre-deployment-audit` before reconcile. Android-only scope; no Apple-device workflow is proposed.

Evidence legend: `[repo]` = homelab ADR/convention/skill or observed working-tree state; `[official]` = upstream project documentation; `[third-party]` = forum/vendor material. No live cluster read or upstream re-fetch happened in this task.

## Quick path

1. Confirm the gap: no `apps/syncthing/`, no namespace, no HelmRelease, no CNP exists yet — this is a reference for a hypothetical future workload.
2. Classify any future Syncthing deployment as **private** → Tailnet-only access, with no external HTTPRoute.
3. Decide the WHAT first: `workload-decision-review` produces the peer list, storage class, exposure, chart vehicle and secret-shape verdicts; only then do the HOW skills author files.
4. After authoring, `pre-deployment-audit` is the GO / CONDITIONAL GO / NO-GO gate before Flux reconciles.
5. Transport comparison and why Syncthing does not replace Ente Photos: `docs/research/syncthing-alternatives.md`.

## Details

| Area | House shape if a Syncthing workload is ever decided | Evidence class and source |
| :--- | :--- | :--- |
| Repo state today | No Syncthing workload, namespace, chart or policy exists. This document changes no manifests. | `[repo]` observed `rg -l -i syncthing apps infrastructure docs tests src contracts tofu` (exit 1, no matches) |
| Exposure | Private workload → **Tailnet-only**: `tailscale up` → MagicDNS/service. No `external-gateway` parentRef, no `*.athanor.fyi` hostname, no tunnel ingress rule, no external HTTPRoute. An internal `.athanor.local` route is optional LAN convenience, never a substitute for tailnet enrollment off-LAN. Publishing a private console "temporarily" has no lane. | `[repo]` `docs/conventions/website-exposure.md:14-25` (private class + rules 1–2) |
| Cilium policy | Author through **Gate A/B/C**: exact value → `matchLabels`, sets/exclusions → `matchExpressions` (Gate A); every `matchLabels` key traced to the helm-release `labels:` whitelist before YAML is written, stop on an untraced key (Gate B); short `k8s:io.kubernetes.pod.namespace` for a singleton platform peer, long `io.cilium.k8s.namespace.labels.<key>` for an open namespace category, ANDed where a placement constraint exists (Gate C). Use namespace-prefixed matchLabels; labels live only in the Kustomization (ADR-045), never in policy files. No per-workload DNS lane (inherited via `ccnp-global-dns-egress`); ingress via Gateway Envoy `fromEntities: ingress` only. Peer values are not invented here. | `[repo]` `.agents/skills/design-cilium-policy/SKILL.md:24,49,70-85,113-121`; ADR-040/061/081 |
| Storage and backup | Class names only from `storage-classes.yaml` (SSOT). Reconstructibility decides the class; a database stays on `longhorn-postgres` with its mandatory backup stanza, sqlite-class data on `longhorn-strict-local`, never bare or invented class names. **Barman is the ONLY Postgres plane**; never back up a byte twice (ADR-082). No class, PVC size or backup target is chosen by this document — `workload-decision-review` decides it before authoring. | `[repo]` `.agents/skills/storage/SKILL.md:24,38-44,63-66`; ADR-023/082 |
| S3 labels, if ever needed | Only if the future workload actually consumes RustFS/S3: namespace carries `athanor.io/s3-client: "true"` and the pod carries `athanor.io/requires-s3: "true"` (two-layer capability contract). A non-database workload must declare the pod label explicitly; no label means no S3 egress via the clusterwide contract. No S3 need is established for Syncthing by this reference. | `[repo]` ADR-052 (`docs/adr/052-cloudnativepg-databases-s3-storage-rustfs-strategy-standardization.md:17,29-37`) |
| Chart vehicle | Decide before storage/CNP/secret shapes: vendor chart exists → native HelmRelease envelope with `values:` from `helm show values` at the pin; no native chart → bjw-s `app-template` with the shared OCI pin; raw manifests only for the CronJob/static-route class with the reason in the app README. CNP is never rendered from chart values. No chart or pin is selected here. | `[repo]` `docs/conventions/chart-vehicle.md`; ADR-113/065 |
| Paths and overlays | `base/` holds environment-agnostic shape; `production/` / `staging/` hold only environment-instantiating values. A new path family needs its convention doc plus a row in the path registry; no index or registry edit is made by this document. | `[repo]` `docs/conventions/kustomize-overlays.md`, `docs/conventions/path-registry.md`; ADR-072/073 |
| Decision gates | Before authoring: `workload-decision-review` (read-only WHAT verdicts, live-first/cached-with-warning census, no invented identifiers). After authoring and before reconcile: `pre-deployment-audit` (one workload, 12 owned gates, aggregated GO / CONDITIONAL GO / NO-GO). CNP/Gateway changes still need the disposable validation lane; no cluster access is used here. | `[repo]` `.agents/skills/workload-decision-review/SKILL.md:15-46`, `.agents/skills/pre-deployment-audit/SKILL.md:8-82`; `docs/guides/testing-and-validation.md` |

### Unknowns / not decided

- Namespace, app name, image pin and chart version — no workload exists to measure.
- Sync port, peer list and selector lanes — these come from a future `workload-decision-review`, not from this page.
- Storage class, PVC size and backup lane — decided from intent and measured data at that time.
- Whether S3 access, encrypted/untrusted folders or an internal `.athanor.local` route would ever be needed.
- Live exposure and CNP behavior — not verified here; static docs are not reachability proof.

## Checklist

- [ ] Recount repo state before acting: `rg -l -i syncthing apps infrastructure docs tests src contracts tofu` must still show zero matches unless a real workload was added deliberately.
- [ ] Exposure verdict is private: Tailnet-only, no external HTTPRoute or `external-gateway` parentRef.
- [ ] Every CNP selector traces through Gate B; namespace-prefixed matchLabels; labels only in the Kustomization; no per-workload DNS lane.
- [ ] Storage class from the SSOT; backup lane named; Barman only if a Postgres plane appears; no byte backed up twice.
- [ ] S3 labels applied only if S3 is genuinely consumed (both namespace and pod labels).
- [ ] Chart vehicle verdict recorded before storage/CNP/secret shapes; CNP not rendered from values.
- [ ] Overlay split respected; no index or path-registry edits from this reference.
- [ ] `workload-decision-review` verdict exists before authoring and `pre-deployment-audit` verdict before reconcile.
- [ ] Android-only; no Apple-device client introduced; no manifests authored by this document.

## Next step

If a real deployment is ever wanted, paste a `deployment-intent` block and run `workload-decision-review` first; after the owner skills author the workload, run `pre-deployment-audit` before any reconcile. Until then this file and `docs/research/syncthing-alternatives.md` are the curated context — not a deployment decision.
