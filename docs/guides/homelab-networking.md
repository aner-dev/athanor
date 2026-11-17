# Homelab Networking: Cilium + Gateway API

**Status:** Foundation + zero-trust HOW (T1). Honest appendix (T2),
mesh-future note (T2), skill (T3) and diagrams (T4) are owed — see
`## Open gaps` at the end.

**Evidence convention.** Every load-bearing claim carries a marker:

- **VERIFIED** — checked against a repo file (`path:line`) or a recorded
  live proof this session can point at. The pointer is the proof.
- **PARTIAL** — architecture real, measurement missing. The gap is named,
  never filled with invented numbers.
- **UNVERIFIED** — no evaluation recorded anywhere. Stated as belief,
  never as fact.
- **PROVISIONAL** — cached (repo) evidence only; needs a live read
  (`kubectl`) to confirm. Never run cluster reads blind in CI.

**Publishability.** This guide is written to be publishable as-is under
the repo deny-list (`docs/portfolio/content-spec.md` §2.1): no IP/CIDR
literals, no internal hostnames or topology, no version numbers, no
account IDs, no secret-material paths. Pointers are `file:line`, never
quoted values. The previous revision of this file (a subnet table full
of literals) was removed for exactly that reason — and it was also
**STALE**: it described a small pool on a subnet the live
`CiliumLoadBalancerIPPool` no longer uses (see `§ Gateway exposure`).

**Scope.** Single-node cluster, one LAN, trusted-LAN threat model.
Tailscale/headscale is **PENDING** (separate ODD in flight): the only
boundary stated here is that tailnet access and public Tunnel access are
different doors with different policy — the DERP/identity detail lives
with that track.

---

## 1. Why Cilium + Gateway API

**VERIFIED** — consolidation chain:

- `docs/adr/056-gateway-strategy-consolidation.md` folds the earlier
  gateway decisions into two load-bearing ones:
  - `docs/adr/026-*.md` — Gateway API resources and TLS wildcard
    certificates consolidated in `kube-system` (placement SSOT).
  - `docs/adr/050-*.md` — exposure through Cilium-managed
    LoadBalancer Services (L2-announced LAN pool, below).
- `docs/adr/022-*.md` (zero-trust via 2-layer Cilium identity matching)
  is the history; the current standard is three documents:
  - `docs/adr/061-*.md` — peer-selector standard (the A/B/C lane
    table, `§ Zero-trust HOW`).
  - `docs/adr/081-*.md` — selector implementation standard (Gates A/B/C
    + the fail-closed-silent failure class).
  - `docs/adr/086-*.md` — platform-actor peer selection (Tier 0/1/2).

The bet, stated plainly: Kubernetes networking converges on eBPF
datapaths with identity-based policy and Gateway API as the ingress
contract. One Envoy fleet owned by the CNI does L4/L7 in one place
instead of one proxy per workload. That is the architecture claim
(**VERIFIED** — it is what is deployed). Whether it is *better* than
the alternatives is a different question, and it lives in the honest
appendix (T2), not here.

---

## 2. Deployed reality (observed, not aspirational)

**VERIFIED** unless marked:

| Fact | Evidence |
|---|---|
| Two Envoy-backed Gateways, `internal` + `external`, both in `kube-system` | `infrastructure/controllers/core/networking/cilium/base/networking/gateways/internal/gateway-internal.yaml:2-13`, `infrastructure/controllers/core/networking/cilium/base/networking/gateways/external/gateway-external.yaml:2-13` |
| Internal listeners: HTTP 80, HTTPS 443 (terminate, per-zone wildcard), TCP 2222 (ssh), TCP 9444 (ntfy pure-L4 bypass) | `gateway-internal.yaml:17-62` |
| External listeners: HTTP 80 + HTTPS 443, strict namespace selector | `gateway-external.yaml:18-45` |
| GatewayClasses `cilium-internal` / `cilium-external` with config refs; both configs are `type: LoadBalancer` | `gateway-class-internal.yaml:2-10`, `gateway-class-external.yaml:2-10`, `infrastructure/controllers/core/networking/cilium/base/networking/gateways/gatewayclassconfig.yaml:2-15` |
| No per-app CECs — Envoy is configured at the Gateway level only | **VERIFIED** by absence: no `CiliumEnvoyConfig` object under `apps/` or `infrastructure/` (scout G1) |
| Policy is L3/L4 identity-based; no L7 policy in workloads | **VERIFIED** by the backend CNP exemplar (`apps/forgejo/base/networking/cnp.yaml:79-96`, rule 3 is pure-L4 `world`+`ingress` on the app port) |
| Hubble enabled with sensitive-data redaction (URL query, userinfo, auth headers) | `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:285-303` |
| Mutual authentication (SPIRE) **disabled** | `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:499-510` (`authentication.enabled: false`) |
| Transparent encryption (WireGuard) **disabled** — single node, no transit to protect | `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:486-488` (`encryption.enabled: false`) |
| SPIRE stays off because its bundled server SIGKILLs (exit 137) on cold boot during SQLite init; re-enable path is a documented Kustomize probe-threshold patch, not a values flip | `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:491-497` comment |
| mTLS deferral is explicit with re-entry criteria (multi-node, beyond-LAN, compliance; cheaper first: WireGuard/IPsec) | `docs/adr/061-*.md:39` |

App-layer mTLS is separately **banned** by
`docs/adr/019-mtls-strategy.md:17-20` (all `mtls.enabled` chart fields
to `false`; auth in transit belongs to the mesh layer). The mesh layer
itself is deferred — so today there is no mTLS anywhere in the data
path. That sentence is the whole honest state of encryption here.

---

## 3. Gateway placement & exposure

**VERIFIED.** ADR-026 puts every Gateway API resource and the wildcard
TLS Secrets in `kube-system`; ADR-050 puts each Gateway behind a
Cilium-managed LoadBalancer Service announced over L2 into a small
LAN-carved pool (`infrastructure/controllers/core/networking/cilium/production/ipam/ip-pool-lan.yaml:2-12`,
selected by the `l2-announced` label — pool bounds are literals, read
them in the file, not here). The router's DHCP scope was shrunk to end
before the pool to prevent L2 collisions (stale date in the old stub;
treat the *practice* — carve-then-shrink — as the rule, not the numbers).

Node-local consumption does **not** go through the VIP:
`docs/adr/083-*.md:57-83` rejects hostNetwork and consumes apps via
ClusterIP from the node, keeping the VIP contract intact (`083:44`).
External exposure is a separate door: only the external Gateway carries
a strict namespace selector, and only namespaces explicitly labelled for
it are routable there (perimeter rule; the internal Gateway is
app-agnostic by design, `gateway-internal.yaml:17-62`).

**ABSENT** (scout G1): no `CiliumL2NeighPolicy` manifest in repo — only
L2-announced labels. If neighbor-policy tuning ever matters, that gap
is where it starts.

---

## 4. CCNP catalog tour

**VERIFIED.** Ten cluster-wide objects in eight files under
`infrastructure/controllers/core/networking/cilium/production/network-policies/`. Cluster-wide
is the point: every workload inherits the baseline, none re-declares it.

| Object (file) | Role |
|---|---|
| `ccnp-global-zero-trust-baseline` (`ccnp-global-zero-trust-baseline.yaml:4-18`) | Default-deny **both directions** via `reserved:none`. The verdict path: unmatched traffic dies here. |
| `ccnp-global-dns-egress` (`ccnp-coredns.yaml:4`) | Cluster → CoreDNS on :53. DNS is infrastructure, never a per-workload lane. |
| `ccnp-coredns-server` + Blocky upstream lane (`ccnp-coredns.yaml:30,92-96`) | CoreDNS → Blocky upstream. |
| `ccnp-entity-ingress-gateway-envoy` (`ccnp-entity-ingress-gateway-envoy.yaml:4-26`) | World + cluster → Envoy, deliberately **without** `toPorts` (upstream `cilium/cilium#49297`: Envoy checks the redirect port, not the listener port). |
| `ccnp-host-baseline-firewall` (`ccnp-host-baseline-firewall.yaml:4`) | Host-level baseline. |
| `ccnp-vmagent-egress` + `ccnp-metrics-target-ingress` (`ccnp-infra-observability-baseline.yaml:4,150`) | The observability gate: scrape reachability is a CCNP property, so per-workload metrics lanes are **prohibited** where the gate covers the namespace. |
| `ccnp-infra-controllers` (`ccnp-infra-controllers.yaml:4`) | Infra controllers baseline. |
| `ccnp-rustfs-s3-access` (`ccnp-rustfs-s3-access.yaml:4,28`) | S3 egress + ingress contracts (dual-conjunct namespace + pod labels). |
| `ccnp-cnpg-*` (`ccnp-cloudnative-pg-operator-infrastructure.yaml:4,55`) | CNPG instance baseline + operator egress. |

Per-namespace `CNP`s then open only what the workload proves it needs
(Forgejo rule 3 is the exemplar, `§ Deployed reality`). The layering —
global CCNP, infrastructure CCNPs, per-workload CNP — is the A/B/C
shape of the next section.

---

## 5. DNS plane

**VERIFIED.** CoreDNS is the cluster resolver; Blocky is its upstream
for LAN-facing names (`docs/guides/blocky-deployment.md:146-154`,
including the break-glass loop when Blocky is down). Client identity
selects upstream groups (`blocky-deployment.md:19-31`). The Blocky
workload's own CNP allows upstream DNS plus CoreDNS return traffic and
nothing else (`infrastructure/controllers/extended/networking/blocky/base/networking/cnp.yaml:4-31`).
The CoreDNS baseline is ADR-037
(`docs/adr/037-cluster-wide-coredns-egress-ingress-baseline.md` —
**PROVISIONAL**: existence confirmed via ADR-081 cross-reference, full
read owed).

---

## 6. Cloudflare Tunnel interplay

**VERIFIED** (repo-cached; live behavior **PROVISIONAL**):

- The tunnel client (`cloudflared`) runs inside the cluster with an
  **egress-only** CNP — nothing dials it
  (`apps/portfolio-site/base/networking/cnp-cloudflared.yaml:14`,
  `apps/portfolio-site/base/README.md:101`).
- Ingress rules map public hostnames to the **external** Gateway's
  HTTPS listener with origin-server verification
  (`apps/portfolio-site/base/cloudflared-config.yaml:17-23,31-36`).
- Edge TLS terminates at Cloudflare; origin TLS terminates at the
  Gateway with a public LE wildcard (Full Strict). The Origin-CA path
  was replaced by in-cluster issuance
  (`infrastructure/controllers/core/security/cert-manager/base/security/issuers/cluster-issuer-letsencrypt-cf.yaml:2`,
  `docs/conventions/dns-subdomains.md:34,40-41`,
  `docs/conventions/website-exposure.md:16`).
- Backend CNPs allow the tunnel client and the Gateway ingress as
  **separate** peers — the split that upstream `cilium/cilium#19956`
  requires (`apps/portfolio-site/base/networking/cnp.yaml:14-36`).
- Tunnel-identity incidents (wrong source identity denied at the
  backend, fixed by a two-rule change) are recorded as a case study in
  `odd/tasks/portfolio-site.md:545-553` — **PROVISIONAL** (live-only
  evidence, not re-verified on this tip).

---

## 7. Default-deny & zero-trust HOW

### Rationale

Least privilege plus lateral containment: a compromised workload can
talk to exactly the peers its CNP names, and to nothing else — DNS
excepted, because name resolution is infrastructure. The global
baseline (`§ CCNP catalog tour`) makes deny the default in both
directions, so a missing rule fails closed instead of failing open.

### HOW: baseline + A/B/C layering

1. **Global CCNP baseline** denies everything both ways
   (`ccnp-global-zero-trust-baseline.yaml:4-18`).
2. **Infrastructure CCNPs** open the platform lanes every workload may
   need (DNS, observability gate, S3 contract, controllers).
3. **Per-workload CNPs** open only proven peers, authored in three
   lane forms — `docs/adr/061-*.md:44-50`:
   - **A (singleton)** — one exact peer.
   - **B (open)** — a class of peers.
   - **C (ANDed)** — namespace AND pod conjunction (the S3 contract
     shape).
4. **Authoring gates** — `docs/adr/081-*.md:25-29`: Gate A (exact/set
   selectors), Gate B (whitelist-label constraint), Gate C (lane
   forms). A selector outside the whitelist is valid YAML that matches
   **nothing, silently** (`081:17-19`) — the same fail-closed-silent
   class as the namespace-label contract.
5. **Platform tiers** — `docs/adr/086-*.md:44-56`: Tier 0/1/2 selector
   hierarchy decides which layer owns a peer.

### Tradeoffs & constraints (observed)

- **Silent-match-nothing.** Non-participating selector keys match
  nothing with no error (`081:17-19`). Countermeasure is procedural:
  `scripts/check-namespaces.sh:10-13,71,200` fails dead selectors and
  typo-guards labels. There is no pre-check in the policy path itself.
- **Blast radius follows tiers, not files.** Core-vs-extended
  controller tiers (`docs/adr/067-*.md:17`) define what breaks together;
  a Tier label on a route is only a usage, not the definition. A
  dedicated "Tier-2 blast radius" write-up is **ABSENT** (scout G6) —
  owed, not invented here.
- **Envoy sees its own source identity.** On the Gateway→backend hop,
  Envoy evaluates egress policy as `reserved:ingress`, and backends
  that resolve via ipcache to `reserved:world` need an explicit
  ingress-side allowance — proven live as an 8→2 deny with a 403
  (`docs/guides/gateway-49297-world-workaround.md:11-24`, the T11
  proof). The standing workaround (world next to ingress on route
  ports, no `toPorts` on the Envoy CCNP) reverts when upstream
  `cilium/cilium#49297` closes with a fix release.
- **`enableDefaultDeny` migration: ABSENT.** No such value key exists
  under `apps/` or `infrastructure/` (only vendored schemas); migration
  notes defer it until the smoke matrix is green
  (`odd/tasks/cilium-policy-refining.md:10,34`). The baseline CCNP
  already denies by default, so this is a chart-hygiene item, not a
  posture hole — recorded, not rushed.
- **Hubble is redacted observability, not full packet capture.**
  Sensitive fields are stripped at collection
  (`helm-release.yaml:285-303`), which is what makes Hubble screenshots
  publishable. As a *policy signal*, Hubble attaches DROPPED samples
  to every smoke failure (`tests/network/zero-trust-smoke.sh:175-178`,
  `docs/conventions/netshoot-probe-standard.md:61`).

### Failure case studies

- **T11 / gateway-49297** — the 8→2 Envoy deny, minimal fix, revert
  order (`docs/guides/gateway-49297-world-workaround.md`, risk table
  `:38-50` covering per-workload exposure including the Forgejo lane).
- **ntfy alert path** — tunnel-identity denial fixed by a two-rule
  change, plus the standing 49297 open→closed alert
  (`scripts/check-upstream-49297.sh:96-105`); the incident narrative
  itself is **PROVISIONAL** (`odd/tasks/portfolio-site.md:545-553`).

### Proving it: the smoke matrix

`tests/network/zero-trust-smoke.sh` (12 asserts, 9 ephemeral pods)
proves behavior **after** Flux reconciles — L1-L4 prove manifests
before, this proves the cluster after. Matrix: global DNS allowed
everywhere; cross-namespace curl denied from unlabeled probes; S3
contract dual-conjunct allow/deny; observability-gate allow/deny on
pinned ports. ALLOWED = any HTTP response (even 4xx proves L4);
DENIED = timeout/refused/drop, each failure carrying its Hubble
DROPPED sample. The full `cilium connectivity-check` suite is
documented as incompatible with cluster-wide default-deny and is not
used.

---

## Appendix A — Honest comparison (T2, S2)

This appendix answers the user's comparison questions without
rubber-stamping them. The honesty rule of this track: a claim marked
UNVERIFIED or FICTION is documented as a gap with its closure
criterion — it is never "improved" with invented numbers.

### (a) "Cilium mTLS is better than Istio/Linkerd" — UNVERIFIED

The only in-repo material is a non-normative feature table
(`docs/guides/cilium-service-mesh-extension.md:1-7`): sidecars (Istio
Envoy per Pod, Linkerd Rust per Pod) vs sidecarless (eBPF + shared
Envoy). The same file asserts unmeasured quantities ("2GB of RAM on
50 sidecars") with no measurement behind them — those numbers are
rhetoric, not evidence, and this guide does not repeat them as fact.

What is real: the *architectural* difference (one Envoy fleet owned
by the CNI vs one proxy per workload) is deployed and cited above.
What is missing: any recorded evaluation — no criteria, no bake-off,
no mTLS handshake success/failure data, because mesh-mTLS itself was
never enabled here (deferred, `§ Deployed reality`). And app-layer
mTLS is banned outright (`docs/adr/019-*.md:17-20`), so "better" has
no local referent at all.

Closure criterion: a recorded evaluation with stated criteria
(handshake coverage, failure modes, operational cost) on this
cluster, or an explicit decision that the comparison is out of scope.
Until then the claim stays UNVERIFIED and the guide recommends
nothing on its basis.

### (b) "Cilium is 15x more powerful than Flannel/Calico" — FICTION

There is no bake-off anywhere. Calico has zero non-plan hits in the
repo; no Flannel-vs-Cilium evaluation was ever recorded. The
multiplier has no source and no measurement — it is FICTION, and
repeating it would be fabrication.

The real architectural difference, without multipliers:

- eBPF datapath with identity-based policy (labels, not IPs) —
  `docs/adr/022-*.md`, current form `061/081/086`.
- Same-datapath Gateway: ingress terminates on the CNI's own Envoy
  fleet instead of a separate ingress layer — `docs/adr/050-*.md`.
- Flannel (and Calico in its default form) does not offer either as
  one substrate. That is the whole honest delta — capability shape,
  not a score.

Closure criterion: a bake-off with stated workloads and metrics, or
acceptance that the decision rests on architecture fit (recorded in
ADRs) rather than on a contest that never happened.

### (c) Resource ROI — PARTIAL

Real: the shared-Envoy shape genuinely avoids per-workload proxies —
that is deployed architecture, not marketing (`§ Deployed reality`,
mesh-extension rationale). The steep learning curve that "paid off"
is author experience (user L1 in `odd/tasks/networking-guide.md`),
legitimate as history, not as measurement.

Missing: every number. No CPU/RAM comparison was ever recorded — no
sidecar-vs-shared measurement, no before/after, no utilization
series. The claim "even more ROI in resources" therefore stays
PARTIAL: mechanism real, magnitude unknown.

Closure criterion: a measured comparison (stated workloads, stated
metrics, recorded numbers) or an explicit downgrade of the claim to
"architecturally cheaper by construction, unmeasured."

---

## Appendix B — Mesh-future note (T2, S3)

### Tried → failed → deferred

- **TRIED:** Cilium's bundled SPIRE server for mutual authentication
  (the mesh-mTLS path the user probed in the past: config friction +
  upstream beta instability, user L1).
- **FAILED:** hard, with a mechanism — K8s probes on the SPIRE port
  fail during SQLite init on cold boots (Longhorn volume mounts) and
  the kubelet SIGKILLs the server (exit 137) roughly every two
  minutes. The chart exposes no value keys for those probe
  thresholds, so it is not tunable from values
  (`infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:491-497`).
- **DEFERRED, explicitly, with re-entry criteria** —
  `docs/adr/061-*.md:39`: revisit on multi-node expansion, exposure
  beyond the LAN, or a compliance requirement; cheaper prerequisite
  first (transparent encryption for transit confidentiality at near-zero
  operational cost). Defer is not abandon: the criteria are the gate.

### Today's off-state (all VERIFIED by cited absence/values)

- Mutual authentication: `enabled: false` (above).
- Transparent encryption (WireGuard): `enabled: false` — single node,
  no transit to protect (`helm-release.yaml:486-488`).
- BGP: no session configured anywhere under the Cilium tree or the
  cited ADRs (absence verified by grep, not assumed). L2 announcement
  is label-selected pool membership, not peering.
- L7 policy in workloads: none (pure-L4 CNPs, `§ Deployed reality`).

### Owed work (gaps, each with its closure criterion)

1. **WireGuard cost measurement on a single node** — enable
   transparent encryption in a disposable validation loop (house
   `k3d-local-dev`), record CPU/RAM/latency deltas, keep or revert
   with numbers. Closes the "cheaper prerequisite first" clause
   with evidence.
2. **SPIRE re-enable patch design** — the Kustomize `op: add` JSON
   patch for probe thresholds on the SPIRE StatefulSet inside the
   HelmRelease postRenderers block (sketched in the helm-release
   comment); untested. Closure: rendered + applied in validation,
   server surviving cold boot.
3. **Multi-node trigger definition** — what exact event (second node
   enrolled? first beyond-LAN route?) flips the ADR-061 criteria from
   deferred to active. Closure: one paragraph in ADR-061's
   successor/amendment naming the trigger.
4. **L7 policy pilot candidate** — which workload goes first if L7
   ever returns (observability-gate backend? a Blocky lane?). No
   candidate is named anywhere today. Closure: named candidate +
   why, or explicit "no pilot until the trigger fires."
5. **WireGuard/BGP re-entry statement** — under what condition each
   flips on (WireGuard: compliance or beyond-LAN; BGP: multi-rack or
   ECMP need). Closure: two lines referencing the ADR-061 gate.

---

## Open gaps (fill in T4, never silently)

1. [x] **Honest appendix (T2, S2)** — done (Appendix A).
2. [x] **Mesh-future note (T2, S3)** — done (Appendix B).
3. [x] **Skill (T3, S5)** — `design-cilium-policy` authored at
   `.agents/skills/design-cilium-policy/SKILL.md` (081 Gates A/B/C +
   061 lanes + 086 tiers + contract checklist). `external-app-exposure`:
   DECIDED — no new skill; `docs/conventions/website-exposure.md`
   (split + public-site checklist) already owns external exposure,
   same precedent as the website-security track. Still owed (out of
   this ODD's scope, follow-up): `internal-app-exposure`,
   `namespace-contract`, `app-template-workload`,
   `helmrelease-baseline` — all routed by `workload-decision-review`,
   all absent (verified by repo-wide filename search).
4. **Diagrams (T4, S6)** — [x] done: 5 `.d2` + rendered SVG in
   `docs/diagrams/` (flow, A/B/C, selector tree, deny verdict,
   tunnel-identity fix), deny-clean, `d2 v0.9.0` render-verified;
   pin `aqua:d2lang/d2 = "0.9.0"` added to `mise.toml` (secret track
   pin `a9ad8ec8` not in this branch history).
5. **PROVISIONAL confirmations** — ADR-037 full read; tunnel-identity
  live behavior; any live-vs-cached drift (kubeconfig-gated, never in
   CI).
