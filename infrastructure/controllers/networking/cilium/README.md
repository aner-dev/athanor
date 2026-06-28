# TO-DO list 
- #TODO: check the `GatewayClass` manifest (external is lacking)
# Cilium Ingress & Gateway API Infrastructure Baseline

This directory manages the core networking data plane, advanced eBPF routing mechanisms, and Layer 7 Ingress infrastructure for the `athanor` cluster.

## 🧭 Ingress & Gateway Architecture Summary

Our ingress strategy leverages Cilium's native Gateway API controller, which automatically provisions an optimized, user-space Envoy proxy instance to manage Layer 7 routing regulations (`HTTPRoute`).

Traffic traversing this edge boundary relies on a dual-stage eBPF network policy enforcement pipeline:
1. **The Border Gate (`world`):** Inbound packet streams hitting the host interface card are classified under the `world` identity context. Layer 4 filtering and L2 ARP announcements happen here inside the network driver queue.
2. **The Proxy Relay (`ingress`):** Validated traffic entering the cluster is processed by Envoy. Upon forwarding to application pods, Cilium mutates the security identity token from `world` to `reserved:ingress`. Application-layer `CiliumNetworkPolicies` must explicitly trust this identity.

---

## 🛠️ Future Proofing: Advanced Parameters Reference

While our current single-node topology utilizes default behavior (inheriting native `Type: LoadBalancer` attributes via local L2 Announcements), advanced multi-subnet routing modifications or integration with upstream appliances (e.g., **OpenWrt**) may require parameter customization.

The underlying configuration constraints are declared via the **`CiliumGatewayClassConfig`** CRD (`ciliumgatewayclassconfigs.cilium.io`).

### Operational Parameters Blueprint

Should your network engineering requirements shift, reference these fields within a custom configuration resource:

| Target Spec Parameter | Production Target Value | Strategic Intent / Rationale |
| :--- | :--- | :--- |
| **`spec.service.type`** | `NodePort` | Shifts traffic intake from virtual IPAM pools to direct host interface sockets. Useful if external upstream routers manage the VIP pool directly. |
| **`spec.service.externalTrafficPolicy`** | `Local` | Disables internal packet masquerading, guaranteeing that backends receive clear visibility of the true client source IP. |
| **`spec.service.loadBalancerSourceRanges`** | Array of CIDR Strings | Restricts edge connectivity at the data-plane layer, drop-filtering unauthorized subnets before they reach Envoy. |
| **`spec.service.loadBalancerSourceRangesPolicy`**| `Allow` | Establishes a strict default-deny firewall posture for the defined input ranges. |

# `kind: CiliumClusterwideNetworkPolicy` errors & refactor 
`CiliumClusterwideNetworkPolicy` (CCNP) only for **universal truths** (DNS, K8s API, Health).
`CiliumNetworkPolicy` (CNP) for **functional relationships** (App -> DB).
# refactor
## What stays in the Cluster-Wide Policy?
- DNS (CoreDNS/Blocky): Every pod needs to resolve names to function.
 
- K8s API: Every pod needs to talk to the "brain" of the cluster.
 
- Health: System checks.

## What moves to the App-Specific Policy?
- Database (Postgres): Only the app owner needs this.
 
- Cache (Redis): Only the app owner needs this.
 
- Metrics (Prometheus): Only the scraper needs to reach the pods.
 
- Traefik: Only the apps being exposed need to receive traffic from Traefik.

