# ADR-050: Standardize Cilium Gateway API Exposure Through LoadBalancer Services

## Status

Accepted

## Date

2026-08-28

## Deciders

DevOps / Platform Engineering

## Technical Domain

Networking (Cilium), Gateway API, Load Balancing, GitOps

## Context and Problem Statement

The `athanor` cluster uses Cilium's native Gateway API controller as the ingress and Layer 7 traffic boundary. The cluster defines separate `GatewayClass` and `Gateway` resources for internal and external traffic:

* `cilium-internal` → `internal-gateway`
* `cilium-external` → `external-gateway`

Cilium Gateway API generates the Envoy-facing Kubernetes Services for these Gateway resources. The generated Services currently appear as:

```yaml
type: NodePort
```

for both:

```text
cilium-gateway-internal-gateway
cilium-gateway-external-gateway
```

The repository does not explicitly declare these Services as `NodePort`; they are controller-generated resources owned by their respective `Gateway` objects.

The cluster already has a Cilium LoadBalancer IPAM configuration:

```yaml
apiVersion: cilium.io/v2
kind: CiliumLoadBalancerIPPool
metadata:
  name: home-lan-lb-pool
spec:
  blocks:
    - cidr: "192.168.1.192/29"
  serviceSelector:
    matchLabels:
      athanor.io/l2-announced: "true"
```

The intended networking architecture is to expose Gateway API Envoy Services through Cilium's LoadBalancer implementation, obtain addresses from the dedicated LAN LoadBalancer IP pool, and advertise those addresses through Cilium L2 announcements.

Cilium Gateway API also provides a `hostNetwork` configuration for exposing Envoy listeners directly on the node network. This is not the desired exposure model for the `athanor` cluster because it bypasses the intended Kubernetes `LoadBalancer` Service → Cilium LB IPAM → L2 announcement path.

The Helm configuration therefore requires:

```yaml
gatewayAPI:
  hostNetwork:
    enabled: false

enableLBIPAM: true
```

The immediate operational question is whether the existing controller-generated `NodePort` Services will converge to the desired `LoadBalancer` Services after the Cilium HelmRelease is reconciled.

## Decision Drivers

* Use Cilium's native LoadBalancer IPAM for Gateway API exposure.
* Integrate Gateway API Services with the existing LAN LoadBalancer IP pool.
* Preserve L2-based advertisement of LoadBalancer addresses.
* Avoid exposing Gateway listeners directly through host networking.
* Keep Gateway Service configuration controller-managed rather than manually maintaining generated Services.
* Maintain a declarative GitOps architecture in which Helm values define Cilium behavior and Gateway resources define routing intent.
* Avoid introducing a `CiliumGatewayClassConfig` override unless the default Gateway API Service behavior proves insufficient.
* Maintain a clear separation between Gateway routing configuration and infrastructure-level IP allocation.

## Considered Options

### Option 1: Enable Gateway API Host Networking

Configure:

```yaml
gatewayAPI:
  hostNetwork:
    enabled: true
```

Envoy listeners would bind directly to the host network rather than being exposed through the normal Kubernetes LoadBalancer Service model.

**Rejected.**

Host networking bypasses the intended LoadBalancer IPAM architecture and makes the Gateway listener exposure dependent on node interfaces rather than Cilium-managed LoadBalancer addresses.

### Option 2: Retain Generated NodePort Services

Continue using the currently observed:

```yaml
type: NodePort
```

Services for the Gateway API Envoy instances.

**Rejected as the target architecture.**

NodePort does not consume the cluster's dedicated Cilium LoadBalancer IP pool as the primary Service exposure mechanism. It therefore does not express the intended LAN VIP architecture.

### Option 3: Use Cilium LoadBalancer Services with LB IPAM and L2 Announcement

Disable Gateway API host networking and enable Cilium LoadBalancer IPAM:

```yaml
gatewayAPI:
  hostNetwork:
    enabled: false

enableLBIPAM: true
```

Allow the Cilium Gateway API controller to manage the generated Envoy Services and allow Cilium LB IPAM to allocate addresses from the configured `CiliumLoadBalancerIPPool`.

**Chosen.**

### Option 4: Explicitly Configure `CiliumGatewayClassConfig`

Create a `CiliumGatewayClassConfig` and explicitly set:

```yaml
spec:
  service:
    type: LoadBalancer
```

Reference that configuration from the relevant `GatewayClass` resources.

**Deferred.**

Cilium exposes this mechanism for explicitly overriding the generated Gateway Service type. However, no `CiliumGatewayClassConfig` resources currently exist in the cluster, and the desired architecture is compatible with Cilium's normal LoadBalancer-based Gateway API model. An explicit override will only be introduced if reconciliation with the standard configuration does not produce the desired Service type.

## Decision Outcome

The `athanor` cluster standardizes Cilium Gateway API exposure on **Kubernetes `LoadBalancer` Services backed by Cilium LoadBalancer IPAM**, with host networking disabled.

The canonical Helm configuration is:

```yaml
gatewayAPI:
  hostNetwork:
    enabled: false

enableLBIPAM: true
```

The existing `CiliumLoadBalancerIPPool` remains responsible for providing LAN addresses:

```text
192.168.1.192/29
```

and the existing L2 announcement configuration remains responsible for advertising eligible LoadBalancer addresses onto the LAN.

The expected logical flow is:

```text
Client
  │
  │ LAN traffic
  ▼
Cilium L2 Announcement
  │
  │ LoadBalancer VIP
  ▼
Cilium LoadBalancer Service
  │
  ▼
Gateway API Envoy
  │
  ▼
HTTPRoute / TLSRoute
  │
  ▼
Backend Service
  │
  ▼
Application Pod
```

The generated Gateway Services remain controller-owned resources. They are not to be manually modified or duplicated in the repository.

After changing the Helm values, the Cilium HelmRelease must be reconciled and the generated Services inspected to verify convergence to the intended `LoadBalancer` type.

## Operational Verification

The configuration change is considered successfully applied only after verifying the following:

### 1. HelmRelease reconciliation

```bash
flux reconcile helmrelease -n flux-system cilium-hr
```

### 2. Cilium configuration

Verify that the rendered Cilium configuration reflects:

```text
Gateway API enabled
Gateway API host networking disabled
LoadBalancer IPAM enabled
```

### 3. Gateway Services

Verify:

```bash
kubectl get svc -n kube-system | grep cilium-gateway
```

The expected Service type is:

```text
LoadBalancer
```

rather than:

```text
NodePort
```

### 4. LoadBalancer address allocation

Verify that the Gateway Services receive addresses from the configured Cilium LoadBalancer IP pool.

### 5. Gateway status

Verify that both `Gateway` resources report accepted and programmed conditions and expose the expected address.

### 6. L2 advertisement

Verify that the assigned LoadBalancer addresses are advertised on the LAN by the configured Cilium L2 announcement policy.

## Positive Consequences

* **Native Cilium LoadBalancer integration:** Gateway API exposure uses the same Cilium LoadBalancer infrastructure as other cluster services.
* **Deterministic LAN VIP allocation:** Gateway addresses can be allocated from the dedicated `home-lan-lb-pool`.
* **L2-based service exposure:** LoadBalancer addresses can be advertised directly onto the LAN without requiring host-network listeners.
* **Cleaner Gateway abstraction:** `Gateway` and `HTTPRoute` resources describe traffic intent while Cilium manages the underlying Envoy Service.
* **No manually managed generated Services:** Controller ownership remains intact.
* **Consistent networking architecture:** Gateway API follows the same LoadBalancer IPAM model as the rest of the cluster's externally exposed services.
* **Reduced coupling to node networking:** Gateway listener availability does not depend on binding Envoy directly to host interfaces.

## Negative Consequences

* Existing controller-generated `NodePort` Services may require reconciliation before their configuration converges to the desired state.
* LoadBalancer IP allocation introduces dependency on the correctness of Cilium LB IPAM and L2 announcement configuration.
* The available LAN address pool is finite and must be sized according to the number of LoadBalancer Services requiring addresses.
* Troubleshooting requires understanding the interaction between Gateway API, generated Services, Cilium LB IPAM, and L2 announcements.
* If Cilium's default Gateway API Service behavior does not produce the required `LoadBalancer` type, an explicit `CiliumGatewayClassConfig` may become necessary.

## Consequences for Repository Design

The repository should **not** add manifests for:

```text
cilium-gateway-internal-gateway
cilium-gateway-external-gateway
```

because these Services are generated and owned by their corresponding `Gateway` resources.

The repository should instead contain:

1. Cilium Helm configuration controlling Gateway API and LB IPAM behavior.
2. `GatewayClass` resources defining the Cilium Gateway controller.
3. `Gateway` resources defining internal and external listeners.
4. `HTTPRoute` / other Gateway API route resources defining application traffic.
5. `CiliumLoadBalancerIPPool` resources defining available VIP ranges.
6. Cilium L2 announcement policies defining which LoadBalancer addresses are advertised.

This preserves the desired declarative ownership hierarchy:

```text
HelmRelease
    │
    └── Cilium capabilities
          │
          ├── Gateway API
          └── LoadBalancer IPAM
                    │
                    ▼
             Gateway / GatewayClass
                    │
                    ▼
             Generated Envoy Service
                    │
                    ▼
              LoadBalancer VIP
                    │
                    ▼
              L2 Announcement
                    │
                    ▼
                   LAN
```

## Future Considerations

A `CiliumGatewayClassConfig` should be introduced only when GatewayClass-specific Service behavior must be explicitly overridden.

If required, the configuration can explicitly select:

```yaml
spec:
  service:
    type: LoadBalancer
```

along with other Service-level parameters such as `externalTrafficPolicy`.

Such an override should remain an intentional architectural decision rather than a workaround for stale generated resources. Existing generated Services must first be reconciled and the resulting Cilium controller behavior verified.

## References

* Cilium Gateway API configuration and Service exposure behavior.
* Cilium `CiliumGatewayClassConfig` API for parameterizing GatewayClass-generated resources.
* Existing `home-lan-lb-pool` `CiliumLoadBalancerIPPool` configuration in the `athanor` cluster.
* Existing Cilium L2 announcement configuration.

