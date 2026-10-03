# ADR 028: Omission of cert-manager `disableAutoApproval` and Approver Policy Engine

* **Status:** Accepted
* **Date:** 2026-07-23
* **Deciders:** Infrastructure Maintainer
* **Technical Domain:** Security Architecture / PKI & Certificate Governance
* **Target Environment:** `athanor` Homelab Cluster (k3s Single-Node)

---

## Context & Problem Statement

The `cert-manager` project introduced the `disableAutoApproval` flag (available in `v1.15.0+`) inside its controller values. When set to `true`, `cert-manager` stops automatically approving `CertificateRequest` custom resources upon creation. Instead, all incoming certificate issuance and renewal requests transition into a `Pending` state, requiring an explicit approval mechanism—typically delivered via an external policy engine such as `cert-manager-approver-policy`.

We need to evaluate whether enabling `disableAutoApproval` and deploying an auxiliary policy engine aligns with the security posture and operational model of the `athanor` homelab infrastructure, or whether it introduces unnecessary operational complexity and blast-radius risks.

---

## Decision Drivers

* **Security & Perimeter Isolation:** Protecting the local Public Key Infrastructure (PKI) and Let's Encrypt / deSEC endpoints against unauthorized or rogue certificate requests.
* **Operational Maintainability:** Minimizing administrative tax, resource overhead (CPU/RAM), and failure modes on a single-node k3s topology.
* **GitOps Alignment:** Ensuring that cluster configuration strictly reflects declarative state managed by FluxCD.
* **Blast Radius Minimization:** Preventing cluster-wide certificate issuance outages caused by misconfigured policy controllers.

---

## Comparative Architectural Analysis

| Dimension | Multi-Tenant Enterprise Environment | Single-Tenant Homelab (`athanor`) |
| :--- | :--- | :--- |
| **Trust Model** | **Zero-Trust / Untrusted Developers.** Multiple development teams deploy workloads independently onto shared clusters. | **Single-Tenant GitOps Control.** Single operator managing declarative manifests via FluxCD. |
| **Request Source** | Dynamic, ad-hoc `Certificate` or `CertificateRequest` manifests generated at runtime by various users/CI pipelines. | Pre-declared, statically audited `Certificate` manifests stored in Git. |
| **Perimeter Boundary** | In-cluster Kubernetes RBAC and Admission Controllers / Approver Policy Engine. | Git Repository RBAC, Gitea/Codeberg commit signatures, and FluxCD reconciliation. |
| **Failure Mode Impact** | Uncontrolled cert requests could consume Let's Encrypt rate limits or hijack company domains (`*.company.com`). | A policy controller misconfiguration halts all cluster-wide TLS renewals (`*.athanor.local`, `*.athanor.dedyn.io`). |
| **Operational Tax** | Justified. Dedicated platform engineering teams manage policies and CRDs. | Unwarranted. Adds extra Pods, CRDs (`CertificateRequestPolicy`), and Helm Releases to maintain. |

---

## Architectural Decision

We decide to **omit `disableAutoApproval` (leave as default `false`)** and **forgo the deployment of `cert-manager-approver-policy`**.

The `cert-manager` controller will continue operating with its native, built-in auto-approval logic for all generated `CertificateRequest` resources.

---

## Rationale & Justification

1. **Upstream GitOps Security Enforcement:**
   In the `athanor` architecture, **FluxCD is the sole cluster administrator.** No ad-hoc, untrusted, or multi-tenant workloads are created directly via `kubectl` at runtime. Because every `Certificate` custom resource must be committed to Git, the security boundary is effectively enforced **upstream at the Git repository layer** rather than downstream in the cluster API.

2. **Elimination of Operational Debt:**
   Adopting `cert-manager-approver-policy` would require:
   * Deploying an additional HelmRelease (`cert-manager-approver-policy`).
   * Maintaining cluster-wide `CertificateRequestPolicy` CRDs.
   * Configuring granular RBAC bindings for `cert-manager` service accounts.
   For a single-node setup, this represents an anti-pattern of over-engineering that yields zero net security gain.

3. **Prevention of Single-Point-of-Failure Outages:**
   Enabling `disableAutoApproval: true` without an operational policy engine immediately freezes all certificate issuance. Leaving the default auto-approval active guarantees that cert-manager dynamically handles wildcard renewals (`athanor-internal-wildcard-tls` and `athanor-public-wildcard-tls`) without operational friction.

---

## Consequences

### Positive
* **Simpler Control Plane:** Fewer running Pods and zero additional CRDs on the single-node Ryzen host.
* **Zero Maintenance Tax:** No need to write or update `CertificateRequestPolicy` definitions whenever new internal or external subdomains are created.
* **Reliable Automated Renewals:** Uninterrupted background renewals for both local `mkcert` CA and public `Let's Encrypt` / deSEC certificates.

### Negative / Trade-offs
* **No In-Cluster Request Filtering:** If an attacker gains full write access to the Kubernetes API, they could theoretically request arbitrary certificates from configured `ClusterIssuers`. (However, if an attacker gains full API access, the cluster is already completely compromised.)

---

## Summary Matrix

| Strategy | Security Boundary | Maintenance Complexity | Decision for `athanor` |
| :--- | :--- | :--- | :--- |
| **Default Auto-Approval** | Git Repository / FluxCD | Low (Native `cert-manager`) | **ACCEPTED** |
| **`disableAutoApproval` + Policy Engine** | Cluster API / Approver CRDs | High (Extra pods & policies) | **REJECTED** |

---

## References

* [cert-manager Approver Policy Documentation](https://cert-manager.io/docs/policy/approval/approver-policy/installation/)
* [ADR-026: Consolidating Gateway API Resources and TLS Wildcard Certificates in `kube-system`](026-Consolidating-Gateway-API-Resources-and-TLS-Wildcard-Certificates-in-kube-system.md)
