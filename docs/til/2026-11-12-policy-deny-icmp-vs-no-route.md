---
tags: [networking]
---

# A Cilium policy deny can look exactly like "no route to host"

## Context

External egress failing (prowlarr 443, ddns-updater HTTPS, authelia NTP):
instant `Host is unreachable` / `EHOSTUNREACH` / `no route to host` across
namespaces and protocols, DNS resolving fine. Working hypothesis: missing
route at node/gateway, not policy — "a policy drop shows as timeout plus
DROPPED in hubble".

## Surprise

Two corrections, both structural. First: **this cluster sets
`policyDenyResponse: icmp`** (`infrastructure/controllers/core/networking/cilium/base/helm-release.yaml`),
so a policy DENY is answered with ICMP and surfaces in the pod as instant
unreachable — indistinguishable from a routing failure — and
`hubble observe --verdict DROPPED` shows nothing for it. The premise "policy
= timeout" is false here. Ground truth came from `cilium monitor` on the
endpoint during a probe: `Policy verdict: egress, action deny, match none`
on the TCP SYN.

Second: **the deny was on `toFQDNs` rules with an empty FQDN cache.**
`cilium fqdn cache list` returned 0 rows even right after fresh lookups, the
policymap's `fqdn:* :443` rules sat at 0 packets, and
`cilium_policy_l7_total{proxy_type="fqdn",rule="received"} 0` while 8 FQDN
policies and 32 selectors were loaded. DNS resolved (allowed at L3-L4) but
never passed through the DNS proxy, so nothing was ever learned. A
`rollout restart ds/cilium` (healthy agent, 425/425 controllers) did **not**
restore learning: the defect is the missing proxy redirect, not transient
agent state. The two known upstream causes were ruled out (no node-local-dns
/ `CiliumLocalRedirectPolicy` in the cluster; no UDP `:53` listener on the
host per cilium#34591). Uplink, gateway VIPs, DNS resolution and plain L3/L4
egress were healthy throughout — only FQDN-derived egress was down.

## Next time

When pods report "unreachable": (1) `cilium monitor --related-to <epID>`
during a live probe — a `deny, match none` verdict settles route-vs-policy
in one shot; (2) `cilium fqdn cache list` plus the packet counters on
`cilium bpf policy get <epID>`; (3) `cilium metrics list | grep fqdn` —
`received=0` with policies loaded means the DNS-proxy redirect is missing,
and no agent restart will repopulate the cache. Never use the absence of
DROPPED in hubble as proof of "not policy" on a cluster with deny-response
ICMP.

## Operator's words

[ ]
