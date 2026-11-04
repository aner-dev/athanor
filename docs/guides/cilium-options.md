# Cilium Helm options: why-this-value decisions

Living record of every Cilium option interaction: each entry justifies the current
value so a hirer (or an agent) asking "why X and not Y?" gets the answer without
re-deriving it. **Agents: read this file before proposing ANY change to
`infrastructure/controllers/core/networking/cilium/base/helm-release.yaml`.**
An entry is never rewritten — a changed decision supersedes with a new dated entry.

Entry contract: `Option` (helm path + value + file:line) / `Why this value` /
`Why NOT the alternative` / `Evidence` (live outputs, docs, issue links) /
`Change protocol` (exact validation required before flipping).

## Standing rule: direction first

In ANY gateway debug, branch first: **does the request reach Envoy?** If Envoy
generates the error (counters move, own sockets, own 503s), everything upstream —
TPROXY steering, EDS, listeners — is absolved in one move. Mechanism second.
(Established 2026-11-03, gateway-envoy-repair analysis.)

## Decisions

### D1 (2026-11-03): `bpf.tproxy: true` — KEEP

- **Option:** `bpf.tproxy: true` (`helm-release.yaml:196`, comment: "Optimizes L7
  proxy rules via native eBPF routing"). `gatewayAPI.enabled: true` (:113),
  `l7Proxy: true` (:228).
- **Why this value:** Official Gateway API prerequisites
  (https://docs.cilium.io/en/stable/network/servicemesh/gateway-api/installation/):
  traffic arriving at the Gateway Service is forwarded to Envoy via the TPROXY
  kernel facility; `false` (default) implements it with iptables + netfilter
  modules on every node; `true` **(beta, per the same docs)** removes that
  dependency with native eBPF routing.
- **Why NOT `false`:** (1) The `false` prerequisite is satisfied here anyway —
  iptables exists and the live mangle rule (`-m socket --transparent → MARK
  --set-xmark 0x200`) is present — so there is no dependency-driven reason to
  revert. (2) `false` only moves the **to-Envoy** steering leg back to iptables;
  it cannot affect anything downstream of Envoy accepting the request.
- **Evidence — known `bpf.tproxy=true` failure modes are ALL pre-Envoy:**
  - WireGuard-netdev → Gateway VIP blackhole, traffic never redirected to Envoy
    ([cilium#44982](https://github.com/cilium/cilium/issues/44982),
    hairpin fix [#44984](https://github.com/cilium/cilium/pull/44984)).
  - SO_REUSEPORT broke the BPF proxy-port socket lookup (fixed Jan 2024,
    [39a4749](https://github.com/cilium/cilium/commit/39a474967deb6e04f09076433b0e5af7646fbabc)).
  - CEC internal-listener rejection when reuse-port is force-disabled
    ([#46276](https://github.com/cilium/cilium/pull/46276); inapplicable here —
    `envoyConfig.enabled: false`, no CEC CRD in use).
  - All share one signature: **Envoy never sees the request** (no counters, no
    upstream SYN). Our Nov-2026 incident shows the opposite (per-curl
    `cx_connect_fail` deltas, Envoy-owned SYN `pid 24685 fd 52`, Envoy-generated
    503s) — decisive discriminator, analyzed 2026-11-03.
- **Change protocol:** DO NOT toggle as a diagnostic for post-Envoy symptoms.
  Any future flip requires the k3d disposable-full lane + explicit human order
  (datapath-affecting Helm change; the k3d lane cannot validate the Gateway VIP
  leg itself — see k3d-local-dev skill limits).

## Pending entries (NOT decisions — analyze before filling)

- `bpf.hostLegacyRouting: false` (helm-release.yaml:195) — pending.
- `bpf.masquerade: true` + `enableIPv4Masquerade: true` (:193, :203) — pending.
- `l7Proxy: true` (:228) and Envoy threading (`:244-250`) — pending.
- `kubeProxyReplacement` mode — value unverified in file, pending (live:
  `KPR True direct-routing`).

## Related upstream issues (own reports — relationship map)

Three open issues filed by `aner-dev`, same Gateway saga, **distinct mechanisms**.
Do not conflate them; do not cite one as evidence for another.

- **[#49297](https://github.com/cilium/cilium/issues/49297)** (2026-10-27, `kind/bug
  sig/policy`): Oct L7 outage — all HTTPRoutes 403 "Access denied",
  `reserved:ingress/world` identities missing from the realized policy map
  (monitor `verdict Denied`, identity 8→2). In-repo workaround: #285 (drop L7
  allow-all → pure L4). Upstream root cause still open.
- **[#49434](https://github.com/cilium/cilium/issues/49434)** (2026-10-27,
  `kind/bug needs/triage`): CEC with a duplicate xDS Cluster name is dropped
  ENTIRELY → whole Gateway down while still `Programmed=True`. Same debugging
  session as #49297 but explicitly a different defect (reporter's own words:
  "That one is a 403 on the Envoy hop; this one is a silent whole-object
  drop"). Currently contested upstream (maintainer: TCPRoute isn't
  CEC-implemented; guard is intentional anti-busy-loop; AI-policy friction led
  to minimized comments). Weakest of the three — do not build on it.
- **[#49784](https://github.com/cilium/cilium/issues/49784)** (2026-11-02, no
  labels): THIS incident's upstream twin — L7 upstream SYN stalls, no SYN-ACK,
  `cx_connect_fail` grows, L4 unaffected. Filed with a minimal k3d repro
  (http-echo + L7 CNP, no gateway). Follow-ups `issuecomment-6583755313`
  (1.20.2 bisection: NOT a 1.20.3 regression) and `issuecomment-6584007872`
  (CNP-independence) already posted. Posting the final fix/version note here
  still needs explicit human consent (public post).

Family resemblance (why they feel related): all three are
**"Cilium reports healthy, traffic dies"** — Programmed/EDS green with a dead
datapath. Different legs: #49297 = policy verdict on the Envoy→backend hop,
#49434 = config never ingested (no Envoy resources at all),
#49784 = TCP upstream never establishes (live Envoy, dead reply demux).
Lineage: #49297 → workaround #285 → one week later #49784 on the same gateway.

## Changelog

- 2026-11-03: created (from gateway-envoy-repair TPROXY analysis + `gh` issue
  survey). D1 recorded. Pending stubs listed, no values invented.
