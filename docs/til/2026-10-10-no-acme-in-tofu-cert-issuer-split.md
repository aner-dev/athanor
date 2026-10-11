# No ACME in Tofu: public certs belong to cert-manager

Evaluated `vancluever/acme` (deSEC DNS01) inside `tofu/` and rejected it. The only cert material in tofu is `openbao/.../pki.tf` — the private CA. That split is the architecture (ADR-021 decoupled global issuer from workload certs), not an accident.

- **Lifecycle mismatch:** tofu runs occasionally by hand; LE certs renew every ~60 days on their own. Tying renewal to someone running tofu designs the outage.
- **Double issuance:** two issuers for the same names burns Let's Encrypt rate limits and creates two sources of truth.
- **Backwards distribution:** tofu would have to push PEMs into the cluster/Vault; cert-manager already writes Secrets where pods consume them.

Exception that proves the rule: something *outside* the cluster needing a public cert (future OpenWrt box) still gets it from cert-manager, distributed outward via Vault/ESO. One issuer, many consumers.
