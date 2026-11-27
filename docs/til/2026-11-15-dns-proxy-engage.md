# An allow on `:53` without `rules.dns` never engages the DNS proxy — `toFQDNs` starves while the policy looks healthy

## Context

`toFQDNs` egress never worked on this cluster, and it failed in a shape that
reads as two unrelated problems: DNS resolves fine, and the TCP connection that
follows dies. Workload-level signature measured on Lidarr and Prowlarr:

```
getent hosts api.lidarr.audio   -> resolves
curl https://api.lidarr.audio   -> 000
curl https://indexers.prowlarr.com -> 000
```

With `policyDenyResponse: icmp` on the CNPs, the same call becomes an **instant**
`EHOSTUNREACH`. That is the trap: it reads like "no route to host", i.e. a routing
or upstream problem, so the first hours go into the host routing table instead of
into policy. It is a `toFQDNs` miss being reported as a hard network error.

Central baseline at the time: `ccnp-global-dns-egress`
(`infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml`)
allowed `:53` to the resolver with two lanes and **no** `toPorts[].rules.dns`
anywhere in the repo (`rg -n 'rules:\s*$' -A2 infrastructure apps` → zero DNS
rules). The pre-existing view was that `toFQDNs` is self-sufficient: you declare
the selector, Cilium learns the IPs, done.

## Surprise

`toFQDNs` is a *consumer* of a DNS plane that does not exist by default. Cilium
only installs the DNS proxy redirect for a `:53` egress entry that carries
`rules.dns`. Without that rule the query is allowed as plain L3/L4, no proxy is
interposed, nothing observes the answer, the FQDN cache stays empty — and since
the identity never materializes, **every** `toFQDNs` egress for that workload is
denied. The rule is not a visibility nicety: it is the thing that puts the proxy
in the path.

The measured quadruple (live cluster, 2026-11-15), which is the whole diagnosis:

| signal | value | what it means |
| --- | --- | --- |
| `cilium_policy_l7_total{proxy_type="fqdn"}` | `received=0 forwarded=0 denied=0 parse_errors=0` | the proxy has never seen a single query |
| `cilium_fqdn_selectors` | `34` | 34 selectors are loaded and waiting |
| `cilium_identity_label_sources{source="fqdn"}` | `34` | the identity plane agrees: 34 FQDN identities expected |
| `cilium_feature_network_policies_fqdn_policies_total{action="add"}` | `12` | 12 policies carrying `toFQDNs` were accepted |
| `cilium-dbg fqdn cache list` | empty | nothing was ever learned |

Read that table as one sentence: **the policy plane accepted everything and the
datapath engaged nothing.** `fqdn_policies_total{action="add"}` counts policy
installs, not proxy traffic — it is green in a completely broken cluster, so it
must never be used as evidence that `toFQDNs` works.

The third data point is what makes it unambiguous, and it is one command:
`cilium-dbg monitor --type trace --related-to <endpoint-id>` while the pod runs
`getent hosts api.lidarr.audio`. The expected healthy shape is a flow to `:53`
decorated `-> proxy port`. What is actually on the wire:

```
<lidarr-pod> -> 10.43.0.10:53 UDP   ...  (no `-> proxy port` decoration)
response arrives from 10.42.80.71:53        # the CoreDNS POD IP, not the ClusterIP
```

No proxy decoration on `:53` = no redirect = no cache. The response coming from
the CoreDNS pod IP also tells you the ClusterIP was DNAT'd *before* any L7 hook,
which is why an endpoint-identity lane matches on this node at all.

**Why both `:53` lanes need the rule.** This policy deliberately carries two
`:53` entries because two datapath variants exist: where socket-level LB (or
another translator) rewrites the ClusterIP before the policy check, the
`toEndpoints: kube-dns` lane is the one that matches; where it does not, the
ClusterIP reaches the check as an address and only `toCIDRSet: 10.43.0.0/16`
matches (see `2026-11-13-clusterip-evaluated-as-world.md`). Cilium attaches the
redirect to the *entry that allows the port*. Attach it to one lane only and it
is silently absent on the other variant — which is the state this repo shipped
in, and the reason an earlier attempt that patched a single-lane workload CNP
never changed the cluster-wide behavior.

## What to tell in two minutes

Run these in order; stop at the first one that answers.

1. **Is the proxy in the path at all?**

   ```bash
   cilium-dbg monitor --type trace --related-to "$(cilium-dbg endpoint list -o json | jq -r '.[] | select(.status.identity.labels[]? | contains("app.kubernetes.io/name=lidarr")) | .id')"
   # in another shell, inside the pod:
   getent hosts api.lidarr.audio
   ```

   `-> proxy port` on the `:53` flow = proxy engaged (look elsewhere).
   No decoration, response from a `10.42.x` pod IP = redirect missing, keep going.

2. **The quadruple + the cache** — this is the cheap, non-interactive version:

   ```bash
   cilium-dbg metrics list | rg 'policy_l7_total|fqdn_selectors|identity_label_sources'
   cilium-dbg fqdn cache list          # empty with 34 selectors = broken
   ```

   `received=0` while `fqdn_selectors > 0` is the defect, no interpretation needed.

3. **Read the policy form, not the workload**: does the `:53` allow entry carry
   `toPorts[].rules.dns`? `rg -n 'dns:' -B2 infrastructure apps | rg -n 'toPorts|dns'`
   is enough — a `:53` allow without `rules.dns` is the bug.

Two readings to avoid:

- **`EHOSTUNREACH` is not "no route".** With `policyDenyResponse: icmp` a missing
  FQDN identity is delivered as an immediate ICMP unreachable. Check the CNP
  before the routing table, and check `getent` before calling it DNS: resolution
  succeeding while TCP dies is this incident's signature.
- **`fqdn_policies_total{action="add"} > 0` proves nothing about traffic.** It
  counts policy add events. The counters that matter are `policy_l7_total` and
  the cache content.

When you fix it, fix it on the `:53` allow entry that the datapath actually
matches — and if the policy has more than one such entry, on all of them. Then
verify by effect, in this order: `received > 0`, then `forwarded > 0` with rows in
`fqdn cache list`, then the workload's own call (`000` → `200`), then the
differential `monitor` trace showing `-> proxy port` on `:53`. Fix and tracker:
`odd/tasks/fqdn-egress-recovery.md`; measurement from the stale branch
`4c3127b9` carried forward here.
