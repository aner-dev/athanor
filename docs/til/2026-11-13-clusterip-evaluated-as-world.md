# A `toEndpoints` policy for a Service only works while something translates the ClusterIP *before* the policy check

## Context

The disposable k3d lane (`k3d-local-dev`) denied DNS for every non-excepted pod
when the two repo DNS CCNPs were applied, and the ODD that chased it —
`odd/tasks/k3d-dns-clusterip-parity.md` — had to answer one question: is the lane
lying, or is the policy wrong?

`ccnp-global-dns-egress` (`infrastructure/controllers/core/networking/cilium/production/network-policies/ccnp-coredns.yaml:12-25`)
grants DNS like this:

```yaml
endpointSelector: {}
egress:
  - toEndpoints:
      - matchLabels:
          k8s:io.kubernetes.pod.namespace: kube-system
          k8s:k8s-app: kube-dns
    toPorts:
      - ports:
          - port: "53"
            protocol: UDP
          - port: "53"
            protocol: TCP
```

`toEndpoints` names an **endpoint identity**. A pod's resolver, however, points at
`nameserver 10.43.0.10` — the kube-dns **Service**. So the rule only matches if
something rewrote the ClusterIP into a backend pod IP *before* the L3 policy
check. That something is socket-level load balancing (the cgroup hooks
`cil_sock4_connect` / `cil_sock4_sendmsg`, enabled by
`kubeProxyReplacement: "true"`). When it fires, the policy sees the CoreDNS
identity and allows. When it doesn't, the packet arrives at the policy check
carrying the ClusterIP, which has **no ipcache entry** (`cilium-dbg ipcache list`
has zero `10.43.x` entries, in the lane *and* in production), so Cilium classifies
it as `world` and no rule matches.

Measured verdict, same policies, same cluster, same port:

```
egress, action deny,  match none,  <pod>:35207 -> 10.43.0.10:53 udp        # ClusterIP
egress, action allow, match L3-L4, <pod>:37348 -> 10.0.0.204:53 udp        # CoreDNS endpoint IP
```

## Surprise

Three things, in the order they hurt.

**1. The k3d node never translates, and it is not the routing mode.** In a
disposable cluster created with the lane's default install (`routing-mode=tunnel`,
`tunnel-protocol=vxlan`, `kubeProxyReplacement=True`), the deny reproduces on the
first try. Reproducing it again on a second cluster built with the *live* values —
`routingMode=native`, `autoDirectNodeRoutes=true`, `devices=eth0`,
`enableIPv4Masquerade=true`, `ipv4NativeRoutingCIDR=10.42.0.0/16`, cluster-pool
IPAM `10.42.0.0/16` — changed nothing:

| Combination | tunnel (lane default) | native + live parity | policy verdict |
| --- | --- | --- | --- |
| both DNS CCNPs | `dns_rc=2` | `dns_rc=2` | `deny, world, match none` → `10.43.0.10:53` |
| only `ccnp-global-dns-egress` | `dns_rc=2` | `dns_rc=2` | same — this is the one that breaks |
| only `ccnp-coredns-server` | `dns_rc=0` | `dns_rc=0` | `allow L3-L4` (ingress to the endpoint) |
| none | `dns_rc=0` | `dns_rc=0` | no verdict |
| both + `resolv.conf` → CoreDNS endpoint IP | `dns_rc=0` | `dns_rc=0` | `egress allow L3-L4` to the endpoint |

Nor was it any other install knob. Added one at a time on the native cluster, each
with a `kubectl -n kube-system rollout restart ds/cilium` afterwards (`cilium
upgrade --set` only rewrites the ConfigMap — measuring before the restart measures
the old datapath), the deny never moved:

- `bpf.tproxy=true` (the socket-level interception that makes transparent DNS
  proxying and L7 ClusterIP policies possible),
- `bpf.masquerade=true` + `hostLegacyRouting=false` + `bpf.lbExternalClusterIP=true`
  — after which `cilium-dbg status` reads `Routing: Network Native / Host BPF` and
  `Masquerading: BPF`, i.e. the same shape as production,
- a `CiliumNetworkPolicy` carrying `rules: dns` for the probe pod (the check
  happens *before* the redirect to the DNS proxy, so L7 does not rescue L3).

The discriminator that made it a datapath fact instead of a resolver quirk was
**TCP**: `curl -v telnet://10.43.0.10:53` — a socket that is *connected* by
construction — is denied with the same `remote ID world, match none`. If socket-LB
were translating at all, a connected socket would have seen the backend identity.
It is not translating, and the agent says why on startup:

```
level=info msg="Failed to setup socket load-balancing tracing with Hubble. See the
kubeproxy-free guide for more details." module=agent.controlplane.cgroup-manager
error="no valid cgroup path provider found"
```

The cgroup v2 hierarchy inside a k3d node running on rootful podman is not
discoverable as a Cilium cgroup path, so the socket hooks are pinned in
`/sys/fs/bpf/cilium/socketlb/links/cgroup/` but never reach the pod cgroups.

**2. Production is the exact opposite, so the lane cannot answer the question.**
Read-only on the live cluster: identical Cilium pin (`v1.20.4`), identical
`ccnp-global-dns-egress` spec, a pod's `/etc/resolv.conf` pointing at
`nameserver 10.43.0.10`. Yet in 115 s of `policy-verdict` (1193 + 4628 lines)
there are **zero flows whose destination is any `10.43.x` ClusterIP** and **zero
`:53` denials**, while `allow L3-L4` appears against the CoreDNS pod IP
(`10.42.120.118:53`, source `blackbox-exporter`, itself on `ClusterFirst`). In
production every pod→ClusterIP connection reaches the policy check already
translated; in the k3d node none does. Production's healthy DNS is therefore
**not** evidence that the policy is correct — it is evidence that the translation
it silently depends on is working there.

**3. Aligning the lane to production's values does not fix the lane.** The
"obvious" remedy — make `mise/tasks/k3d/up` install Cilium like production does —
was measured (variants above) and is insufficient: the axis is not routing, it is
the cgroup/socket-LB capability of the node. Writing those `--set` flags as "the
fix" would have been a false fix that hides the real limitation.

Two smaller traps, both earned here:

- `cilium install --set routingMode=native` **aborts** with
  `ipv4NativeRoutingCIDR must be set when routingMode is native`. The live value is
  `ipv4NativeRoutingCIDR: "10.42.0.0/16"`
  (`infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:109`),
  and a pod CIDR matching production needs
  `--set ipam.operator.clusterPoolIPv4PodCIDRList='{10.42.0.0/16}'
  --set ipam.operator.clusterPoolIPv4MaskSize=16` too, or Cilium allocates a
  `/24` per node from `10.0.0.0/8` as in the tunnel install.
- Isolating *which* of two policies breaks is a four-combination matrix in one
  cluster (both / only A / only B / neither), each with a fresh `policy-verdict`
  capture. Deleting both and calling it "the pair" is what made this ODD necessary.

## What to do next time

**Reading a k3d policy verdict on a ClusterIP is meaningless.** `remote ID world,
match none` for a destination inside the Service CIDR tells you nothing about the
rule that names the Service — not that it is broken, not that it works. Measure the
form the rule actually names:

```bash
# L3-L4 rule against the endpoint identity (this is what toEndpoints evaluates)
kubectl run dnsprobe --rm -i --restart=Never \
  --image=docker.io/curlimages/curl@sha256:ed154ad601683a2a85f8634398a6fbefd64d624df7b8432bbad512f8b8bfbf93 \
  --command -- sh -c 'getent hosts kubernetes.default.svc.cluster.local; echo dns_rc=$?'
```

and to prove the positive case, point the probe at the endpoint IP explicitly
(`dnsPolicy: None` + `dnsConfig.nameservers: [<CoreDNS endpoint IP>]`), where the
verdict reads `allow L3-L4`. Then decide:

- **A lane verdict alone never downgrades a ClusterIP-form policy to "broken"** —
  check the live cluster first (`policy-verdict`: are there flows whose destination
  is in the service CIDR at all?). If production shows none, production translates
  and the lane is measuring a path production does not take.
- **`toServices` does *not* rescue this — measured, not assumed.** It compiles down
  to the same backend-identity selector as `toEndpoints`: after applying a
  `toServices: k8sService {kube-dns, kube-system}` variant, `cilium-dbg policy get`
  still shows `any:k8s-app: kube-dns`, `cilium-dbg ipcache list` still has **no**
  `10.43.x` entry, and the pod is denied `world, match none` exactly as before. The
  repo already knew this: `apps/headscale/base/networking/cnp.yaml:93` records
  "neither the reserved kube-apiserver entity nor toServices matched live".
- **Only an address-based peer matches the pre-DNAT ClusterIP.** Measured in the
  same lane, on the same cluster, replacing only the peer:

  | peer form | `getent` | verdict |
  | --- | --- | --- |
  | `toEndpoints` (kube-dns) | `dns_rc=2` | `deny, world, match none` → `10.43.0.10:53` |
  | `toServices` (kube-dns/kube-system) | `dns_rc=2` | `deny, world, match none` → `10.43.0.10:53` |
  | `toCIDRSet 10.43.0.0/16` + `53` | `dns_rc=0` | `allow, L3-L4` → `10.43.0.10:53` |
  | `toCIDRSet 10.43.0.10/32` + `53` | `dns_rc=0` | `allow, L3-L4` → `10.43.0.10:53` |

  So the choice is a real tradeoff, not a style call: an identity peer means "I
  assert socket-LB runs before the policy check"; an address peer means "I grant
  the service network on this port" and survives a node that does not translate.
  The address peer costs breadth (any Service in the CIDR on `:53`, or a pinned
  ClusterIP that breaks silently if it moves). There is no selector-only form that
  matches a pre-DNAT ClusterIP — that is the finding.
- **Before trusting any local Cilium verdict, check the socket-LB capability**:
  `cilium-dbg ipcache list | rg '<service-cidr>'` (empty is normal), the LB map
  (`cilium-dbg bpf lb list | rg '<clusterip>'`, must map to a backend), and the
  agent log for a cgroup path provider. A missing provider means socket-LB is
  inert regardless of `kubeProxyReplacement`.
- Graduation candidate: if the CCNP change ships, the *policy-form* rule
  ("a peer naming a Service or its endpoints is an assertion that translation runs;
  only an address peer covers a pre-DNAT ClusterIP") belongs in
  `.agents/skills/design-cilium-policy/SKILL.md`, next to the existing
  `cilium/cilium#49297` world-workaround precedent documented in
  `ccnp-entity-ingress-gateway-envoy.yaml:26-29`.

Evidence, full matrix and the honest open question (which production component
performs the pre-policy translation — production runs `bpf-lb-sock: false` with
`bpf-lb-sock-hostns-only: true`, so the socket-LB explanation does not fully close)
live in `odd/tasks/k3d-dns-clusterip-parity.md`, PR #454.
