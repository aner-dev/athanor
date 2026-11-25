---
name: design-cilium-policy
description: >
  Trigger: author or edit a CiliumNetworkPolicy (CNP), peer selector
  question, lane-form choice (short/long/ANDed), selector whitelist
  check, Tier 0/1/2 platform-actor selection. The CNP HOW skill:
  workload-decision-review owns the WHAT verdict, this skill owns the
  authoring mechanics (ADR-081 Gates A/B/C, ADR-061 lanes, ADR-086 tiers).
license: Apache-2.0
---

# Design Cilium Policy (CNP Authoring HOW)

## Activation Contract

Use this skill when authoring or editing a per-workload `CiliumNetworkPolicy`
under `apps/` (or infra workloads with their own CNP). The WHAT arrives as a
verdict from `workload-decision-review` (peer list + lane forms + provenance);
this skill decides only the HOW (selector form, gate order, rule shape). Never
re-decide the WHAT: genuine unknowns go back to the parent as open questions.

## Hard Rules

- **Fail loud (Gate B).** Every `matchLabels` key must trace to the
  helm-release `labels:` list or Cilium's auto-added defaults before any
  YAML is written. No trace → STOP, do not author. A selector on a
  non-participating key is valid YAML that matches NOTHING, silently,
  under default-deny.
- **Identity allowlist before selector.** A pod label is not necessarily a
  Cilium identity label. Read `cilium-config` `labels` and the source endpoint
  identity (`cilium endpoint get <id>`) before relying on a selector. On
  2026-11-23 `longhorn.io/component` existed on the pod but was absent from
  identity, so the rule compiled and matched nothing. Use the narrowest
  identity-visible label; namespace name is acceptable when it is the only
  matching identity label, but egress must remain separately constrained.
- **Prove from the failing consumer.** Host TCP probes and component readiness
  are not ingress proof. For a denied flow, use Hubble from the source pod to
  the destination port and require `EGRESS ALLOWED`, `INGRESS ALLOWED`, and
  `FORWARDED` (or a known application response such as a 403 challenge).
- **No per-workload DNS lane.** DNS egress is inherited from
  `ccnp-global-dns-egress`. A workload CNP never opens `:53` itself
  (exception: declared public-view DNS, ADR-081 corollary 5 — cite it).
- **Egress to an external name is never `toFQDNs` alone.** `toFQDNs` is the
  peer form this cluster has measured as broken, not as "hard": a `toFQDNs`
  peer without a `rules.dns` block never learns (the pod's lookups are dropped,
  the FQDN cache stays empty), and with the redirect installed the proxy still
  came back mute — `docs/adr/122-l7-dns-egress-standard.md:18-44`, decision 1
  "Never `toFQDNs` alone", decision 3 gating every rollout on a green canary
  that is currently **red** (`docs/adr/INDEX.md:74`).
  `docs/til/2026-11-15-dns-proxy-engage.md:5` records the blast radius: "`toFQDNs`
  egress never worked on this cluster". Ten workloads carry authored FQDN lanes
  and not one has evidence of carrying a packet; radarr/lidarr/beets say it in
  their own comments (`FQDN proxy received=0, cache empty`).

  Choose the peer form in this order, and stop at the first one that expresses
  the intent:

  1. **In-cluster forward proxy.** A pod that must reach an external HTTP(S)
     API goes through the family proxy (gost on `:8888`), which makes the call
     under **its own** policy — one `toEndpoints` peer on one port, and the
     destination set stays enumerable where it belongs. This is the arrs'
     working path (`apps/media/radarr/base/helm-release.yaml:122-137`,
     `apps/media/radarr/base/README.md` "Metadata path: `toFQDNs` inert, gost
     live"), and it is strictly narrower than an FQDN grant.
  2. **Address lane** (`toCIDRSet`) when the destination advertises stable
     ranges and no proxy fits — the cloudflared precedent
     (`apps/portfolio-site/base/networking/cnp-cloudflared.yaml` explains why it
     abandoned `toFQDNs`). A CDN-fronted name does not qualify: allowlisting a
     shared rotating pool is wider than the name it replaces.
  3. **`toFQDNs`** only after a **green** canary, and then with whatever
     `rules.dns` shape the then-current ADR requires — never inherit this
     ordering from an older slice.

  Whatever the form, record the measured state next to the rule. A lane whose
  comment cannot cite evidence that it carries traffic is aspirational, and
  ADR-122:113-116 says so in as many words.
- **A peer that names a Service or its endpoints asserts that translation runs.**
  `toEndpoints`, and `toServices` too (it compiles to the same backend-identity
  selector), only match *after* the datapath rewrites the ClusterIP into a backend
  IP. On a node where socket-level load balancing is inert, a pod dialing the
  ClusterIP is evaluated as identity `world` and denied `match none` — measured for
  real; see `docs/til/2026-11-13-clusterip-evaluated-as-world.md`. So when the
  destination is a **Service ClusterIP** and a deny would be cluster-wide (the DNS
  resolver, the API the resolver itself needs), the rule needs an **address lane**
  (`toCIDRSet` over the Service range, or the pinned VIP) *alongside* the identity
  lane. This is the single documented exception to the CIDR deny-list below, and it
  is only acceptable with (a) a comment in the YAML stating the scope and the
  measurement, (b) a port-pinned `toPorts`, and (c) proof that only the intended
  plane exposes that port. Exemplar:
  `infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml`.
- **`toPorts` matches the container port, never the Service port.** Cilium
  evaluates the port after DNAT, against the pod, so the number to write is the
  one the process listens on. A Service exposing `443` over a container on `8443`
  needs `port: "8443"`; writing `443` produces a rule that looks correct,
  references the right peer, and silently drops the flow. Measured while wiring
  Grafana's OIDC client to the in-cluster issuer bridge — the login hung a minute
  and then reported `Failed to get token from provider`, an application-shaped
  error for a dropped packet. Client-side failure signature: a hang plus a
  timeout, never a `403`. See
  `docs/til/2026-11-16-service-port-is-not-the-cnp-port.md`, and remember the
  companion rule: an identity-plane client owes **two** lanes when it reaches the
  issuer through a proxy (its identity on the IdP, and the bridge's container
  port on its own egress list).
- **No per-workload metrics lane where the CCNP gate covers the
  namespace.** Reachability to scrape targets is a CCNP property; check
  the observability baseline first.
- **Labels live in the Kustomization** (ADR-045). Policy files never
  declare labels.
- **Deny-list applies to examples.** Placeholders (`<ns>`, `<app>`),
  never literals: no IPs/CIDRs, no internal hostnames, no versions.
  Exception, and only this one: the address lane described above, which is an
  address on purpose.
- **Single-value `In` is a review failure** — rewrite as `matchLabels`.
  `In[]` is reserved for true categories that move together (versions,
  tiers), never for enumerating peers (separate `fromEndpoints` /
  `toEndpoints` entries with per-peer comments; OR semantics).
- **Canonical short form carries the `k8s:` prefix**
  (`k8s:io.kubernetes.pod.namespace`). Bare form is deprecated
  normalization debt. Check: `rg '(?<!k8s:)io\.kubernetes\.pod\.namespace'
  --glob '*.yaml' apps/ infrastructure/` must return zero hits outside
  ADRs.
- **`enableDefaultDeny` is untouched by policy authors.** No such value
  key exists in-repo; its migration is chart hygiene gated on the smoke
  matrix, not a per-policy control.

## Decision Gates (ADR-081 A/B/C + ADR-061 lanes + ADR-086 tiers)

**Gate A — exact vs set (count/operator test).** One exact value →
`matchLabels`. `In` with 2+ values, any `NotIn`, `Exists` /
`DoesNotExist` → `matchExpressions`.

**Gate B — whitelist pre-check (fail-loud).** Trace each key to
`infrastructure/controllers/core/networking/cilium/base/helm-release.yaml`
`labels:` or the auto-added defaults (`reserved:.*`,
`io.kubernetes.pod.namespace`, `io.cilium.k8s.namespace.labels`,
`app.kubernetes.io`, policy cluster/serviceaccount). Adding a new prefix
REQUIRES editing `labels:` first (agent+operator restart; NEW identities
only).

**Gate C — lane form (ADR-061 WHEN table).** Singleton platform peer →
short (`k8s:io.kubernetes.pod.namespace: <name>`). Open set sharing a
property → long (`io.cilium.k8s.namespace.labels.<key>: <val>`).
Workload + placement constraint → both, ANDed.

**Platform-actor tiers (ADR-086, most precise first).** Tier 0:
`app.kubernetes.io/name` + namespace (peer HAS an app name). Tier 1:
`io.cilium.k8s.policy.serviceaccount` + namespace (platform actor with
a stable SA, no app name). Tier 2: namespace ONLY (dedicated
single-purpose namespace; prefer Tier 1 where an SA exists).
FORBIDDEN: `app.kubernetes.io/component` (taxonomy metadata-only WITH
VIOLATIONS). Known drift (convergence mandate lives in ADR-086 §3,
owned by its worktree — not fixed from here).

## Execution Steps

1. Take the WHAT verdict (peers + lane forms). If absent, stop and ask
   the parent — do not invent peers.
2. Apply Gate B first (whitelist trace). STOP on untraced keys.
3. Apply Gate C + tiers to pick each selector form; apply Gate A for
   exact-vs-set within each rule.
4. Write the CNP against the contract checklist below. One rule per
   peer with a WHY comment carrying file:line evidence.
5. Run the checklist verifier: `check-namespaces.sh` (dead selectors),
   the `k8s:`-prefix rg above, and the smoke matrix on the touched
   workload (`tests/network/zero-trust-smoke.sh`).
6. Report per-rule: peer → selector form → gate citations → smoke
   result. Hubble DROPPED samples attached to every FAIL.

## Contract Checklist (every per-workload CNP)

- [ ] `endpointSelector` names the workload; namespace labels come from
      the Kustomization (onboarding checklist in
      `docs/guides/namespace-label-contract.md` — long lanes fail
      closed on missing labels).
- [ ] Ingress: Gateway Envoy via `fromEntities: ingress` ONLY (public
      backends add the tunnel client as a SEPARATE peer — upstream
      `cilium/cilium#19956`; exemplar
      `apps/portfolio-site/base/networking/cnp.yaml:14-36`).
- [ ] Egress: named peers + pinned ports only (exemplar
      `apps/forgejo/base/networking/cnp.yaml:79-96`); API egress covers
      ClusterIP `:443` AND node `:6443` (ADR-081 corollary), with an address
      lane when the caller is a cluster-wide baseline (Hard Rules above).
- [ ] Envoy CCNP rule carries NO `toPorts` (upstream
      `cilium/cilium#49297`); per-workload rules pin ports.
- [ ] No DNS lane, no metrics lane (covered above), no secret material,
      labels only in Kustomization.
- [ ] Every **egress** rule to an external destination names its peer form and
      the evidence it works: proxy first, address lane second, `toFQDNs` last and
      only behind a green canary (Hard Rules, ADR-122). A `toFQDNs` rule with no
      measured traffic behind it is not a finding to file — it is a defect.

## Output Contract

Return: the CNP (or diff), per-rule gate citations (A/B/C + tier),
verifier outputs (dead-selector check, prefix rg, smoke result), and any
open WHAT question for the parent. Never return invented peers or
unmeasured "better" claims.

## References

- ADR-081 (Gates A/B/C, corollaries, audit debt) supersedes ADR-040;
  ADR-061 (lane WHEN table, mTLS deferral); ADR-086 (tiers,
  convergence mandate); ADR-037 (DNS baseline); **ADR-122 (L7 / DNS-egress
  standard — the peer-form ruling) and `docs/til/2026-11-15-dns-proxy-engage.md`
  (why `toFQDNs` is dead here).**
- `docs/guides/namespace-label-contract.md` — onboarding checklist.
- `scripts/check-namespaces.sh` — dead-selector / typo guard.
- Exemplars: `apps/forgejo/base/networking/cnp.yaml:79-96` (L4 rule 3),
  `apps/portfolio-site/base/networking/cnp.yaml:14-36` (public-site
  shape), `ccnp-rustfs-s3-access` (long lane), local-path CNP (Tier 1
  reference).
- `docs/guides/gateway-49297-world-workaround.md:11-24` — T11 8→2
  proof; risk table `:38-50`.
- `tests/network/zero-trust-smoke.sh` + `docs/conventions/netshoot-probe-standard.md:61`.
- `references/analysis-checklist.md` — analysis surface: flow inventory per
  peer, port table, CCNP exemption check, present-back template.
- `references/cnp-schema.md` — authoring surface: naming/placement, the only
  sanctioned label keys, Gate A/B/C tables, prohibitions.
- `references/cnp-review-mode.md` — review-mode protocol: mandatory live CCNP
  baseline (and the hard stop when it is missing), inline validation steps, the
  CRITICAL/HIGH/MEDIUM severity ladder, and the L7/Envoy enforcement check.
