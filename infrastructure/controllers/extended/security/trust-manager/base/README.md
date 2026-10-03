# networking
## How `cert-manager` Pods Communicate

The three `cert-manager` pods (**Controller**, **Webhook**, **Cainjector**) **do not talk to each other directly over the network**.

They communicate exclusively using **decoupled, event-driven state in the Kubernetes API Server**:

- **Controller $\leftrightarrow$ Cainjector:** The controller writes/watches CRDs and Secrets. Cainjector watches those same Secrets/CRDs and updates CA bundles in API objects. All traffic goes through `kube-apiserver:6443` (which your CCNP covers).
    
- **Kube-API Server $\rightarrow$ Webhook:** When `kubectl` or Flux applies a resource, `kube-apiserver` makes an outbound API call to the `webhook` service on `10250/TCP` (covered by your CCNP's `fromEntities: [kube-apiserver]`).
    
- **Controller $\rightarrow$ Webhook:** The controller does **not** call the webhook directly; it submits resources to `kube-apiserver`, which then invokes the webhook callback.
    

Because there is **zero direct pod-to-pod network traffic** between these three workloads, allowing intra-namespace traffic adds no functional value and breaks the principle of least privilege.



## `enableCertificateOwnerRef: true`
### Rationale

When cert-manager issues a certificate, it creates a Kubernetes `Secret` containing the TLS keypair (`tls.crt` and `tls.key`).

1. **Default Behavior (`false`):** When you delete or remove a `Certificate` manifest from your Git repository, cert-manager deletes the `Certificate` resource, but the generated TLS `Secret` **remains orphaned in your cluster forever** until manually deleted with `kubectl`.
    
2. **Enabled Behavior (`true`):** cert-manager adds a Kubernetes `ownerReference` metadata block to the target `Secret`. When Flux deletes the `Certificate` CRD (e.g., when you clean up a deployment or namespace), Kubernetes garbage collection **automatically deletes the orphaned TLS `Secret`**.
## `automountServiceAccountToken`
#### Why cert-manager MUST Have Token Automounting Enabled:

1. **API Server Interaction:** cert-manager is a cluster-level operator. The controller, cainjector, and webhook pods must constantly talk to the Kubernetes API server to watch Custom Resources (`Certificate`, `Issuer`), create `Secret` objects, and run self-checks.
    
2. **Kubernetes Authentication:** Disabling `automountServiceAccountToken` stops Kubernetes from injecting the JWT API token (`/var/run/secrets/kubernetes.io/serviceaccount/token`) into the pods. If you set this to `false`, **cert-manager will crash-loop** because it loses permissions to interact with the API server.

## RBAC
- decision: *override `aggregateClusterRoles`* 
### Rationale

#### 1. Explicit `rbac.create: true` (GitOps Best Practice)

While `true` is the chart default, **explicit declaration in GitOps is always superior to implicit reliance**.

- **Self-Documentation:** Anyone auditing your repository (or you, six months from now in Neovim) can immediately see that RBAC creation is owned and managed by Flux without having to vendor or inspect the chart's upstream `values.yaml`.
    
- **Upstream Protection:** If an upstream Helm chart release ever changes a default value, explicit configuration prevents silent drift or unexpected permission loss during automated Flux upgrades.
    

#### 2. Set `rbac.aggregateClusterRoles: false` (Zero-Trust Principle)

When `aggregateClusterRoles` is `true`, cert-manager automatically binds its custom `ClusterRoles` to standard Kubernetes user-facing roles like `admin`, `edit`, and `view` using `rbac.authorization.k8s.io/aggregate-to-admin: "true"`.

In a zero-trust, security-focused homelab running OpenBao PKI:

- **Principle of Least Privilege:** You do not want every user or ServiceAccount with `edit` permissions in a random namespace to automatically inherit permissions to manipulate cert-manager `ClusterIssuers` or internal PKI secrets across the entire cluster.
    
- **Controlled Access:** Standard workloads should only interact with local `Certificate` or `Issuer` resources in their own namespaces, not global cluster-scoped issuers.


## priority class
- **Selected PriorityClass:** `infra-operations` (Value: `750000000`)
    
- **Rationale:** cert-manager operates at the exact same infrastructure tier as **External Secrets Operator (ESO)** and **FluxCD**. It is an operational dependency for applications (they need certificates to start or terminate TLS), but it is not part of the physical networking/storage datapath (`infra-foundation` / `longhorn-critical`). If resource pressure occurs, ephemeral workloads should be preempted long before cert-manager dies.
- 

# DNS & TLS Convention (Athanor Cluster)

## Wildcard Strategy
To simplify certificate management and reduce ACME rate-limiting, we use a **Wildcard Pattern** for all internal and external services.

| Scope | Domain Pattern | Issuer |
| :--- | :--- | :--- |
| **Internal (LAN)** | `*.athanor.local` | `vault-issuer` (OpenBao) |
| **External (WAN)** | `*.yourdomain.com` | `letsencrypt-desec` |

### Usage in HTTPRoutes
When defining a new `HTTPRoute`, the `hostnames:` field **must** adhere to the patterns above to ensure the Cilium Gateway can successfully attach the `athanor-wildcard-cert` secret.

> **Note:** Nested subdomains (e.g., `app.dev.athanor.local`) are NOT covered by the current wildcard and require a dedicated Certificate resource.

## TLS Strategy: Public Trust vs. Private CA

The cluster utilizes **Publicly Trusted Certificates** (Let's Encrypt via deSEC) for internal and external networking to avoid the **laborious** maintenance of a Private CA.

| Approach | Effort Level | Maintenance | Trust Level |
| :--- | :--- | :--- | :--- |
| **Public CA (deSEC/LE)** | Low | Automated (Flux + cert-manager) | Universal / Out-of-the-box |
| **Private CA (e.g., Vault)** | **Laborious** | High (Manual CA injection per device) | Internal only / Restricted |

**Decision:** Leveraging "Split-Brain DNS" with **Blocky** allows us to use public certificates for private IPs, ensuring a seamless "Green Lock" experience on all devices without manual certificate trust management.

# Issuer Redundancy
The cluster implements a "Plug-and-Play" Issuer strategy.
While deSEC is the primary provider for DNS-01 challenges, a Cloudflare ClusterIssuer is maintained as a fallback. This ensures high availability for TLS certificate renewals and prevents vendor lock-in.
