# ADR-142: Bitwarden Browser-Extension SSO with Vaultwarden

## Status

**Proposed**

- **Date:** 2026-11-23
- **Deciders:** Aner (operator selection "Sí, extensión primero" in `odd/tasks/vaultwarden-browser-extension.md` S2/L2)
- **Technical Domain:** Security / Identity
- **Supersedes:** ADR-140 (Vaultwarden Native Authelia OIDC SSO) — only its one-web-redirect client shape and its native-client-unverified statement
- **Related ADRs:** ADR-119, ADR-134, ADR-140

## Context

Aner asked whether installing the Bitwarden browser extension with this Vaultwarden as the engine
would unlock the deployment's full functionality (S1/L1). The selected option was
"Sí, extensión primero" (S2/L2): enable and use the **browser extension** against the existing
Vaultwarden; desktop clients, mobile clients and mobile private-CA trust stay out of scope.

ADR-140 accepted native Authelia OIDC for the web vault. Two of its statements no longer describe
the client shape: its `Register exactly one Authelia OIDC client ... with this exact shape` table
(ADR-140 :52, :59) presents the single `oidc-signin` redirect as a closed one-web-redirect shape,
and its consequences record that `Native Bitwarden API clients and mobile remain unverified`
(ADR-140 :115-116). Upstream evidence (S3) and a read-only live probe (S4) now show a supported
two-hop browser-extension SSO path. This record refines only those two statements; it does not
reopen ADR-140's confidential client, PKCE S256, `one_factor` policy, retained native
break-glass login, or master-password requirement.

ADR-134's internal-only `*.athanor.local` exposure, tailnet-for-off-LAN rule, no-public-route
posture and human-vault/machine-secret boundary stay in force: KeePassXC remains the human vault
and OpenBao the machine-material SSOT. No machine secret is moved into Vaultwarden, and the
Vaultwarden master password remains mandatory on the extension as it is in the web vault.

## Decision

1. **Approve the Bitwarden browser extension as a Vaultwarden client.** Its server URL is
   `https://vaultwarden.athanor.local`; no Bitwarden cloud account is involved. Desktop and mobile
   clients, and mobile private-CA trust, remain out of scope and unverified.

2. **Record the two-hop extension SSO flow (S3).**
   - The extension calls Vaultwarden
     `/identity/connect/authorize?client_id=browser&redirect_uri=<DOMAIN>/sso-connector.html&response_type=code&scope=api%20offline_access&...`.
     The client's own redirect is `sso-connector.html`.
   - Vaultwarden redirects to Authelia with **its own registered callback**,
     `<DOMAIN>/identity/connect/oidc-signin`, for the Authelia OIDC authorization request.
   - After Authelia returns, Vaultwarden redirects back to the stored
     `sso_auth.redirect_uri` (`sso-connector.html`), where the extension receives `code`/`state`.
   - `DOMAIN` is already pinned to `https://vaultwarden.athanor.local` and supplies both URLs;
     existing CORS allows the domain plus browser-extension schemes.

3. **Record the measured server-side shape (S4).** A read-only authorize probe on this lane with
   `client_id=browser` and `redirect_uri=.../sso-connector.html` returned **307** to
   `https://auth.athanor.local/api/oidc/authorization?...client_id=vaultwarden...&redirect_uri=https://vaultwarden.athanor.local/identity/connect/oidc-signin...`.
   This proves the server-side redirect contract; it is not an extension click-through.

4. **Add no new redirect URI and no extension-specific flag.** **NO new Authelia redirect URI
   is required**: Authelia continues to see only Vaultwarden's registered
   `https://vaultwarden.athanor.local/identity/connect/oidc-signin` callback. **NO Vaultwarden
   extension flag is required**: Vaultwarden itself stores the client's `sso-connector.html`
   redirect and returns the authorization code to it. No Authelia client, scope, policy, CORS
   entry or workload setting changes because of this decision.

5. **Keep the sign-in and decryption boundary explicit.** In the extension the user enters the
   account email first, clicks **Use single sign-on**, and expects a redirect to
   `https://auth.athanor.local`. That hop is mandatory OIDC and reuses an existing Authelia
   session (for example from Forgejo or the web vault); it is **not a second login**. After
   Authelia returns through Vaultwarden to the extension, the **master password is still
   required** to decrypt the vault on every unlock. SSO is account authentication, not key
   derivation; it cannot be removed by configuration. The master password stays in KeePassXC,
   with recovery codes outside the vault they protect.

6. **Keep the proof boundary honest (S6).** There is no browser automation harness in this repo
   and k3d is blocked by host cgroup delegation, so this record does not claim the extension was
   exercised end to end. The `307` is a read-only server-side measurement; a real extension
   click-through is **operator-attested, not agent-proven**. Durable probes and the human guide
   describe what can be checked statically and by the operator.

## Consequences

### Positive

- The browser extension gains a documented, working SSO path that reuses the one Authelia
  session and the existing confidential OIDC client instead of adding an identity-plane object.
- The two-hop shape explains why both redirects are legitimate without widening Authelia's
  registered callback set or adding a Vaultwarden extension toggle.
- The human guide can replace its "do not install the extension" guardrail with concrete steps
  while keeping KeePassXC as the human vault and one-fill-per-login rule.

### Negative / Trade-offs

- The redirect to `auth.athanor.local` remains unavoidable for SSO; it is an OIDC hop, not a
  second credential prompt. Authelia availability still affects new sign-ins.
- The master password remains unavoidable on the extension; this decision removes neither the
  passphrase nor the KeePassXC custody requirement.
- Desktop/mobile enrollment and private-CA trust on a phone are explicitly undecided; this
  record must not be read as a blanket "all Bitwarden clients are supported" decision.
- No agent-run click-through proof exists (S6); the live evidence is the read-only `307`, and
  the rest depends on operator attestation.

## Related ADRs

- **Supersedes:** [ADR-140](140-vaultwarden-authelia-sso.md) — partially: only its :52/:59
  one-web-redirect client shape and its :115-116 native-client-unverified statement. ADR-140's
  Context, Decision and Consequences are otherwise unchanged per ADR-053 §3.
- [ADR-134](134-vaultwarden-exposure-options.md) — internal-only exposure and the
  human-vault/machine-secret boundary remain authoritative here.
- [ADR-119](119-identity-plane-authelia-hybrid-sso.md) — single Authelia identity plane; no
  second policy or client is introduced by the extension.

## References

- `odd/tasks/vaultwarden-browser-extension.md` — S1-S6 evidence, S2 operator selection and the
  S6 acceptance limit; T1 is the documentation slice recorded here.
- `docs/guides/vaultwarden-human-guide.md` — approved extension steps and retained guardrails.
- `docs/adr/053-adr-lifecycle-standard.md` §2–§3 — partial supersession and immutability rules.
- `docs/adr/055-adr-governance-standard.md` §4 — mandatory ADR metadata.
