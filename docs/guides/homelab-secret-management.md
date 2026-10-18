# Secret Management & Cross-Namespace Access
**Status:** Decided  
**Date:** 2026-03-31  
**Context:** Homelab 'Athanor' - K3s, FluxCD, Cilium Gateway (Gateway API), OpenBao, ESO.

## 1. The Synthesis (Executive Summary)

* **ESO Authority:** The External Secrets Operator (ESO) operates across all namespaces because of Kubernetes **RBAC** (ClusterRole/Binding). It is a system-level "Courier" pre-authorized by the administrator.
* **The ReferenceGrant:** This is the modern "gate" required for **cross-namespace** sensitive data access. It allows a consumer (like the Cilium Gateway) to "reach across" the namespace wall without needing global permissions.
* **Undeniable TLS:** HTTPS is mandatory for secure application exposure; the Cilium Gateway acts as the central point for handling these handshakes.
* **The Two-Object Reality:** An "External Secret" physically consists of **two objects**: the source entry in **OpenBao** (managed by Tofu) and the **corresponding** Kubernetes Secret copy synchronized by ESO.

---

## 2. Detailed Rationale

### A. The RBAC Logic (The Master Key)
ESO doesn't require a `ReferenceGrant` to create secrets in your application namespaces because it possesses a **ClusterRole**. 
In our "Apartment" analogy, ESO is the **Building Manager**. During installation, you gave it a master key to every mailbox. Its "nature" as an operator is to manage the lifecycle of these resources cluster-wide. It is an **active** manager of state.



### B. The Physical vs. Conceptual Secret
When we talk about a secret in this architecture, we are looking at a **Synchronized State** between two different physical databases:
1.  **Object A (OpenBao):** The encrypted entry sitting in your Vault/OpenBao database. This is your **Single Source of Truth (SSOT)**.
2.  **Object B (K8s Secret):** A Base64-encoded copy in the cluster's `etcd` store. 

ESO's job is **Reconciliation**: it constantly checks if Object B matches Object A. If they differ (State Drift), ESO updates the K8s object so the cluster **converges** to the desired state.



### C. The Namespace Wall: Cloning vs. ReferenceGrant
When the Cilium Gateway (running in the Gateway's namespace) needs to use a TLS certificate located in an app's namespace, we face the "Namespace Wall." 

| Strategy | Global Wildcard (Cloning) | ReferenceGrant (Gateway API) |
| :--- | :--- | :--- |
| **Mechanism** | Copies the secret into every namespace. | The Gateway "reaches across" to read the original. |
| **Security** | **Higher Risk.** Requires "God-mode" tokens. | **Lower Risk.** Explicit, granular permission. |
| **Philosophy** | "Broadcasting" (Public notice). | "Gating" (Private handshake). |

The **ReferenceGrant** is the "New Way." It was built specifically to avoid the security risks of the "Old Way" (where LoadBalancers had to be able to read every secret in the cluster). See [the ReferenceGrant guide](referencegrant.md) for the mechanics.



---

## 3. Implementation Logic
1.  **Tofu** creates the secret in **OpenBao**.
2.  **ESO** (using its ClusterRole) fetches it and creates a **K8s Secret** in the `<APP>` namespace.
3.  A **ReferenceGrant** is placed in the `<APP>` namespace to "open a gate" for the Gateway.
4.  **The Gateway** traverses that gate to retrieve the certificate and perform the TLS handshake.
5.  **The App** remains a "passive tenant"—it doesn't even know the certificate exists; it just receives the traffic.

---

## 4. Authentication flow diagram

How ESO authenticates to OpenBao via the Kubernetes auth method (scoped TokenRequest → short-lived JWT → Vault client token):

![ESO to Kubernetes to OpenBao authentication flow](assets/secret-management-diagram.png)

### Text version (mermaid — source of truth for review)

```mermaid
sequenceDiagram
    participant ESO as ESO Controller
    participant K8s as kube-apiserver
    participant Bao as OpenBao
    ESO->>K8s: POST TokenRequest (audience: openbao)
    K8s-->>ESO: short-lived SA JWT (~10m)
    ESO->>Bao: POST /v1/auth/kubernetes/login (Bearer JWT)
    Note over Bao: TokenReview + role check
    Bao-->>ESO: client token (TTL per role)
    ESO->>Bao: read/write secrets with client token
```

When decryption breaks in Flux reconciliation, see [TIL: SOPS age key mismatch](../til/2026-07-31-sops-age-key-mismatch-updatekeys.md).

---

## 5. RBAC governance for third-party charts

The same least-privilege lens applies to every controller we install, not just ESO: audit what charts ask for before they get it.

### Executive Summary

This document outlines my methodology for auditing Kubernetes RBAC resources provided by third-party Helm charts. The objective is to prevent "security debt" by ensuring that every external controller operates under the **Principle of Least Privilege**.

### My Initial Reasoning

When I began deploying controllers like Cilium, I questioned the necessity of the `ServiceAccount` and its corresponding `ClusterRole`. My initial hypothesis was that every subject required an "Identity Card" to interact with the K8s API.

Through iterative exploration, I refined this into a "Key-Value" mental model:
* **AuthN (Key):** The `ServiceAccount` acts as the immutable identity.
* **AuthZ (Value):** The `ClusterRole` defines the granular capabilities (permissions).

By decoupling identity from network exposure, I realized that I could harden my infrastructure by setting `automountServiceAccountToken: false` for workloads that do not require API interaction.

### Conceptual Alignment: "Inspecting RBAC from external providers"

I defined my operational approach as **"Inspecting RBAC from external providers."** While intuitive, this practice aligns with established industry standards:

| My Term | Official DevOps Terminology |
| :--- | :--- |
| Inspecting RBAC from external providers | **Supply Chain Security / Third-Party RBAC Governance** |
| Identity / Key | **Authentication (AuthN)** |
| Capabilities / Value | **Authorization (AuthZ)** |
| Additive Permission Rules | **Atomic RBAC / Principle of Least Privilege** |

### Why Manual Audit is Necessary

External providers often include "default" RBAC configurations designed for maximum compatibility rather than minimum privilege. Relying on these defaults without inspection introduces **Excessive Privilege** risk. My governance baseline requires:
1.  **Rendering:** Generating manifests locally to avoid live-cluster impact.
2.  **Audit:** Searching for high-risk targets.
3.  **Correction:** Applying Kustomize Strategic Merge Patches to remove unnecessary permissions.

#### Audit Checklist
| Target | Why it is relevant | Senior Audit Question |
| :--- | :--- | :--- |
| **Wildcards (`*`)** | Total control over a resource or group. | Does this app *really* need `*` on Nodes, or just `get/patch`? |
| **Escalation Verbs** | `escalate`, `bind`, `impersonate`. | Can this ServiceAccount create new permissions for itself? |
| **Sensitive Resources** | `secrets`, `nodes`, `certificates`. | Why is this operator reading my Vault/OpenBao secrets? |

### Audit Toolkit & CLI Reference

To perform these audits efficiently, I utilize the following toolchain:

* **`helm template`**: Renders charts into plain YAML without installing them.
* **`fd`**: Navigates the file structure (configured via `.fdignore`).
* **`rg` (ripgrep)**: Performs contextual discovery to identify sensitive keywords.
    * *Usage:* `rg -A 5 -B 5 "secrets" ./rendered.yaml`
* **`sd`**: preferred over `sed` (Rust replacement, same logic as `rg` over `grep`) for surgical analysis and rewrites.
    * *Usage:* `sd 'pattern' 'replacement' ./rendered.yaml`
* **`sed`**: legacy Unix fallback, only when `sd` semantics don't cover the case.
* **`yq`**: The industry-standard tool for parsing YAML structures.
    * *Usage:* `yq eval '.rules' ./rendered.yaml`

---

## 6. Operating rule: never dereference a live `Secret`

The cluster is a **second source of secret material**, next to the SOPS files, and the same rule
applies to it: **name the Secret, never dereference its values.** This is easy to get wrong,
because the obvious-looking commands are precisely the leaking ones — the mistake is not a
decision to read a secret, it is a column label typed while asking a different question.

| Intent | Leaks (prints values) | Safe |
| :--- | :--- | :--- |
| Which keys does it carry? | `-o custom-columns='KEYS:.data'`, `-o jsonpath='{.data}'`, `-o yaml` | `-o go-template='{{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'` |
| Does a given key exist? | the same three | the same, piped to `grep -x <key>` |
| Who owns it, how old is it? | — | `-o custom-columns=` on **`.metadata`** only |
| Did the credential actually change? | decoding `tls.crt` out of the Secret | the **effect** — see below |

`.data` *is* the values map: every option that displays it displays the secret. Only iterating the
map in a Go template and printing the key alone is safe, and that is the single idiom worth
memorising.

**The general rule the table is one instance of.** Verify by observable **effect**, never by
reading the sensitive artifact:

* A mounted credential is proven by its consumer authenticating — the pod's log, not the Secret.
* A certificate is proven by the handshake: `openssl s_client -connect HOST:PORT </dev/null |
  openssl x509 -noout -serial -dates -ext subjectAltName`. A served certificate is public; the
  Secret that holds it is not.
* A synced secret is proven by the `ExternalSecret` condition (`Ready` / `SecretSynced`).

**A leaked value is not just an untidy log line.** Agent sessions in this repo are transmitted to
a model provider, so a value printed into a transcript has already left the cluster and cannot be
un-leaked by editing anything. The remediation is rotation — delete the `Secret` and let
cert-manager or ESO reissue the material — which is cheap, and which is exactly why this rule
pays for itself.

Related roadmap: per-app secret isolation is proposed in [future-improvements/automated-app-environment.md](future-improvements/automated-app-environment.md).

## 7. Rotating a credential

Rotation is the remediation for any value that has been exposed — printed in the clear (§6), or
held by someone who should no longer hold it. It has two shapes here.

**The routine path needs no action.** `cert-manager` renews a `Certificate` by updating the
existing `Secret` **in place**, and an in-place update is what Reloader watches, so the consumer
rolls on its own.

**Rotating after an exposure.**

* **The value lives at an external source** — change it where the `ExternalSecret` reads it (the
  SOPS-encrypted manifest or OpenBao) and let it resync. `kubectl annotate externalsecret <name>
  -n <ns> force-sync=$(date +%s) --overwrite` forces the resync without editing the source. ESO
  rewrites the `Secret` in place, and the consumer rolls.
* **The private key itself is compromised** — deleting the `Secret` is the correct move:
  `cert-manager` reissues a fresh keypair, so the exposed key can never be used again.

```bash
kubectl delete secret <name> -n <ns>
kubectl get secret <name> -n <ns>     # came back? (names only — §6)
```

A delete-then-recreate is a *create* to Reloader, so this path depends on
`reloader.reloadOnCreate` being `true`. It is set `true` in
`infrastructure/.../stakater-reloader/base/helm-release.yaml`; the upstream default is `false`,
and under the default a re-created `Secret` raises **no event at all** — the consumer keeps
serving the old material until someone notices.

**Verify by effect.** The rotation is done when the consumer proves it holds the new material —
the TLS handshake for a served certificate, the consumer's own log for a mounted credential (§6).
"The `Secret` is newer" proves nothing; a re-created `Secret` once sat unread while the pod kept
the old key loaded.

**Escape hatch.** Reloader only acts on workloads carrying the annotation for the watched
resource. If a consumer still does not roll after the `Secret` changed, restart it by hand:

```bash
kubectl rollout restart deploy/<name> -n <ns>
```

Do not "make Reloader more aggressive" with `syncAfterRestart: true`: paired with
`reloadOnCreate`, it re-evaluates every tracked workload on each Reloader restart and re-rolls the
whole cluster (stakater/Reloader#1016).
