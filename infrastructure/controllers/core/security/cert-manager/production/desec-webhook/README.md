## TLS Strategy: Public Trust vs. Private CA

The cluster utilizes **Publicly Trusted Certificates** (Let's Encrypt via deSEC) for internal and external networking to avoid the **laborious** maintenance of a Private CA.

| Approach | Effort Level | Maintenance | Trust Level |
| :--- | :--- | :--- | :--- |
| **Public CA (deSEC/LE)** | Low | Automated (Flux + cert-manager) | Universal / Out-of-the-box |
| **Private CA (e.g., Vault)** | **Laborious** | High (Manual CA injection per device) | Internal only / Restricted |

**Decision:** Leveraging "Split-Brain DNS" with **Blocky** allows us to use public certificates for private IPs, ensuring a seamless "Green Lock" experience on all devices without manual certificate trust management.

## deSEC binding (SSOT 2026-10-25, names only — never values)

- Vault path `secret/data/k8s/cert-manager/desec`, property `api_token` (single snake_case spelling per ADR-088; human ceremony).
- ESO `cert-manager-secrets` (ns `cert-manager`, `ClusterSecretStore/openbao-store`) projects `remoteRef.key: k8s/cert-manager/desec` → Secret `cert-manager-secrets`, key `api-token`.
- Webhook HelmRelease `desec-webhook-hr` consumes that Secret via `values.secretName: [cert-manager-secrets]` (`groupName: acme.desec.io`); chart `ghcr.io/pr0ton11/helm/cert-manager-desec-webhook`, digest-pinned.
- Verify by effect only: `kubectl get externalsecret -n cert-manager cert-manager-secrets` (`SecretSynced True`), never read the Secret value.

## Consumer handover (e.g. headscale `feat/headscale`)

- Issuer: `desec-cluster-issuer-letsencrypt` (Let's Encrypt prod, DNS01 via deSEC webhook).
- Zone: `athanor.fyi` — public names follow `<service>.athanor.<owned-zone>`; set the consumer's `server_url`/external DNS accordingly. No consumer changes in this track.
