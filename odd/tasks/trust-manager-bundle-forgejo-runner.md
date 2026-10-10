# Trust Manager Bundle for Forgejo Runner TLS Trust

## Objective
Configure trust-manager to automatically distribute the internal homelab CA certificate as a Kubernetes Secret that the Forgejo Runner can consume, eliminating the `x509: certificate signed by unknown authority` error when connecting to `https://forgejo.athanor.local`.

## Problem
The Forgejo Runner pod runs in an isolated container environment and does not inherit the host's trust store. While the host trusts `Athanor Homelab Root CA`, the container has no knowledge of this CA and therefore rejects the TLS certificate presented by `forgejo.athanor.local`. Manual ConfigMap/Secret approaches require manual rotation and drift from the source of truth (cert-manager/OpenBao).

## Why
- Automates CA distribution via trust-manager, which already watches cert-manager Issuers/Certificates.
- Leverages existing PKI infrastructure (OpenBao issuer) and secrets.
- Follows homelab conventions for secret consumption (volume-mounted files).
- Reduces operational overhead and ensures trust material is always up-to-date.

## Scope
- File: `infrastructure/controllers/extended/security/trust-manager/base/helm-release.yaml` (enable secretTargets, authorize secret)
- File: `<new>` Bundle CRD (likely in `infrastructure/controllers/extended/security/trust-manager/base/` or `cert-manager` namespace)
- File: `apps/forgejo-runner/base/helm-release.yaml` (add persistence for bundle secret, set env vars)
- No changes to other apps, clusters, or Tofu infrastructure.

## Constraints
- Must not break existing trust-manager webhook or other bundles.
- Must respect least-privilege: authorize only the specific secret trust-manager may write.
- The bundle secret must be consumable as a file via volume mount.
- The Forgejo Runner must restart to pick up the new volume/env vars.

## Actionable Checklist (Tareas)
- [ ] Update trust-manager HelmRelease: set `secretTargets.enabled: true` and add `authorizedSecrets` entry for the target bundle secret in forgejo-runner namespace.
- [ ] Create Bundle CRD that:
    - Sources from secret `athanor-internal-wildcard-tls` key `ca.crt` in the trust namespace (`cert-manager`).
    - Targets a Secret (e.g., `athanor-homelab-root-ca-bundle`) in the `forgejo-runner` namespace with key `ca.crt`.
- [ ] Update Forgejo Runner HelmRelease:
    - Add a `persistence` entry to mount the bundle secret as a volume at `/etc/trust-manager/bundles/athanor-homelab-root-ca/`.
    - Add environment variables:
        - `REQUESTS_CA_BUNDLE: /etc/trust-manager/bundles/athanor-homelab-root-ca/ca.crt`
        - `SSL_CERT_FILE: /etc/trust-manager/bundles/athanor-homelab-root-ca/ca.crt`
- [ ] Verify the runner can now TLS-verify `https://forgejo.athanor.local` using a debug pod.
- [ ] Document the change in an ADR (docs/adr/ADR-trust-manager-bundle-distribution.md).

## Acceptance Criteria (por tarea)
- **Tarea de trust-manager config**: HelmRelease shows `secretTargets.enabled: true` and contains an authorizedSecrets entry matching the Bundle's target secret.
- **Tarea de Bundle CRD**: Bundle resource exists, sources the correct secret/key, targets the correct secret/namespace/key, and status shows successful sync.
- **Tarea de Forgejo Runner config**: HelmRelease includes the new persistence volume mount and env vars; the deployed pod has the secret mounted at the expected path and the env vars are set.
- **Tarea de verificación**: A debug pod exec into the runner container can successfully run `curl -vI https://forgejo.athanor.local` without TLS errors, and the pod's trust store includes the homelab root CA.
- **Tarea de ADR**: ADR file written, reviewed, and merged.

## Applicable Checks
- `helm template` or `kustomize build` for validating manifest syntax.
- `flux check` or `flux reconcile` to ensure cluster can apply changes.
- `kubectl get bundle` to verify Bundle status.
- `kubectl get secret -n forgejo-runner` to confirm bundle secret exists with correct data.
- `kubectl logs -n forgejo-runner <runner-pod>` to confirm no TLS errors on startup.
- Debug pod verification as described.

## Estado Actual de Tareas (Seguimiento ODD)
- [ ] Update trust-manager HelmRelease: set `secretTargets.enabled: true` and add authorizedSecrets entry.
- [ ] Create Bundle CRD sourcing from athanor-internal-wildcard-tls.ca.crt targeting forgejo-runner secret.
- [ ] Update Forgejo Runner HelmRelease to mount bundle secret and set env vars.
- [ ] Verify runner TLS verification works.
- [ ] Write ADR.