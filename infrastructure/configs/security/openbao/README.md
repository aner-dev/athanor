# Architectural Rule of Thumb for Openbao Athanor setup

> **Platform Infrastructure (Engine, Storage, Listener, Audit Stdout)** $\longrightarrow$ **HelmRelease HCL**
> 
> **Identity & Secrets (KV paths, Roles, OIDC Policies, AppRoles)** $\longrightarrow$ **OpenTofu (`.tf`)**

# HCL config block rationale 
- why not put it in `tofu/openbao-iac`? 
## why keeping it in the `HelmRelease` is superior?

| Metric | Server HCL (HelmRelease) | OpenTofu Provider (`vault_audit`) |
| :--- | :--- | :--- |
| **Lifecycle Readiness** | **Instant (t=0):** Active the exact second OpenBao boots. | **Delayed:** Requires pod boot $\rightarrow$ unseal $\rightarrow$ OpenTofu run. |
| **Bootstrap Audit Gap** | **Zero:** Audits unseal attempts, root token usage, and setup. | **Un-audited window:** Initial setup actions go un-logged until Tofu runs. |
| **Resilience & Coupling** | **Self-contained:** Works even if OpenTofu or API crashes. | **Coupled:** Dependent on OpenTofu provider API authentication. |
| **Storage Failure Risk** | **Zero:** `/dev/stdout` never fills up or locks the API. | Same (if set to stdout), but harder to configure via API. |


### 1. Zero Audit Gaps During Cluster Bootstrapping

If you manage the audit device via OpenTofu, OpenBao must first boot, be unsealed, and accept API connections before OpenTofu can execute `vault_audit`.

This creates a **security blind spot**: any API calls made _during_ cluster initialization or emergency unsealing happen before OpenTofu applies the audit resource, leaving those early operations un-audited.

Declaring `audit "file" "file_stdout"` inside the `config:` block of the HelmRelease guarantees that auditing is enabled at the engine kernel level **the exact millisecond OpenBao starts**.

### 2. Eliminates the "Fail-Closed" Storage Lockout

OpenBao enforces a strict security invariant: **If an audit device fails to write a record, OpenBao halts all API operations.**

When configured to write to `/dev/stdout` in the HelmRelease, logs flow directly into the container engine's pipe (`containerd`). It cannot run out of disk space, corrupt a volume, or cause OpenBao to enter a fail-closed lock state.




# TO-DO list 
## observability
- [ ] all the `vm` stack is pending 
## networking 
- [ ] all the `cilium` stack is pending (`cnp.yaml`)
  - maybe more than 1 `cnp` due to the 3 openbao's services (adding the `LoadBalancer` as the 4th)

# deployment documentation
## label strategy & standard


