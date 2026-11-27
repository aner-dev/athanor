# Cilium's egress gateway cannot aim pod traffic at a proxy pod — it has no next-hop

## Context

After the FQDN proxy went mute
(`docs/til/2026-11-16-cilium-fqdn-proxy-mute-forward-proxy.md`), the obvious
cloud-native answer looked like `CiliumEgressGatewayPolicy`: "let Cilium send
this namespace's traffic out through a chosen egress". The appeal is real — it
would be engine-agnostic, with no client env var and no extra pod in the trust
path. It was evaluated as the way to route media-namespace egress through a
forward-proxy pod.

## Surprise

**The CRD is a node selector, not a next-hop.** Its only gateway knobs are
`nodeSelector`, `egressIP` and `interface`. There is no field for "send this to
`10.42.x.y:8888`", so it cannot aim at a gost, gluetun or WireGuard *pod* by
construction — not by configuration mistake.

Three consequences stack up from there:

- The docs' own walkthrough says the egress-gateway node *"should be a different
  node from the one where the pod is running"*.
- On a single-node cluster there is no different node, so the SNAT address is
  the node's own address — identical to default masquerade. It is a **no-op for
  IP identity**, which is the only thing it exists to provide.
- Because the gateway is a node, it also cannot move traffic into a proxy that
  lives in a pod. The two requirements ("stable egress IP" and "egress through a
  proxy") are not the same requirement, and this CRD serves only the first.

Two properties worth knowing before anyone "just enables it": newly created pods
can leak **unmasqueraded** until the policy applies to them, and there is no
automatic failover if the gateway node dies. It also requires BPF masquerading
with kube-proxy replacement, and it is incompatible with Cluster Mesh.

Separately, and routinely confused with an egress proxy: Cilium's L7 `toPorts`
rules **enforce** (allow/deny by HTTP method and path). They do not **redirect**
to a proxy. Transparent interception has to come from iptables/nftables
`REDIRECT`/`TPROXY` inside the pod netns, which costs `NET_ADMIN`, needs an init
container, and argues with Cilium's own rules about who owns the tables.

## What to do next time

- When the question is "how do I get these pods *through that proxy*", the
  egress-gateway CRD is off-target on a single-node cluster. Evaluate two shapes
  only: the env-var forward proxy already in the repo (`apps/media/gost`, decision
  table in `docs/guides/arr-egress-proxy-granularity.md`), or transparent
  interception with `NET_ADMIN`.
- Revisit the egress gateway only if the cluster grows a second node **and** the
  requirement is a stable source address that differs from the pod node's. Never
  as a way to reach a proxy.
- Keep the two "egress" planes apart in speech and in code review: an **egress
  gateway** picks a source address; a **DNS/FQDN proxy** populates a cache; a
  **forward proxy** is a dialled endpoint. Three different things, one word.
