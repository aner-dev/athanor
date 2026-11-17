# Secret Management & Cross-Namespace Access
**Status:** Decided  
**Date:** 2026-03-31  
**Context:** Homelab 'Athanor' - K3s, FluxCD, Cilium Gateway (Gateway API), OpenBao, ESO.

## 1. The Synthesis (Executive Summary)

* **ESO Authority:** The External Secrets Operator (ESO) operates across all namespaces because of Kubernetes **RBAC** (ClusterRole/Binding). It is a system-level "Courier" pre-authorized by the administrator.
* **The ReferenceGrant:** This is the modern "gate" required for **cross-namespace** sensitive data access. It allows a consumer (like the Cilium Gateway) to "reach across" the namespace wall without needing global permissions.
* **Undeniable TLS:** HTTPS is mandatory for secure application exposure; the Cilium Gateway acts as the central point for handling these handshakes.
* **The Two-Object Reality:** An "External Secret" physically consists of **two objects**: the source entry in **OpenBao** (its shape declared in `contracts/contract.yaml` — see §8) and the **corresponding** Kubernetes Secret copy synchronized by ESO.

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
1.  **OpenBao** holds the material, and `mise run bao:converge` creates the entry from the shape declared in `contracts/contract.yaml` (§8). **Tofu no longer writes payloads**: the declarative `app_secrets` path was unwired and removed (ADR-088 §7).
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
`infrastructure/controllers/extended/security/stakater-reloader/base/helm-release.yaml`; the upstream default is `false`,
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

**deSEC API tokens (provider-managed, `rotationClass: external`).**
Workload tokens are created/scoped/revoked through the deSEC REST API
(`POST|GET|DELETE /api/v1/auth/tokens/`, per-rrset `policies`), never the
web UI. The managing token itself needs `perm_manage_tokens` and is minted
once by a human (UI or one API call); workload tokens keep it `false`.
Rotation = provider ceremony first, then
`mise run bao:converge -- --rotate-external --rotate k8s/<ns>/<app>.<prop>`
(§C), force-sync, verify by effect (ESO `Ready`, a DNS write succeeds).
Live probe 2026-11-09: the cert-manager DNS-only token answers the token
endpoint with `403 Invalid token` — expected without `perm_manage_tokens`,
not proof the token is dead (check ESO sync for that).

## 8. Payload contract

Every payload ESO projects into the cluster has its **shape** declared in git, in one file:
`contracts/contract.yaml`. Material never leaves OpenBao.

### Why the contract exists

The same payload used to be declared three times — in the seeding script, in the
`ExternalSecret` manifests, and in the live KV records — and the three disagreed: the script wrote
14 records while the cluster held 7, and where they overlapped the key names diverged. Nothing
named the canonical spelling, so it regressed silently once. The contract is now the single
statement of shape that converge writes and audit checks.

Three concerns have three homes (ADR-088 §1):

| Concern | Content | Home |
| :--- | :--- | :--- |
| **K1 shape** | namespace, path, properties, generators, rotation, target Secret and keys | git: `contracts/contract.yaml` |
| **K2 material** | the values | **OpenBao only** |
| **K3 projection** | `ExternalSecret` manifests | git, derived from K1 |

### The rules

* **Naming:** one `ExternalSecret` per responsibility, and `metadata.name`, `spec.target.name` and
  the contract's `target.secretName` are the *same* string: `<app>-<responsibility>`, where
  `responsibility` comes from a closed vocabulary (`secrets`, `db`, `admin`, `metrics`, `backup`,
  `config`, `s3`, `runner`, `cookie`). The app prefix names the *payload owner*, not the namespace
  it is projected into, so one `rustfs-secrets` record can project into both `rustfs` and
  `openbao`.
* **Path and key form:** the canonical `remoteRef.key` and the storage hierarchy are the same
  **mount-relative** string, `k8s/<namespace>/<app>[/<component>]`. `secret/data/...` and
  `secret/metadata/...` are API-level forms for OpenTofu policies and CLI commands, never for
  `remoteRef.key`: ESO strips the mount and the `data/` segment, which is why the wrong spelling
  passed silently. The store declares `path: secret`, `version: v2`.
* **Properties are `snake_case`, one spelling, no aliases.** `api_token`, never `api-token` and
  `token` side by side.
* **Target keys are independent of property names.** `target.keys` maps a `snake_case` property to
  whatever key the consumer needs — `runner_uuid` → `RUNNER_UUID`, `db_username` →
  `FORGEJO__DATABASE__USER`. The audit accepts the difference; the consumer's spelling is not the
  contract's spelling.
* **Generators** produce a declared property when converge creates it: `random:hex32`,
  `random:b64-32`, `external:ENV_NAME` (refused when the variable is unset), `human-ceremony`
  (converge cannot supply it), `preserve` (never generated; converge refuses if it is missing),
  `adopt:<OLD>` (never generated; copies the live value of a legacy spelling — §9).
* **Every property declares its rotation class**, described below.

### Rotation classes

KV has no rotation engine: a value changes only when something writes it. So readiness is paid in
the *schema*, before any write privilege exists:

| `rotationClass` | Owner today | What actually rotates it |
| :--- | :--- | :--- |
| `certificate` | `cert-manager` | in-place renewal; Reloader rolls the consumer (§7) |
| `database` | `cloudnative-pg` | `DatabaseRole` update, then ESO reads the result |
| `external` | the provider / operator | provider API first, then `converge --rotate` |
| `generated` | `converge` | `converge --rotate`; `rotationOwner` is **mandatory** |
| `none` | nobody | static value; the audit reports it, nothing rotates it |

The audit fails a `generated` property with no `rotationOwner`. That failing audit — not a
calendar reminder — is the trigger for granting a write identity later. **No write identity is
granted today**; the push reconcilers stay disabled (ADR-088 §5).

### Commands

```bash
mise run bao:converge                                  # additive: create missing records/properties
mise run bao:converge -- --rotate k8s/<ns>/<app>.<prop> # explicit rotation, never implicit
mise run bao:converge -- --adopt-alias OLD=NEW          # activate a declared adopt:<OLD> (§9)
mise run bao:audit                                     # contract ↔ rendered manifests (CI-safe)
mise run bao:audit --live                              # adds contract ↔ live KV (names only)
bash scripts/validate-secrets-contract.sh              # the CI gate
```

Converge is additive: it creates what is missing and never rotates silently. An `external:`
payload whose variable is unset is refused rather than invented. A daily Flux `CronJob`
(`payload-audit`, 06:30, in `external-secrets`) runs the live audit in-cluster and posts the drift
to the `flux-alerts` ntfy topic.

**Verify by effect** (§6): an entry is proven by its `ExternalSecret` reaching
`Ready=True` / `SecretSynced`, never by reading the resulting `Secret`.

### Limits

* Single-node homelab: one `ClusterSecretStore` (`openbao-store`) whose role can read all `k8s/*`.
* Provider-side rotation is still a human ceremony; converge will not invent an `external:` value.
* The audit proves **shape**, not that a value is correct.
* The audit does **not** prove **consumer-side key coverage**: it never resolves a consumer's
  `secretKeyRef` against the target Secret's keys. A workload can read a key the projected Secret
  never carries and the audit stays silent, because the consumer side is not part of the contract's
  own shape. Two such gaps are known today (names and key names only):
  * `victoriametrics-metrics`: the VM backup CronJob
    (`infrastructure/controllers/extended/observability/victoriametrics/base/storage/metrics-backup.yaml`)
    reads `VM_SNAPSHOT_AUTH_KEY`, `S3_ACCESS_KEY` and `S3_SECRET_KEY` from that Secret, but the
    ExternalSecret projects only `VM_SNAPSHOT_AUTH_KEY`, `VMAGENT_RELOAD_AUTH_KEY` and
    `BLACKBOX_AUTH_TOKEN` — `S3_ACCESS_KEY` and `S3_SECRET_KEY` are not provided.
  * `velero-s3`: the ExternalSecret projects a single key, `token`, and ADR-082 records that this
    shape does not match the HelmRelease `secretContents` shape.

  Neither gap is fixed by the contract: both need a manifest change, which this track does not own.
* The contract's coverage is enforced with a bounded, named allowlist
  (`contracts/contract-allowlist.yaml`): a gap that is not listed there is an **error**, not a
  warning.

#### What the audit reports

| Label | Meaning |
| :--- | :--- |
| `WARN unknown-manifest` | an `ExternalSecret` has no contract payload; the id is on the allowlist |
| `WARN missing-manifest` | a contract payload has no manifest; the id is on the allowlist |
| `INFO rotation-none` | a property nobody rotates (`rotationClass: none`) |
| `INFO live-extra` | the live record carries a property the contract does not declare |
| `ERROR unknown-manifest` | an `ExternalSecret` has no contract payload and is **not** on the allowlist |
| `ERROR missing-manifest` | a contract payload has no manifest and is **not** on the allowlist |
| `ERROR live-missing-record` | a declared KV record does not exist live |
| `ERROR live-missing-property` | a declared property is absent from the live record |
| `ERROR live-unavailable` | OpenBao unreachable or `bao` missing; operational failure, never drift |
| `ERROR contract-schema` | the contract is missing, unparseable or malformed |
| `ERROR allowlist-schema` | the allowlist is missing, unparseable or malformed |

Exit codes: `0` clean, `1` drift or an unreadable/invalid contract, allowlist or manifest,
`2` usage error (a malformed argument). The coverage labels are above; the script also emits
naming, key-form, path-match, property-case, property-declared, target-name, target-keys,
store-exists, rotation-owner, reachability and manifest-unreadable errors — run
`grep -oE '(error|warn|info) [a-z-]+' mise/tasks/cluster/bao-audit` for the authoritative list.

The normative schema and the full rule set live in
[the external-secrets contract convention](../conventions/external-secrets-contract.md); the
decision and its trade-offs in [ADR-088](../adr/088-secret-payload-contract.md).

## 9. Adopting a property spelling (adopt alias)

A property whose KV spelling predates the contract cannot simply be renamed: converge is
additive-only (§8), it never renames and never deletes. Renaming used to mean rotating the
credential at the provider — a ceremony for a change of *name*. The adopt alias separates the two:
it copies the live value from the legacy spelling to the canonical one, once, without touching
material. The normative text is convention §7; the decision is
[ADR-095](../adr/095-openbao-adopt-alias-without-rotation.md).

This repository currently declares three pending migrations:

| Path | Legacy property (OLD) | Canonical property (NEW) | Target Secret |
| :--- | :--- | :--- | :--- |
| `k8s/cert-manager/desec` | `api-token` | `api_token` | `cert-manager-secrets` / `cert-manager` |
| `k8s/forgejo-runner/forgejo-runner` | `RUNNER_UUID` | `runner_uuid` | `forgejo-runner` / `forgejo-runner` |
| `k8s/forgejo-runner/forgejo-runner` | `RUNNER_TOKEN` | `runner_token` | `forgejo-runner` / `forgejo-runner` |

### Preconditions

* The legacy property must exist in the live record. Legacies are never declared in the contract —
  they are `live-extra` information — so the only way to see them is by name, through the audit.
  Never read the record itself (§6).

```bash
mise run bao:audit --live     # names only: the pending pair shows as a warning
```

* The contract must declare each pair as `adopt:<OLD>`. It does today
  (`contracts/contract.yaml`), so the repository sits in a deliberate **declared pending** state:
  auditable in git, holding no material.

### The run

An unactivated pair aborts the whole converge run, so one invocation carries **all** pending
overrides. A partial adoption is impossible by design: either every declared pair is activated and
consistent, or nothing is written anywhere.

```bash
mise run bao:converge -- \
  --adopt-alias api-token=api_token \
  --adopt-alias RUNNER_UUID=runner_uuid \
  --adopt-alias RUNNER_TOKEN=runner_token
```

`--adopt-alias` is repeatable, one `OLD=NEW` pair per occurrence, and each pair is validated
against the contract before any write: it must match exactly one declared `adopt:<OLD>` property.
The override is explicit so that a migration never happens by accident.

### Verify by effect

The audit must report each pair as completed instead of pending:

```bash
mise run bao:audit --live
# expect: INFO adopt-alias: api-token→api_token
# expect: INFO adopt-alias: RUNNER_UUID→runner_uuid
# expect: INFO adopt-alias: RUNNER_TOKEN→runner_token
```

The projection then has to prove it, which is the only check that matters. Conditions only — never
a Secret value (§6):

```bash
kubectl get externalsecret -n cert-manager cert-manager-secrets \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}{"\n"}'
kubectl get externalsecret -n forgejo-runner forgejo-runner \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}{"\n"}'
```

Both must be `True`. While a pair is still pending, ESO cannot find the canonical property and the
`Ready` condition stays `False` — that failing projection is what the migration repairs.

### Failure modes

| Message | Meaning | What to do |
| :--- | :--- | :--- |
| `declares adopt:<OLD>; run with --adopt-alias OLD=NEW` | a declared pair is still pending; converge wrote nothing | re-run with every pending override |
| `has nothing to adopt: live property OLD is missing` | OLD is not in the record | do not force it: the migration does not apply to that record |
| `matches no declared adopt property` | the override does not match the contract (wrong OLD, wrong NEW, or a pair already retired) | fix the pair against `contracts/contract.yaml` |
| `matches more than one declared adopt property` | the pair is ambiguous across payloads | activate the pair per property; the contract needs one declaration per pair |
| `--adopt-alias source OLD is duplicated` | the same OLD was passed twice with different targets | pass it once |
| `declares adopt:OLD and is not rotatable` | `--rotate` on an adopt property | use the provider ceremony, not `--rotate` (§7) |

### After the ceremony

The adoption is a one-shot migration of a value, not a permanent alias. Once each NEW property
holds the legacy material:

* the transitional `adopt:` declaration is retired in a later change by restoring the property's
  real generator (`external:ENV_NAME`) in the contract;
* from then on the normal path applies again: rotate at the provider first, then
  `mise run bao:converge -- --rotate k8s/<ns>/<app>.<property>` (§7);
* the legacy property stays in the record as information. Converge never deletes it, and nothing
  in this ceremony rewrites it.
