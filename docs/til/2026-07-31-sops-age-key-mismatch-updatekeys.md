# Incident Post-Mortem: Flux SOPS Decryption Failure & Key Synchronization

## Overview
During cluster deployment, Flux's `layer-02-controllers` Kustomization failed to reconcile with an Age identity decryption error:
`failed to load age identities... Recovery failed because no master key was able to decrypt the file.`

Downstream layers (`layer-03-configs`, `layer-04-apps`) stalled due to explicit `dependsOn` dependencies.

---

## Root Cause Analysis

1. **Public Key Mismatch:**
   The `sops-age` secret provisioned in the `flux-system` namespace contained the `flux-operator-athanor` Age public key (`age1mcrulh...`). However, the SOPS envelope header embedded within `mkcert-root-ca-secret.enc.yaml` and `discord-alerts-config.yaml` was encrypted using a different Age identity (`age1awc8zz...`).
2. **Non-Retroactive Configuration Rules:**
   Adding the `flux-operator-athanor` key to `.sops.yaml` did not automatically update pre-existing encrypted manifests.
3. **YAML Scalar Folding Error:**
   Initial attempts to run `sops updatekeys` failed with `invalid recipient encoding: invalid character human-readable part: s[62]=32` (ASCII space `32`). The multiline folded block scalar syntax (`>-`) in `.sops.yaml` converted newlines into space characters, corrupting the Age recipient string parser.

---

## Resolution Steps

| Step | Action | Execution |
| :--- | :--- | :--- |
| **1. Enumerate SOPS Manifests** | Isolated encrypted files with top-level SOPS metadata. | `rg -l "^sops:"` |
| **2. Fix `.sops.yaml` Formatting** | Formatted Age recipients as comma-separated values without multiline space folding. | Single-line `age:` string in `.sops.yaml` |
| **3. Synchronize Envelope Keys** | Executed `sops updatekeys` to append `age1mcrulh...` to the target files' headers. | `rg -l "^sops:" \| xargs -I {} sops updatekeys -y {}` |
| **4. GitOps Promotion** | Staged, committed, and pushed updated headers via Lazygit. | `lazygit` |
| **5. Force Reconciliation** | Instructed Flux to pull the updated commit and retry decryption. | `flux reconcile kustomization layer-02-controllers --with-source` |

---

## Key Takeaways & Best Practices
* **SOPS Metadata is State:** Modifying `.sops.yaml` applies only to new or re-keyed files. Existing files must explicitly undergo `sops updatekeys`.
* **Avoid Multiline `>-` for SOPS Keys:** Use single-line comma-separated strings or explicit YAML array syntax to avoid whitespace insertion (`s[62]=32`).
