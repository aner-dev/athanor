# hubble 
## mTLS 
**In your single-node `athanor` homelab, enabling full mTLS for Hubble metrics provides zero extra security and adds unnecessary operational overhead.**

Here is why:

### Why mTLS is Overkill for Your Homelab

1. **Traffic Never Leaves Kernel Memory:** Because all your pods (`cilium-agent`, `hubble-relay`, `victoria-metrics`) reside on the same single physical host (`Ryzen 5 5600GT`), packet flows between pods bypass external networks entirely. They pass directly through the Linux kernel's loopback and `veth` interfaces via eBPF.
    
2. **Standard TLS is Already Protecting You:** With `tls.enabled: true` via OpenBao, the connection over port `9965` is encrypted, and VictoriaMetrics authenticates the Hubble metrics server using your cluster's CA.
    
3. **What mTLS Adds:** Mutual TLS (mTLS) forces Hubble to verify _VictoriaMetrics's_ identity by demanding a valid client certificate. Since no unauthenticated third party can route into your private pod network, enforcing client certs on internal metrics scrapers adds certificate rotation risk with no real threat reduction.


# spire server networking (mTLS)
|**Source / Target**|**Direction**|**Port / Protocol**|**Rationale**|
|---|---|---|---|
|**Kubelet (`host`)** $\rightarrow$ `spire-*`|Ingress|TCP `8080`|Liveness & Readiness probes|
|**`spire-agent`** $\rightarrow$ `spire-server`|Ingress|TCP `8081`|Node attestation & SVID issuance|
|**`cilium-operator`** $\rightarrow$ `spire-server`|Ingress|TCP `8081`|Automatic SPIFFE ID registration|
|`spire-*` $\rightarrow$ **`kube-dns`**|Egress|UDP/TCP `53`|Domain resolution|
|`spire-server` $\rightarrow$ **`kube-apiserver`**|Egress|TCP `6443`|Kubernetes API token verification|
|`spire-server` $\rightarrow$ **`host` / Kubelet**|Egress|TCP `10250`|PSAT node attestation against Kubelet|
# mTLS 
## storage
### In-Memory vs. Volume for Daily Single-Node Shutdowns

By setting `authentication.mutual.spire.install.server.dataStorage.enabled: false`, SPIRE uses an in-memory datastore (e.g., SQLite in RAM) to store its registered entries and key material.

- **What happens when you turn off your PC daily?** When your single node shuts down, the SPIRE Server's in-memory datastore vanishes. Upon boot, Flux brings up the Cilium HelmRelease, which restarts the SPIRE Server as a fresh entity. SPIRE automatically re-initializes, re-attests the Cilium agents, and re-issues SVIDs on demand.
    
- **Should you allocate a PVC (Longhorn/local-path) for SPIRE?** **No.** For your single-node `athanor` homelab, keeping SPIRE **in-memory is actually the optimal configuration**.
    

#### Rationale for Single-Node Homelab:

- **Storage Dependency Deadlock:** If SPIRE requires a Longhorn PVC to boot, but Longhorn requires networking/CNI (Cilium) to initialize its storage volumes, you introduce a **circular boot dependency**.
    
- **Zero Overhead:** Short-lived SVIDs are intended to rotate continuously (often hourly). Storing registration entries in memory adds negligible boot latency during your daily shutdown routine and avoids unnecessary NVMe write cycles or Longhorn volume attaches during initial system bring-up.
-
### re-rationale about this to confirm the decision 
- **The Dependency Loop is Real:** If SPIRE depends on Longhorn for persistent storage (`ReadWriteOnce` / `ReadWriteMany`), and Longhorn pods require Cilium eBPF CNI and SPIRE mTLS identities to communicate across the pod network, your cluster will fail to bootstrap from a cold reboot.
    
- **Why In-Memory is Superior Here:** SPIRE SVIDs (X.509 certificates) are ephemeral by design (often expiring in 1–12 hours). On a daily single-node shutdown, all workload pods restart anyway. When the node boots, SPIRE re-attests the Cilium Agent via the local node/K8s API, generates a new CA root in RAM, and issues fresh SVIDs immediately.
    
- **Is Persistent Storage "More Powerful"?** No. In enterprise multi-node clusters, external storage (or a distributed HA database like MySQL/PostgreSQL) is only used so that when _one_ SPIRE server pod dies, the secondary replica doesn't lose the registration database. In a single-node setup (`athanor`), if the node goes down, everything goes down. Adding storage adds NVMe write churn and boot complexity with zero operational gain.


# Cilium Component Architecture & Network Policy Rationale

This document details the egress requirements for Cilium sub-components operating within the `kube-system` namespace on the `athanor` cluster, specifically regarding egress access to the Kubernetes API server (`athanor.io/allow-apiserver-egress: "true"`).

---

## Architectural Breakdown

| Sub-Component | Workload Type | Network Scope | Requires API Egress Label? | Core Rationale |
| :--- | :--- | :--- | :--- | :--- |
| **`cilium-agent`** | `DaemonSet` | Host (`hostNetwork: true`) | **No** | Bypasses eBPF policy engine by running directly on the host network stack. |
| **`cilium-operator`** | `Deployment` | Pod Overlay | **Yes** | Standard Pod network endpoint that performs continuous CRUD operations against K8s API & CRDs. |
| **`hubble-relay`** | `Deployment` | Pod Overlay | **No** | In-cluster gRPC aggregator fetching flow telemetry exclusively from local Cilium agent sockets. |
| **`hubble-ui`** | `Deployment` | Pod Overlay | **No** | Frontend/Backend web application querying `hubble-relay` strictly over internal cluster IP. |

---

## Detailed Component Analysis

### 1. Cilium Agent (`ds/cilium`) — **No Label Needed**
* **Execution Context:** `hostNetwork: true`, `privileged: true`.
* **Rationale:** The Cilium agent hooks eBPF programs directly into physical host network interfaces (e.g., `eth0`). Because it operates within the host's root network namespace, its outbound traffic to the K8s API server does not pass through container veth pairs or eBPF `endpointSelector` network policy checks. Attaching container-level egress labels to `cilium-agent` is redundant.

### 2. Cilium Operator (`deploy/cilium-operator`) — **Requires Egress Label**
* **Execution Context:** Standard Pod Network (`hostNetwork: false`).
* **Rationale:** The operator handles garbage collection, IPAM allocations, node allocations, and syncs custom resources (`CiliumNode`, `CiliumEndpoint`, `CiliumIdentity`). Because it resides within the Pod overlay network, its outbound HTTPS traffic to `10.96.0.1:443` (or direct control-plane IP) is subject to default-deny egress `CiliumClusterwideNetworkPolicy` rules.
* **Implementation:** Inject `athanor.io/allow-apiserver-egress: "true"` under `operator.podLabels` in the `HelmRelease`.

### 3. Hubble Relay (`deploy/hubble-relay`) — **No Label Needed**
* **Execution Context:** Standard Pod Network.
* **Rationale:** Hubble Relay acts as a centralized telemetry collector. It queries the local Cilium agents over internal gRPC streams (`4244`) to aggregate flow data. It has no operational requirement to query the Kubernetes API server.

### 4. Hubble UI (`deploy/hubble-ui`) — **No Label Needed**
* **Execution Context:** Standard Pod Network (Frontend + NGINX/Node backend).
* **Rationale:** The UI queries `hubble-relay` via `hubble-relay.kube-system.svc.cluster.local:4245` to draw network topology graphs. It does not interface with the Kubernetes API server directly.

---

## Security Identity Whitelist (mirror — SSOT is the HelmRelease)

Cilium builds eBPF security identities ONLY from labels matching the `labels:`
patterns in `base/helm-release.yaml` (plus Cilium auto-added defaults:
`reserved:.*`, `io.kubernetes.pod.namespace`, `io.cilium.k8s.namespace.labels`,
policy cluster/serviceaccount, `app.kubernetes.io`). A selector on a
non-participating key is valid YAML matching NOTHING under default-deny.
Always trace a candidate key there BEFORE authoring policy
(see `docs/conventions/cilium-selector-standard.md` Gate B).

Live list (helm-release `labels:`, `k8s:`-source prefixes):

```yaml
labels:
  - "k8s:io.kubernetes.pod.namespace"
  - "k8s:app.kubernetes.io"
  - "k8s:athanor.io"
  - "k8s:k8s-app"
  - "k8s:gateway.networking.k8s.io"
  - "k8s:cnpg.io"
```

Operational notes: changing the list needs agent+operator restart
(`kubectl rollout restart -n kube-system ds/cilium`) and applies to NEW
identities only. Two entries (`k8s:app.kubernetes.io`,
`k8s:io.kubernetes.pod.namespace`) are suspected redundant vs auto-defaults —
kept deliberately until proven via staged test (see convention audit queue).

Flagged gap (open, not applied): §3 above prescribes
`athanor.io/allow-apiserver-egress: "true"` on `operator.podLabels`, but the
live HelmRelease carries only `component` + `role`. Either apply it or remove
the prescription — a prescribed-but-absent label is drift.

# Cilium Ingress & Gateway API Infrastructure Baseline

This directory manages the core networking data plane, advanced eBPF routing mechanisms, and Layer 7 Ingress infrastructure for the `athanor` cluster.

## 🧭 Ingress & Gateway Architecture Summary

Our ingress strategy leverages Cilium's native Gateway API controller, which automatically provisions an optimized, user-space Envoy proxy instance to manage Layer 7 routing regulations (`HTTPRoute`).

Traffic traversing this edge boundary relies on a dual-stage eBPF network policy enforcement pipeline:
1. **The Border Gate (`world`):** Inbound packet streams hitting the host interface card are classified under the `world` identity context. Layer 4 filtering and L2 ARP announcements happen here inside the network driver queue.
2. **The Proxy Relay (`ingress`):** Validated traffic entering the cluster is processed by Envoy. Upon forwarding to application pods, Cilium mutates the security identity token from `world` to `reserved:ingress`. Application-layer `CiliumNetworkPolicies` must explicitly trust this identity.

---

## 🛠️ Gateway API exposure standard (ADR-050, ADR-083)

Canonical model: `LoadBalancer` Service → Cilium LB IPAM → L2 announcement.

- `gatewayAPI.hostNetwork.enabled: false` (`base/helm-release.yaml` SSOT).
- `spec.service.type: LoadBalancer` (`base/networking/gateways/gatewayclassconfig.yaml` SSOT).
- `hostNetwork: true` and `NodePort` for Gateway listeners are **rejected** by ADR-050 (Accepted) and ADR-083 (Proposed, reaffirms 050). Do not enable them to solve host-local access; node consumes apps via ClusterIP (ADR-083).

Not to be confused with datapath `hostNetwork`: `cilium-agent` (and currently `cilium-envoy`) run `hostNetwork: true` at the pod level — that does NOT mean Gateway API host-network mode is enabled.

### Advanced parameters (override reference only, not production targets)

The underlying configuration constraints are declared via the **`CiliumGatewayClassConfig`** CRD (`ciliumgatewayclassconfigs.cilium.io`). Changing any of these breaks the ADR-050 standard — treat as intentional architecture decision, never as routine tuning.

| Target Spec Parameter | Production Target Value | Strategic Intent / Rationale |
| :--- | :--- | :--- |
| **`spec.service.type`** | `LoadBalancer` (standard) | Canonical per ADR-050. `NodePort` rejected: bypasses LB IPAM pool. Only if external upstream routers manage the VIP pool directly, as explicit ADR amendment. |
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
 
- Gateway: Only the apps being exposed need to receive traffic from the Cilium Gateway.

