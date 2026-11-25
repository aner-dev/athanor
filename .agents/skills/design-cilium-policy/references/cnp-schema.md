# Cilium Network Policy Authoring Reference (Phase 2 surface)

> **Scope + precedence.** This is a **2026-11 snapshot** ported from the retired
> `.opencode/skills/design-cilium-policy/SKILL.md` so no authoring surface is lost
> (see `odd/tasks/skill-tree-consolidation.md` S4). `SKILL.md` wins wherever they
> disagree. **Egress policy is not decided here:** the binding authority for DNS
> and FQDN egress is `docs/adr/122-*.md` (L7 DNS egress, proxy-first), so §5's
> `toFQDNs` guidance must not be read as a licence to author a `toFQDNs` rule —
> check ADR-122 first.

Canonical repo authoring rules for `CiliumNetworkPolicy` / `CiliumClusterwideNetworkPolicy`.
SSOTs cited, not restated: ADR-040/061/081, `docs/conventions/cilium-selector-standard.md`,
`docs/conventions/cilium-network-policy-manifests.md`,
`docs/conventions/kustomize-overlays.md`, `docs/conventions/skill-snippet-assets.md`.

## 1. Naming & placement

| What | Rule | SSOT |
| ---- | ---- | ---- |
| File name | `<app>-cnp.yaml`, `<app>-ccnp.yaml` | `cilium-network-policy-manifests.md` |
| Location | `apps/<app>/base/networking/` or `infrastructure/controllers/.../base/networking/` | `kustomize-overlays.md` |
| Namespace | CNP must declare `metadata.namespace` | — |
| Shape | base/env-agnostic; env identity (LAN CIDR, instance labels) goes in `production/`, not `base/` | `kustomize-overlays.md` §1 |

## 2. Labels — the ONLY sanctioned keys

Every selector label must trace to a whitelisted identity:

1. `io.cilium.k8s.namespace.labels.<namespace capability label>` — canonical long form
   for `athanor.io/network-zone`, `athanor.io/s3-client`, `athanor.io/gateway`,
   `athanor.io/metrics-scrape` (ADR-040 namespace-prefixed matchLabels).
   **Never** `io.kubernetes.pod.namespace.labels.*` — non-canonical variant, matched
   neither form (see `namespace-label-contract.md` §7).
2. `k8s:io.kubernetes.pod.namespace` — short lane, singleton exact-namespace pin.
3. Pod labels physically on the workload: `app.kubernetes.io/name`,
   `app.kubernetes.io/component`, `athanor.io/role`, `athanor.io/requires-s3`,
   `athanor.io/db-engine`.
4. Cilium auto-defaults: `reserved:.*`, `io.kubernetes.pod.namespace`, `io.cilium.k8s.namespace.labels`, `policy cluster/serviceaccount`.

Anything else → STOP and route to cilium-selector-standard.md Gate B
(new prefix → `helm-release.yaml labels:` FIRST + `kubectl rollout restart
-n kube-system ds/cilium`, then author).

## 3. Selector shape (Gate A)

- Single exact value → `matchLabels`. Always.
- `In` with 2+ values, `NotIn`, `Exists`/`DoesNotExist` → `matchExpressions`.
- Single-value `In` → rewrite as `matchLabels`.
- `fromEndpoints`/`toEndpoints` are OR across entries — distinct peers are
  separate entries with per-peer comments (hubble attribution).

## 4. Lanes (ADR-061)

| Peer | Lane | Form |
| ---- | ---- | ---- |
| Singleton platform peer (Flux, DNS, KEDA) | short | `k8s:io.kubernetes.pod.namespace: <ns>` |
| Open set (S3 clients, scrape targets, zone members) | long | `io.cilium.k8s.namespace.labels.athanor.io/network-zone: <v>` |
| Workload + placement | both | AND short+pod-label, or AND long+pod-label |

Banned in CNP/CCNP files: `namespaceSelector` (does not exist in the CNP API — it is
valid only in Prometheus scrape configs), `io.kubernetes.pod.namespace.labels.*`
(non-canonical), bare `pod.namespace` (deprecated).

## 5. Egress structure

Start from the flow inventory built in Phase 1, then compose:

```yaml
egress:
  - toEntities: [kube-apiserver]        # or toEndpoints/toCIDR/toFQDNs
    toPorts:
      - ports: [{port: "443", protocol: TCP}]
```

Rules:

- One rule per logical destination, never merge unrelated peers into one block.
- `toEntities: {world, cluster, kube-apiserver}` are cluster-wide identities; using
  `world` without a port is automatic CRITICAL in the review ladder.
- `toCIDRSet` must carry explicit `except:` for management ranges the workload must
  never reach (host-baseline, node, control plane). Broad `0.0.0.0/0` with no `except:`
  is a CRITICAL review finding.
- DNS: `ccnp-global-dns-egress` (ADR-037) provides the baseline; `toFQDNs` only for
  flows the baseline's identity-lane cannot express, with `dns` port rules present.
- Node `:6443` (API mirroring) and cluster-IP Service VIPs both need egress coverage
  for API clients (see cilium-selector-standard.md corollaries).

## 6. Ingress structure

Mirror Phase 1's inventory:

```yaml
ingress:
  - fromEndpoints:
      - matchLabels:
          app.kubernetes.io/name: cilium-envoy
          k8s:io.kubernetes.pod.namespace: kube-system
    toPorts: ...
```

World/ingress lanes (`fromEntities: [ingress, world]`) only when Cilium Gateway
parallel-rule semantics demand it (Cilium/cilium#49297 workaround pattern in
`apps/headscale/base/networking/cnp.yaml:27-36` is the sanctioned shape).

## 7. Prohibitions (fail-loud, never silent)

| Anti-pattern | Why | Fix |
| ------------ | --- | --- |
| Non-participating label in a selector | matches nothing under default-deny; silent failure | Gate B trace + label-runtime check |
| `namespaceSelector` | CNP API does not have it | `k8s:` short or `io.cilium.k8s.namespace.labels.` long |
| Pasting rule text from `docs/` verbatim into SKILL.md | docs mirror is non-normative, single direction of reference | Cite the ADR path instead |
| Hardcoding cluster CIDR values inside `base/` | violates base/env-agnostic; break portability | Route env identity through `production/` overlay |
| Writing a CCNP for a single namespace | CCNP global scope used where CNP applies | CNP in the namespace; CCNP reserved for capability baselines |

## 8. Session cost guard

Authoring a new CNP/CCNP changes cluster state. This skill stages it, never reverts
cluster damage. Confirm with the user before `kubectl apply` — the DoD gate
(`net-probe` battery) is the only cluster-side proof, so budget at least one
`hubble observe --verdict DROPPED` read per rule to show each port behaves as declared.
