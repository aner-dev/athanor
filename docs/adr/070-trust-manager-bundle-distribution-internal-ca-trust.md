# ADR-070: Trust Manager Bundle Distribution for Internal CA Trust

## Status
Proposed

## Amendment 2026-10-30 (fix-image-automation-trio, operator-authorized)

The `namespaceSelector` is label-gated instead of pinned to one namespace:
`matchLabels: trust.athanor.io/root-ca: "true"`. Rationale: the Flux
image-reflector-controller (flux-system) serves ImageRepositories in EVERY
app namespace, and each needs the CA via `certSecretRef` (secret must live
in the object's namespace). A per-namespace pin scales O(N) edits; the
opt-in label makes onboarding self-serve (label + `certSecretRef` line, zero
CA handling — see `docs/conventions/src-image-pipeline.md` checklist) with
a single central rotation point (OpenBao source). Precedent for labels on
namespaces: `docs/guides/namespace-label-contract.md`. The `forgejo-runner`
namespace carries the same label, so its existing trust is preserved by the
migration (no behavior change for the runner). `authorizedSecrets` needs no
change (name-only list, no namespace).

## Context
The Forgejo Runner pod requires trust in the internal homelab Certificate Authority (Athanor Homelab Root CA) to verify the TLS certificate of `forgejo.athanor.local`. Currently, the runner fails with `x509: certificate signed by unknown authority` because the container's trust store does not include the internal CA. While the host trusts this CA, containers are isolated and do not inherit the host's trust store.

Alternative approaches considered:
- Manually mounting a ConfigMap or Secret containing the CA certificate into the Forgejo Runner pod and setting `REQUESTS_CA_BUNDLE`/`SSL_CERT_FILE` environment variables. This approach requires manual rotation when the CA changes and drifts from the source of truth (cert-manager/OpenBao).
- Using trust-manager to automatically distribute the CA as a Bundle resource consumed as a Kubernetes Secret, which the runner can mount as a volume.

The homelab already has trust-manager deployed (via HelmRelease `trust-manager-hr` in the `cert-manager` namespace) and a functioning PKI (OpenBao issuer) that issues the `athanor-internal-wildcard-tls` secret containing the CA certificate.

## Decision
Enable trust-manager to write Bundle resources as Kubernetes Secrets and create a Bundle that:
- Sources the `ca.crt` key from the `athanor-internal-wildcard-tls` secret in the `cert-manager` namespace (trust namespace).
- Targets a Secret named `athanor-homelab-root-ca-bundle` in the `forgejo-runner` namespace with key `ca.crt`.

Update the Forgejo Runner HelmRelease to:
- Mount the target secret as a volume at `/etc/trust-manager/bundles/athanor-homelab-root-ca/`.
- Set environment variables `REQUESTS_CA_BUNDLE` and `SSL_CERT_FILE` to `/etc/trust-manager/bundles/athanor-homelab-root-ca/ca.crt`.

This approach:
- Leverages the existing trust-manager deployment for automated CA distribution.
- Follows the homelab convention of consuming trust material as volume-mounted files (similar to how other services consume TLS secrets).
- Ensures least-privilege by authorizing trust-manager to write only to the specific secret via `authorizedSecrets`.
- Provides automatic rotation: when the CA certificate changes (e.g., re-issued), trust-manager updates the bundle secret, and the runner picks up the change upon restart (or could be configured to reload via a sidecar if needed).

## Consequences
### Positive
- Eliminates manual CA distribution and reduces drift.
- Integrates with existing PKI and trust-manager infrastructure.
- Aligns with how other homelab services consume secrets (volume-mounted files).
- Simplifies operational workflow: CA rotation is handled automatically by trust-manager and cert-manager/OpenBao.

### Negative
- Increases secret count in the `forgejo-runner` namespace (negligible impact).
- Requires the Forgejo Runner pod to restart to pick up updated bundle (acceptable for a CI runner; restart frequency is low).
- Adds a dependency on trust-manager being operational for bundle distribution (already a critical component).

### Neutral
- The Bundle CRD is cluster-scoped but targets a specific namespace via `namespaceSelector` (empty, meaning all namespaces; however trust-manager's `secretTargets.authorizedSecrets` restricts where it can write).
- The trust-manager HelmRelease must be updated to enable `secretTargets` and authorize the target secret.

## Implementation Plan
1. Update `infrastructure/controllers/extended/security/trust-manager/base/helm-release.yaml`:
   - Set `secretTargets.enabled: true`.
   - Add `authorizedSecrets` entry for `athanor-homelab-root-ca-bundle` in namespace `forgejo-runner`.
2. Create Bundle CRD at `infrastructure/controllers/extended/security/trust-manager/base/bundle-athanor-root-ca.yaml`:
   ```yaml
   apiVersion: trust.cert-manager.io/v1alpha1
   kind: Bundle
   metadata:
     name: athanor-homelab-root-ca-bundle
     namespace: cert-manager
   spec:
     sources:
       - secret:
           name: athanor-internal-wildcard-tls
           key: ca.crt
     target:
       secret:
         name: athanor-homelab-root-ca-bundle
         key: ca.crt
       namespaceSelector: {}
   ```
3. Add the Bundle to the trust-manager kustomization (`kustomization.yaml`).
4. Update `apps/forgejo-runner/base/helm-release.yaml`:
   - Add persistence entry:
     ```yaml
     bundle-secret:
       type: secret
       name: athanor-homelab-root-ca-bundle
       globalMounts:
         - path: /etc/trust-manager/bundles/athanor-homelab-root-ca
     ```
   - Add environment variables:
     ```yaml
     - name: REQUESTS_CA_BUNDLE
       value: /etc/trust-manager/bundles/athanor-homelab-root-ca/ca.crt
     - name: SSL_CERT_FILE
       value: /etc/trust-manager/bundles/athanor-homelab-root-ca/ca.crt
     ```
5. Verify with a debug pod that the runner can TLS‑verify `https://forgejo.athanor.local`.

## Related Documents
- ADR-021: Decoupled Issuer and Workload Certs (context for internal PKI)
- ADR-033: OpenBao Raft Storage and Pre-Upgrade Gate Strategy (PKI backend)
- ADR-055: ADR Governance Standard (process for this ADR)
