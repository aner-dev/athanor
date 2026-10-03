# ADR-044: Decoupling Cilium CNI and SPIRE Control Planes from Generic Infrastructure Network Policies

## Status

Accepted

## Context

When establishing baseline network policies for infrastructure controllers across the `athanor` cluster using Cilium Network Policies, broad target lists were initially aggregated into a single global policy (`ccnp-infra-controllers`). This blanket policy targeted the `kube-system` namespace alongside other standard system namespaces (`cert-manager`, `flux-system`, `external-secrets`, etc.) to permit general Kubernetes API server access and health probing.

However, including `kube-system` and critical identity management namespaces (`cilium-spire`) within a generic infrastructure controller policy introduces operational risks and architectural debt:

1. **CNI Control Plane Coupling:** `kube-system` houses the underlying networking stack itself (`cilium-agent`, `cilium-operator`, `cilium-envoy`, `coredns`, and `hubble`). Granting API server access through a broad namespace-level selector obscures the specific ingress and egress paths required by these low-level networking primitives.
2. **Circular Bootstrapping Risks:** Applying broad, merged policies to node-level daemonsets like `cilium-agent` creates risk during cluster boot or policy re-evaluation, where circular dependencies in eBPF rule evaluation can stall control plane startup.
3. **Identity Plane Isolation:** SPIRE (`spire-server` statefulset and `spire-agent` daemonset in `cilium-spire`) handles workload identity issuing (X.509 SVIDs via SPIFFE) for Cilium mTLS. Coupling its policy lifecycle with standard userland infrastructure controllers undermines the zero-trust boundaries of the identity issuer.
4. **Diagnostic Friction:** When critical components like `spire-agent` or `hubble-relay` fail to initialize (e.g., entering `CrashLoopBackOff` or `ContainerCreating` states), monolithic policies make it difficult to determine whether failures stem from API server token validation issues, host-level sockets, or missing peer ports.

## Decision

I decide to **decouple the Cilium networking stack, SPIRE identity engine, and CoreDNS from generic controller policy manifests**. `kube-system` and `cilium-spire` will be removed from `ccnp-infra-controllers`, and dedicated, domain-specific `CiliumClusterwideNetworkPolicy` (`CCNP`) manifests will be established for each subsystem.

1. **Narrowing of Generic Infrastructure Policy Scope:** `ccnp-infra-controllers` will exclusively target standard userland controller namespaces (`cert-manager`, `flux-system`, `cnpg-system`, `longhorn-system`, `velero`, etc.). It will explicitly omit `kube-system` and `cilium-spire`.

2. **Dedicated Cilium Core Policy (`ccnp-cilium-core`):** A dedicated CCNP will govern `cilium`, `cilium-operator`, `hubble-relay`, and `hubble-ui` endpoints. It explicitly defines:
   - Prometheus scraping endpoints on ports `9962` and `9963`.
   - Hubble UI to Relay gRPC target on port `4245`.
   - Hubble Relay to peer agent flow inspection on port `4244`.
   - Control plane API server egress on ports `443` and `6443`.

3. **Dedicated SPIRE Architecture Policy (`ccnp-cilium-spire`):** A dedicated CCNP will govern all endpoints within the `cilium-spire` namespace, enforcing strict communication boundaries:
   - Ingress and egress between `spire-agent` and `spire-server` strictly over port `8081` (Registration API).
   - Egress from `spire-server` to the Kubernetes API server (`443`/`6443`) for service account token review and node attestation.

4. **Self-Contained CoreDNS Policy (`ccnp-coredns-server`):** CoreDNS API watching and upstream recursive resolution policies remain self-contained within its dedicated manifest, independent of general controller rules.

## Consequences

- **Explicit Zero-Trust Isolation:** Subsystems operating at different layers of the infrastructure stack (networking CNI, SPIFFE identity issuing, DNS resolution, GitOps/cert controllers) maintain strictly separated policy lifecycles.
- **Improved Fault Isolation:** Network policy misconfigurations in userland controllers cannot impact the core Cilium daemonset or SPIRE attestation agent.
- **Elimination of Policy Redundancy:** Prevents overlapping, additive eBPF rule evaluation for `kube-system` workloads, simplifying `cilium monitor` and `hubble observe` traffic analysis.
- **Minor Maintenance Overhead:** Requires maintaining separate `.yaml` policy files under `infrastructure/network-policies/`, balanced by significantly cleaner GitOps diffs in `Lazygit`.

## Related ADRs

- [ADR-037](037-cluster-wide-coredns-egress-ingress-baseline.md) (Accepted) — owns the data-plane DNS lookup baseline (cluster-wide port 53 egress to `kube-dns` consumed by all workloads); this record owns only the control-plane decoupling axis (dedicated `ccnp-coredns-server` and removal of `kube-system` / `cilium-spire` from `ccnp-infra-controllers`).
