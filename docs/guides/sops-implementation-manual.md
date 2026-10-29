# SOPS Implementation Manual

**Scope:** the alerting-path exception (ADR-029). ESO + OpenBao is the default
for workloads; SOPS exists for the narrow lane where ESO cannot be in the
loop — `VMAlertmanager` and the Flux Notification Controller credentials
(`ntfy` bearer tokens, Forgejo webhook secrets). For the why, read
[ADR-029](../adr/029-sops-over-eso-openbao-for-alerting-path-observability.md).
For identity segregation, read
[ADR-032](../adr/032-flux-sops-secret-management-and-decryption-strategy.md).
Normative payload rules (which this manual does not repeat) live in
[the payload contract](../conventions/external-secrets-contract.md) and the
[secret-management guide](homelab-secret-management.md).

## 1. Identities (three age keys, three jobs)

| Identity | File (`~/.config/sops/age/`) | Job |
| :--- | :--- | :--- |
| `aner-artix-athanor` | `aner-artix-athanor.txt` (symlinked as `keys.txt`) | human interactive edits (Neovim, CLI) |
| `flux-operator-athanor` | `flux-operator-athanor.txt` | in-cluster decryption by `kustomize-controller` |
| `athanor-backup-key` | `athanor-backup-key.txt` | cold-storage recovery, offline |

Public keys are safe to name in git; private key files never leave their
home (mode `0600`), are never committed, and are never printed.

## 2. Multi-recipient rule (`.sops.yaml`)

Every secret payload encrypts to the human **and** the Flux public key
simultaneously, so either identity can decrypt but rotation of one never
blocks the other (ADR-032):

```yaml
creation_rules:
  - path_regex: .*\.yaml$
    age: >-
      age1_ANER_ARTIX_ATHANOR_PUBLIC_KEY_,
      age1_FLUX_OPERATOR_ATHANOR_PUBLIC_KEY_
```

Do not read the live `.sops.yaml` to "check" this — recipient fingerprints
are public, private key files are not. If the rule drifts, the failure shows
as a Flux decryption error at reconcile time, not as a local diff.

## 3. First encryption

1. Write the plaintext manifest (a `Secret` with the alerting credential).
2. Encrypt in place:

   ```bash
   sops -e -i <path-to-secret>.yaml
   ```

3. Commit the ciphertext. The Flux `Kustomization` for the alerting path must
   carry `decryption: { provider: sops }` and reference the Flux private-key
   `Secret` in `flux-system` (ADR-032: the controller identity, never the
   human one).
4. Verify by effect: the reconciled `Secret` exists **by name** and the
   consumer authenticates (alert arrives). Never decrypt-and-diff values to
   "confirm" (§6 of the secret-management guide).

## 4. `updatekeys` (adding or retiring a recipient)

When a public key changes (new workstation, new Flux identity, recovery-key
rotation):

```bash
sops updatekeys <path-to-secret>.yaml
```

This re-wraps the data key for the current recipient set without touching
the plaintext. Commit the result; verify by effect (Flux reconciles cleanly
on the next sync). No value is ever displayed during this operation.

## 5. Flux decryption wiring

- The Flux private key lives as a `Secret` in `flux-system`, provisioned
  once during bootstrap (ADR-032) — headless via environment injection into
  OpenTofu (`TF_VAR_age_private_key` style), never typed interactively and
  never committed.
- `kustomize-controller` decrypts at reconcile time and writes a native
  `Secret` into `etcd`. From there the alerting consumer reads it like any
  other `Secret`.
- If decryption breaks after a key change, see the
  [age-key-mismatch TIL](../til/2026-07-31-sops-age-key-mismatch-updatekeys.md):
  the fix is `updatekeys`, not a new secret.

## 6. Rotation by re-encryption

SOPS has no rotation engine: a value changes when a human re-encrypts it.

1. Decrypt-edit in place: `sops <file>` (editor mode — values never touch
   the shell history).
2. Save, exit, commit the new ciphertext.
3. Flux reconciles; verify by effect (the next alert authenticates).

## 7. Teller's role

Teller materialises SOPS-adjacent environment values for tooling at runtime
(e.g. provider tokens consumed by `mise` tasks). It never stores SOPS
material in git and never replaces the Flux decryption path: Teller is the
workstation-side injector, Flux SOPS is the cluster-side decryptor.

## 8. What does NOT go in SOPS

- Workload credentials (ESO + contract path — see the
  [worked example](secret-worked-example.md)).
- Anything `rotationClass: generated/database/certificate` — those rotate
  inside OpenBao or their controller, not by re-encryption.
- Root tokens, private keys, `.sops.yaml` contents quoted into chat: FORMA
  (shapes, paths, key names) is publishable, values never are — see the
  [redaction rules](../conventions/publish-redaction-rules.md).
