# ADR-078: Headplane Cookie Secret via ESO + OpenBao

## Status

Accepted

- **Date:** 2026-10-11
- **Deciders:** Aner
- **Technical Domain:** Security / Secrets

## Context

ADR-077 §5 put Headplane's `cookie_secret` (web session encoding) in SOPS, citing
ADR-032. A pre-flight census (2026-10-11) shows that citation is mis-scoped:

- The app-layer norm is ESO + OpenBao: all 5 sibling apps (`linkding`, `forgejo`,
  `forgejo-runner`, `atuin`, `ntfy`) sync app secrets from Vault
  (`secret/data/k8s/<app>/<name>`) via `ClusterSecretStore openbao-store`
  (mold: `apps/atuin/base/security/external-secret.yaml`). Zero SOPS-encrypted
  files exist under `apps/` — the only `sops*.yaml` in-repo is the tofu bootstrap
  template.
- ADR-032 governs bootstrap-layer identities (workstation vs Flux age keys), not
  app secrets. ADR-029 (SOPS over ESO) was an alerting-path exception, not the rule.
- ADR-064 §5 already binds this family: "Secrets via ESO + OpenBao like every
  other app" — written for headscale's secrets plus future OIDC client secrets,
  and Headplane's current and future secrets fall in the same family.

The API-key Secret is unaffected: it stays operator-owned with a read-only mount
(ADR-077 §§3–4 stand unchanged).

## Decision

1. Store Headplane's `cookie_secret` in Vault at `secret/data/k8s/headplane/headplane`
   (property per sibling mold, recorded at execution; user-run ceremony BEFORE any
   manifest lands — 32+ char random value, names only ever in chat or git).
2. Sync it via `ExternalSecret` (`creationPolicy: Owner`) to `headplane-cookie-secret`
   in `headscale-system`, consumed via `cookie_secret` / `cookie_secret_path`
   (dual-mode: exactly one of the two, never both).
3. Future OIDC `client_secret` — and any further Headplane-owned secret — follows
   the same vehicle with no new decision needed.
4. This record supersedes ADR-077 §5 only (SOPS → ESO + OpenBao); every other
   ADR-077 clause stands.

## Consequences

### Positive

- One secret vehicle for all app secrets (census: 5/5 siblings) — no novel
  machinery, no age keys involved in app operands.
- ESO `Owner` lifecycle fits a Headplane-owned secret. Contrast: the API-key
  Secret must NOT be ESO-managed — operator-owned, rotation-fight on write.

### Negative / Trade-offs

- The Vault ceremony is a human step before U1 (same shape as the deSEC track).
  U1's ESO sync-True is the proof; values are never read back.

## Related ADRs

- **Supersedes:** [ADR-077](077-headplane-ui-deployment.md) §5 only
  (`cookie_secret` vehicle SOPS → ESO + OpenBao).
- **Constrained by:** [ADR-064](064-headscale-deployment-decisions.md) §5
  (ESO + OpenBao family rule),
  [ADR-048](048-openbao-secrets-path-standardization.md) (KVv2 path standard).

## References

- `apps/atuin/base/security/external-secret.yaml` — ESO mold.
- Upstream dual-mode secrets: <https://headplane.net/configuration/#sensitive-values>
- Upstream full example config: <https://raw.githubusercontent.com/tale/headplane/refs/heads/main/config.example.yaml>
