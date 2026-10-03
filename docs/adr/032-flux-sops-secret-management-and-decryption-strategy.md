# ADR 032: Multi-Recipient SOPS Identity Segregation and Native Environment-Injected OpenTofu Secrets Bootstrap

* **Status:** Accepted
* **Date:** 2026-07-30
* **Deciders:** Infrastructure Maintainer
* **Technical Domain:** Cryptography / Identity & Access Management (IAM) / GitOps Architecture
* **Target Environment:** `athanor` Homelab Cluster (k3s Single-Node)

---

## Context & Problem Statement

Managing secrets in a GitOps repository via SOPS requires a clear boundary between human interactive operations (local terminal/editor execution) and automated in-cluster reconciliation (FluxCD `kustomize-controller`).

Initially, cluster bootstrap secrets were evaluated under an ambiguous key management model:
1. **Single-Identity Coupling Risk:** Relying on a single Age key pair for both workstation operations and cluster controller reconciliation creates privilege escalation paths and prevents independent key rotation.
2. **Keyring Parsing Fragility:** Storing all Age identities inside a single `~/.config/sops/age/keys.txt` file forced fragile runtime parsing logic (`exec()` subshells, positional `sed`/`awk` extraction) when passing keys into OpenTofu variables (`var.age_private_key`).
3. **Interactive Bootstrap Blockers:** Lacking an explicit, headless secret injection strategy caused OpenTofu (`tofu apply`) to pause execution and prompt interactively for unset sensitive variables.

A formalized decision is required to define the identity segregation model, the `.sops.yaml` multi-recipient rules, and the native workstation environment variable injection strategy.

---

## Decision Drivers

* **Cryptographic Identity Segregation:** Decoupling human interactive credentials (`aner-artix-athanor`) from machine automation credentials (`flux-operator-athanor`).
* **Non-Interactive Automation (Headless Execution):** Ensuring `tofu apply` runs seamlessly without manual variable entry or plaintext secret commitments to Git.
* **Deterministic File I/O:** Eliminating fragile subshell invocations (`exec()`, regex, line index parsing) in favor of native, isolated file-reading directives (`read_file`).
* **Zero-Downtime Secret Editing:** Retaining local developer capability to inspect and edit SOPS-encrypted manifests natively in Neovim without exposing cluster-side private keys.

---

## Architectural Decision

It is decided to:

1. **Establish Dedicated Age Key Files:** Isolate distinct Age identities into dedicated, restricted-permission files inside `~/.config/sops/age/`:
   * `aner-artix-athanor.txt` (via symlink `keys.txt`): Primary workstation developer identity.
   * `flux-operator-athanor.txt`: Dedicated, non-interactive cluster controller identity.
   * `athanor-backup-key.txt`: Cold-storage recovery key.

2. **Implement Multi-Recipient Asymmetric Encryption:** Configure `.sops.yaml` at the root of the repository to encrypt every secret payload against both public keys simultaneously:
   ```yaml
   creation_rules:
     - path_regex: .*\.yaml$
       age: >-
         age1_ANER_ARTIX_ATHANOR_PUBLIC_KEY_,
         age1_FLUX_OPERATOR_ATHANOR_PUBLIC_KEY_
```

## Consequences
