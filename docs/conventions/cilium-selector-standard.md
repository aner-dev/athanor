# Cilium Selector Standard (Executable)

Companion to [ADR-081](../adr/081-cilium-selector-implementation-standard.md) (mechanics: HOW/CAN),
[ADR-061](../adr/061-cilium-peer-selector-standard.md) (lanes: WHEN short/long), and the
[namespace label contract](../guides/namespace-label-contract.md) (key inventory).
This file is the executable checklist. Normative sources (SSOT) are linked, never copied.

## SSOT map (one direction of reference)

| Question | SSOT | Pointer |
|----------|------|---------|
| Which labels participate in identities? | `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml` `labels:` + Cilium auto-defaults | Gate B below |
| Which keys may sit on a Namespace? | `docs/guides/namespace-label-contract.md` §2 | Capability inventory |
| Which lane for this peer? | ADR-061 decision table | Singleton → short, open set → long |
| Docs mirror (non-normative) | `infrastructure/controllers/core/networking/cilium/README.md` whitelist section | Must match helm-release list |

## Gate A — matchLabels vs matchExpressions

1. Count the values, name the operator.
2. One exact value → `matchLabels`. Always. No exceptions for style.
3. `In` with 2+ values, any `NotIn`, `Exists`/`DoesNotExist` → `matchExpressions`.
4. Single-value `In` → rewrite as `matchLabels`. Flagged in review, every time.
5. In `fromEndpoints`/`toEndpoints` (OR semantics): distinct peers are separate
   entries with per-peer comments (hubble attribution). `In[]` only for true
   categories that move together (versions, tiers).

## Gate B — whitelist pre-check (fail-loud, before authoring)

1. For every `matchLabels` key, trace it: helm-release `labels:` prefix OR
   Cilium auto-default (`reserved:.*`, `io.kubernetes.pod.namespace`,
   `io.cilium.k8s.namespace.labels`, policy cluster/serviceaccount,
   `app.kubernetes.io`).
2. No trace → STOP. Do not author. Do not "try it live".
3. New prefix needed → edit `labels:` FIRST, then restart agents + operator
   (`kubectl rollout restart -n kube-system ds/cilium`), then author.
   New identities only; old ones are garbage-collected.
4. Rationale: non-participating keys are valid YAML matching NOTHING under
   default-deny — silent failure, the worst kind.

## Gate C — lanes (ADR-061, summarized, not restated)

- Singleton platform peer (Flux, DNS, KEDA) → short `k8s:io.kubernetes.pod.namespace`.
- Open set sharing a property (S3 clients, zone members) → long
  `io.cilium.k8s.namespace.labels.<key>`.
- Workload + placement → AND both. Banned in CNP files: `namespaceSelector`
  (nonexistent in CNP API — note: valid in Prometheus scrape configs, different
  domain), `io.kubernetes.pod.namespace.labels.*` (matches zero), bare
  `pod.namespace` (deprecated).

## Corollaries (live-proven)

- **API duality:** egress to the API covers ClusterIP `:443` AND node `:6443`.
  In-cluster clients dial `KUBERNETES_SERVICE_HOST:443`; the `6443`-only
  pattern breaks them (local-path `c754ec4`).
- **Public-view DNS:** world `:53` is legitimate when the workload declares it
  (cert-manager `--dns01-recursive-nameservers-only`, `e7c2d73`). Pointing
  self-checks at cluster DNS is the anti-pattern (hides propagation behind
  customDNS/cache).

## Audit queue (verifier-backed when possible)

- [ ] 7 `matchExpressions` sites vs Gate A (cilium base cnp, observability
      baseline ×2, blackbox, victoriametrics ×2, infra-controllers, gateway-envoy).
- [ ] 2 bare-namespace sites vs Gate C (`forgejo-runner` cnp:15, cert-manager
      openbao peer cnp:18).
- [ ] `labels:` entries `k8s:app.kubernetes.io` + `k8s:io.kubernetes.pod.namespace`
      suspected redundant vs auto-defaults — DO NOT REMOVE until proven via
      staged restart test. Zero functional gain, silent cluster-wide risk.
- [ ] `toFQDNs` strategy split (forgejo-runner active vs cert-manager
      commented NOTE) — needs the DNS-theory decision the NOTE asks for.

## Verifier commands

```bash
# Bare-namespace drift (rg has no lookahead: two-step)
rg -n 'io\.kubernetes\.pod\.namespace' --glob '*.yaml' apps/ infrastructure/ | grep -v 'k8s:io\.kubernetes\.pod\.namespace' | grep -v docs/
# Whitelist trace for a candidate key (example: must hit helm-release or auto-defaults)
rg -n 'athanor\.io' infrastructure/controllers/core/networking/cilium/base/helm-release.yaml
```

## Identity allowlist rule (2026-11-23)

A key that exists on a pod is not automatically a Cilium identity label. Before
authoring `fromEndpoints` / `toEndpoints`, read `cilium-config` `labels` and the
source endpoint identity (`cilium endpoint get <id>`). A selector on an
identity-invisible key compiles, validates and matches nothing under
default-deny. If the namespace name is the only identity-visible discriminator,
it may be used with a port-pinned rule, but the opposite side's egress must stay
narrow. Prove the flow from the failing consumer with Hubble (`EGRESS ALLOWED`,
`INGRESS ALLOWED`, `FORWARDED`); host TCP checks are not enough.
