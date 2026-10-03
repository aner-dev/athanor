# ADR 029: Selection of FluxCD Native SOPS/Age Over ESO+OpenBao for Core Alerting Secret Management

* **Status:** Accepted
* **Date:** 2026-07-23
* **Deciders:** Infrastructure Maintainer
* **Technical Domain:** Security Architecture / Observability & Secret Governance
* **Target Environment:** `athanor` Homelab Cluster (k3s Single-Node)

---

## Context & Problem Statement

The `athanor` cluster utilizes **OpenBao** alongside the **External Secrets Operator (ESO)** as its primary, centralized secret engine for application and platform workloads. However, critical observability and alerting components—specifically `VMAlertmanager` and `FluxCD Notification Controller`—require sensitive credentials (such as `ntfy` bearer tokens and Forgejo Personal Access Tokens) to dispatch alerts regarding cluster health and deployment states.

We must decide whether to route core alerting credentials through the centralized ESO + OpenBao pipeline or to decouple the alerting secret delivery by leveraging FluxCD's native **SOPS with Age** encryption directly within Git.

---

## Decision Drivers

* **High Availability & Fault Tolerance:** Ensuring cluster alerts are delivered during critical system outages or control-plane failures.
* **Elimination of Circular Dependencies:** Preventing architectural deadlocks where an outage in the secret engine disables the notification system required to alert the maintainer of that very outage.
* **Operational Simplicity:** Minimizing runtime moving parts along the critical path of incident response on a single-node host.
* **GitOps Alignment:** Maintaining declarative, encrypted secrets directly inside Git without exposing unencrypted values in version control.

---

## Comparative Architectural Analysis

| Dimension | ESO + OpenBao Path | FluxCD Native SOPS (Age) Path |
| :--- | :--- | :--- |
| **Secret Lifecycle** | **Dynamic & Centralized.** Fetched from OpenBao at runtime by the External Secrets Operator. | **Static & Decoupled.** Decrypted by FluxCD during reconciliation and stored natively in `etcd`. |
| **Dependency Chain** | `OpenBao` $\rightarrow$ `ESO` $\rightarrow$ `k8s Secret` $\rightarrow$ `VMAlertmanager` / `Flux`. | `FluxCD` (SOPS Key) $\rightarrow$ `k8s Secret` $\rightarrow$ `VMAlertmanager` / `Flux`. |
| **Failure Mode Behavior** | If OpenBao or ESO fails, secrets cannot sync. Missing or expired secrets halt `VMAlertmanager` alert dispatches. | If OpenBao or ESO fails, `VMAlertmanager` retains its native Kubernetes `Secret` and dispatches alerts normally. |
| **Operational Risk** | High circular risk: secret infrastructure failure silences the alert alerting you to the failure. | Zero dependency on secondary operators or external storage engines at runtime. |
| **Key Rotation Overhead** | Automated via OpenBao API policies. | Manual re-encryption required via SOPS CLI when keys rotate. |

---

## Architectural Decision

We decide to **use FluxCD native SOPS (Age) encryption for all secret management along the core alerting pipeline**, explicitly **rejecting the use of ESO + OpenBao** for `VMAlertmanager` and `Flux Notification Controller` credentials.

ESO + OpenBao will remain the standard secret engine for general application workloads, ingress services, and non-critical platform utilities.

---

## Rationale & Justification

1. **Resolution of the Circular Bootstrap Dependency:**
   In an incident scenario where OpenBao crashes or fails to unseal (e.g., following an improper node shutdown or storage issue), ESO becomes unable to synthesize Kubernetes secrets. If `VMAlertmanager` relied on ESO for its `ntfy` authentication token, it would fail to dispatch the critical alert *"OpenBao is Down"* to the maintainer's phone. SOPS guarantees that `VMAlertmanager` credentials exist as native Kubernetes `Secret` objects in `etcd`, remaining fully functional even if OpenBao is offline.

2. **Decoupled Incident Response Path:**
   Alerting infrastructure must possess the lowest possible architectural blast radius. By utilizing FluxCD's native SOPS controller integration, secret decryption occurs at the GitOps reconciliation layer. Once applied, the target Kubernetes secret is self-contained within the `victoriametrics` namespace.

3. **Appropriate Secret Dynamics:**
   Unlike dynamic database credentials or short-lived certificates, `ntfy` topic tokens and Forgejo webhook secrets are static, low-churn credentials. Storing them as SOPS-encrypted manifests in Git introduces zero noticeable operational maintenance while providing maximum resilience.

---

## Consequences

### Positive
* **Uninterrupted Alerting:** Guarantees that `VMAlertmanager` and `ntfy` can issue alerts during total failures of the OpenBao/ESO secret stack.
* **Reduced Runtime Complexity:** Removes two controller dependencies (`external-secrets-operator` and `openbao`) from the critical path of cluster notifications.
* **Immutable GitOps Declarations:** Secrets remain securely stored in the Git repository alongside the observability manifests using industry-standard Age encryption.

### Negative / Trade-offs
* **Bifurcated Secret Workflow:** Requires maintaining two secret workflows: OpenBao for general workloads, and SOPS CLI (`sops -e -i`) for observability/alerting secrets.
* **Manual Key Rotation:** Rotating `ntfy` or Forgejo tokens requires re-encrypting the manifest in Git using the local Age key rather than executing a single update in OpenBao.

---

## Summary Matrix

| Strategy | Failure Resilience | Operational Complexity | Decision for `athanor` |
| :--- | :--- | :--- | :--- |
| **FluxCD Native SOPS (Age)** | High (Zero dependency on secondary apps) | Low (Static manifests in Git) | **ACCEPTED** |
| **ESO + OpenBao Pipeline** | Low (Circular dependency deadlock risk) | High (Requires active API/Pod health) | **REJECTED** |

---

## References

* [FluxCD SOPS Integration Documentation](https://fluxcd.io/flux/guides/mozilla-sops/)
* [VictoriaMetrics Operator VMAlertmanager CRD Docs](https://docs.victoriametrics.com/operator/resources/vmalertmanager/)
* [ADR-028: Omission of cert-manager `disableAutoApproval` and Approver Policy Engine](028-cert-manager-auto-approval-controller-strategy.md)
