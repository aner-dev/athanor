---
tags: [networking]
---

# L7-DNS is cheap, L7-HTTP is expensive — price the proxy before standardizing it

## Context

The ToFQDNs outage forced the question of whether L7 policy (`rules.*`)
should become a cluster standard. Measured baseline that day: exactly **2**
CNPs carry L7 rules (`headscale`, `openbao`, both `rules.http`), `2`
`toFQDNs` consumers carry L7 DNS nowhere, `cilium metrics` shows
`policy_l7_total` effectively at zero in the datapath, `fqdn_selectors`
sits at 32, and the only real L7 path in production is Gateway API
north-south through standalone Envoy — not workload policy enforcement.

## Surprise

Two kinds of "L7" with opposite prices, fused in one word. **`rules.dns`
is snoop-only**: the proxy watches DNS answers to learn IPs, it never
proxies data traffic, cost near zero, and it is *mandatory* wherever
`toFQDNs` exists (without it the redirect is never installed and the cache
stays empty — the outage). **`rules.http` puts every request through
Envoy**: HTTP parsing + matching per request, proxy latency on p99,
agent CPU/mem per endpoint with a redirect, heavier policy regens, and a
new way to break traffic with an explicit deny. Conflating them into one
"standard L7" would price a telescope as if it were glasses.

ROI follows directly. As a **global standard, `rules.http` has no ROI
here**: ~40 workloads would pay per-request proxy cost for a benefit
(method/path allowlisting) only exposed, sensitive APIs need — and L3/L4 +
Cilium identity already covers ~95% of the posture at ~zero cost. As an
**opt-in pattern it does**: the 2 existing CNPs are exactly that profile
(sensitive, exposed), which validates the pattern without generalizing it.
Demand question ("should we have more?") gets a gate, not a mandate: a
workload earns `rules.http` only if it serves untrusted clients or carries
a compliance requirement the identity plane cannot express — default answer
is no, and the burden of proof is on the requester.

## Next time

When someone proposes "L7 everywhere": (1) ask which L7 — snoop (`dns`) or
proxy (`http`) — and price them separately; (2) make `toFQDNs` without a
companion `rules.dns` a review-time reject (cheap, mechanical, prevents a
repeat of this incident); (3) gate `rules.http` per workload with the
demand test above, and measure before/after on a canary (app p50/p99,
agent CPU/mem delta, `policy_l7_total` growth, FQDN identity cardinality)
instead of asserting the cost is negligible. Observability follow-up (alert
on `policy_l7{proxy=fqdn,received}==0` with selectors present; canary
CronJob post-fix) lives outside this TIL by design — see the incident
tracker.

## Operator's words

[ ]
