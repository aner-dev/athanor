# WebAuthn and Anonymity — analysis for athanor homelab

Date: 2026-11-16. Companion to `oidc-implementation-analysis-authelia.md` and ADR-119.
Threat model: `~/sysadmin/docs/conventions/anonymity-threat-model.md` (linkability + identifiability, R1–R7, grades E0–E3) + ADR-014 (placement/sensitivity split).
Status: research only. No config change in this doc.

## 0. TL;DR

- WebAuthn does **not** send your fingerprint or face to the server. Biometric unlock is local to the authenticator (TEE / Secure Enclave). What travels is a per-origin public key + `credentialId` + `AAGUID` + counters + attestation. Verifiable at E0 in spec + open-source code.
- Your fear is therefore inverted for pure WebAuthn, but correct for **synced passkeys**: iCloud / Google Password Manager turn the key into a cloud object tied to a legal identity + phone + recovery. That reintroduces the exact OIDC central-observer failure.
- Best anonymity primitive available today: **roaming security key + self-hosted Relying Party + attestation `none` + PIN (not biometrics) + per-compartment keys + Tor-separated network path + per-compartment browser profile.**
- Worst for anonymity: platform passkey synced to Apple/Google + enterprise/unique attestation + same handle across RPs + single browser profile + host public-IP egress.
- OAuth2/OIDC federated login ("Login with X") can never score above `claimed` on your harness. It fails R1, R3, R4 by design and maxes R2/R5/R6 at E2.

## 1. What is a Relying Party (RP)? What does "self-hosted RP" mean?

WebAuthn has three roles:

1. **Authenticator** — where the private key lives (YubiKey, Titan, iPhone Secure Enclave, laptop TPM, password manager).
2. **Relying Party (RP)** — the site that asks "prove it". It stores only your **public** key, `credentialId`, `userHandle`, sign counter. It defines `rpId` (effective domain allowed to use the key), `origin` (exact `https://host:port` the browser enforces), attestation policy, user-verification policy.
3. **Client** — the browser mediating `navigator.credentials.create()` / `.get()` and enforcing origin binding.

"Self-hosted RP" means **you operate the RP software and its policy**:

- You choose `rpId` / origin, attestation conveyance (`none` vs `indirect` vs `direct`), `userVerification` (`required` / `preferred` / `discouraged`), `residentKey` / discoverability, timeouts, AAGUID allow/deny lists, backup-eligibility.
- Credential public keys stay in your cluster (Authelia DB). No third party sees the ceremony, no cloud sync unless you enable it, no vendor attestation metadata feed unless you enable it.
- Opposite: RP is Google/GitHub/Apple. They set the policy, they see every ceremony IP + device model + timing, they link all RPs where you used their IdP.

In short: self-hosted RP = you are the verifier, nobody else is in the room.

## 2. History (why we ended up here)

- **2007 OAuth 1.0** (Twitter-era): delegation without sharing passwords. Signed requests, painful.
- **2012 OAuth 2.0 (RFC 6749/6750)**: bearer-token framework. Simple, deployable, subtly dangerous: whoever presents the token wins. Flows: authorization-code, implicit (now removed), resource-owner-password (now removed), client-credentials. Later patches: PKCE (RFC 7636), PAR, RAR. Draft **OAuth 2.1** consolidates: PKCE required, implicit + password removed.
- **2014 OIDC**: identity layer on OAuth2. `ID Token` (JWT) + `UserInfo` + discovery. Births federated login. Convenience wins, IdP becomes panopticon: it learns every RP visit (time, RP id, IP) even with pairwise `sub`.
- **2014 U2F → FIDO2 (WebAuthn + CTAP2)**: opposite direction. Per-origin keypair, private never leaves. W3C L1 2019, L2 2021, L3 in draft. Design goal: phishing-resistant auth **without** a central observer.
- **2022-2026 present**: synced passkeys (Apple iCloud Keychain, Google Password Manager, 1Password/Bitwarden sync), Conditional UI / autofill, FedCM (browser-mediated federation to reduce IdP tracking but still E2), Device Bound Session Credentials. Market pressure pushes everything back toward cloud accounts — the privacy win of WebAuthn is kept only if you refuse sync.

## 3. Present: the three WebAuthn flavours that matter

| Flavour | Private key lives in | Sync? | Anonymity verdict (your harness) |
|---|---|---|---|
| **Roaming (YubiKey, Titan, solo key)** | Hardware token, non-exportable | No | Best. R1 `pass-e1`, R7 `pass-e0` (provider holds only a public key). |
| **Platform non-synced (TPM / Secure Enclave, single device)** | Device TEE | No | Good, but device loss = recovery problem. AAGUID leaks device class. |
| **Platform synced (iCloud / Google / password-manager cloud)** | Cloud-encrypted blob, recoverable via account | Yes | `claimed` at best. Reintroduces IdP observer (Apple/Google), R1/R2/R4 fail. |

Attestation sub-flavours: `none` (no model leak) > anonymization CA / batch (k-anonymity over a lot) > `direct` / unique / enterprise (uniquely identifying — never enable for anonymity compartments).

## 4. Applied threat model (R1–R7, E0–E3)

Reference: `~/sysadmin/docs/conventions/anonymity-threat-model.md`.

### 4.1 OIDC federated ("Login with Google") — never anonymous

- R1 unique credential per identity: **fail**. Same `sub`/email/inbox/recovery across RPs = one compartment wearing N names.
- R2 no provider tracking keyed to credential: **max E2**. Policy promise only; IdP request log is the business.
- R3 no real personal data: **fail (E1-testable)**. Signup + billing + support + abuse appeal all demand legal data / phone.
- R4 works over Tor: **fail (E1-testable)**. Phone-verification wall / reduced function.
- R5 no identifiable sharing: **E2 + E1 fail**. Subprocessors + data-sale grants + real third-party requests.
- R6 retention: **claimed at best**.
- R7 future retrieval: **fail**. Provider can read content; subpoena beats promise. Only client-side encryption with unseen key or provable irreversible deletion passes — OIDC has neither.

Threat-ranking view (§Threat ranking 1–7): OIDC fails #1 (shared IdP path sees all), #2 (phone/payment/recovery cross-links), #6/#7 by construction. Excellent policy review cannot rescue it.

### 4.2 WebAuthn roaming + self-hosted RP — closest to pass

- R1: **pass-e1**. Unique keypair per RP ID, never reused cross-origin by construction. Test: register same token on two RP IDs, observe distinct `credentialId` + public keys.
- R2: **pass-e1-testable**. Ceremony is browser↔RP only; audit shows no third-party requests during `create()`/`get()` when attestation metadata + sync are off.
- R3: **pass-e1 if enrolment allows it**. No legal data required to mint a keypair. Fails the moment recovery demands phone/KYC — keep TOTP/KeePassXC fallback, never phone.
- R4: **pass-e1 if RP reachable over Tor**. No phone wall. Must be tested end-to-end (signup, login, MFA, delete) per requirement text.
- R5: **pass with audit**. No third parties contacted when `metadata.enabled: false` and no sync.
- R6: **claimed** (policy) — RP logs still exist, but they hold public keys + timestamps, not secrets.
- R7: **pass-e0**. Provider compromise or subpoena yields only public keys. No biometric template to surrender because it never left the token. Deletion of the public key is locally provable.

### 4.3 What actually leaks (and what does not)

Does **not** leak: fingerprint/face template, PIN. UV is a local gate that releases a signature. There is no spec field carrying it.

Does leak / link if you let it:

1. **AAGUID + attestation** — device model/batch fingerprint. Keep `attestation: none`, `metadata.enabled: false`, no AAGUID allowlists beyond what you must.
2. **`userHandle` reuse** — linkable inside one RP. Use distinct handles per compartment; never reuse a username string/avatar/bio across compartments (credential surface).
3. **Sync fabric** — Apple/Google account becomes the new IdP. Refuse `prohibit_backup_eligibility: false` defaults for sensitive compartments; prefer `prohibit_backup_eligibility: true` where Authelia/chart supports it.
4. **Network path (#1), browser profile (#3), writing/metadata (#4)** — WebAuthn fixes none of these. One Tor circuit / one Zen profile / one git identity across compartments links them regardless of auth method.
5. **Biometric irrevocability** — correct part of the fear. You can rotate a key in seconds; you cannot rotate your face. Compromised TEE template or coerced unlock has no revocation. Hence PIN for sensitive compartments, biometrics only for legal-identity-excluded scope.

## 5. How this maps to your current setup (measured 2026-11-16)

Explorer evidence (paths are repo-relative unless noted):

- Authelia app: `apps/authelia/base/helm-release.yaml` (chart `0.11.22`, app `4.39.24`). Adopted in `apps/kustomization.yaml:28-32`. Portal `https://auth.athanor.local`, cookie domain `athanor.local` (`helm-release.yaml:191-195`). Server `:9091`.
- **No `webauthn:` stanza in git.** `rg -i webauthn|passkey` over `apps/` + `infrastructure/` = 0 hits. Only mention is `default_2fa_method` comment. Everything is chart default.
- Chart defaults (upstream `values.yaml`, Authelia docs): `disable: false`, `enable_passkey_login: false`, `experimental_enable_passkey_upgrade: false`, `experimental_enable_passkey_uv_two_factors: false`, `timeout: 60s`, `display_name: Authelia`, `attestation_conveyance_preference: indirect`, `selection_criteria.discoverability: preferred`, `user_verification: preferred`, `attachment: ''`, `prohibit_backup_eligibility: false`, `metadata.enabled: false`.
- **RP ID / origin not declared.** Authelia derives RP ID from request origin hostname (`handler_sign_webauthn.go`) and cookie domain by suffix. Expected live values: origin `https://auth.athanor.local`, RP ID `auth.athanor.local` or eTLD+1-derived, cookie `athanor.local`. **Not yet measured live — must be verified, never assumed.**
- 2FA today: `default_2fa_method: totp`, **no `two_factor` rules** in `access_control` (`helm-release.yaml:160,223-250`). Comment says 2FA never enforced today.
- Edge: `ExternalAuth` filters on `flux.athanor.local`, `hubble.athanor.local`, measured also `vmui`; `vmagent` + `longhorn` still open `200` (`docs/conventions/identity-plane-coverage.md:33-53`). OIDC-native (no edge filter): `grafana.athanor.local`, `forgejo.athanor.local`.
- Downstream OIDC (Authelia as IdP): `identity_providers.oidc.enabled: true`, RS256 `kid authelia-oidc-rs256`, `enforce_pkce: public_clients_only`, no explicit `claims_policy`. Clients: `grafana` (`/login/generic_oauth`, `one_factor`, `implicit` consent), `forgejo` (`/user/oauth2/Authelia/callback`, same). Grafana `generic_oauth` scopes `openid profile email groups`; Forgejo `gitea.oauth[]`. Secrets via ESO, never inline. Known debt: `client_secret` in clear, slated for removal in 4.39.24 (`odd/tasks/authelia-rollout.md` Phase 5).
- Docs: ADR-119 (`docs/adr/119-identity-plane-authelia-hybrid-sso.md`), `docs/conventions/ui-authentication.md`, `identity-plane-coverage.md`, `docs/guides/sso-break-glass.md`, research `sso-engines-dev-prod-2026-11.md` + `oidc-implementation-analysis-authelia.md`, skill `.agents/skills/identity-plane-audit/SKILL.md`, ODD `odd/tasks/sso-authelia.md` + `authelia-rollout.md` + `authelia-empty-oidc.md` + `authelia-route-backend.md`.

What this means:

- Your RP today is **implicit, not declared**. Adding a `webauthn:` stanza is what turns `auth.athanor.local` from "whatever the chart defaults to" into an explicit self-hosted RP decision.
- WebAuthn in Authelia is **second factor / passkey login inside the RP you already run**, not a new external IdP. It does not change cookie domain, portal host, or OIDC issuer. It does change enrolment/rotation/recovery UX and the fingerprint surface (AAGUID/attestation).
- OIDC downstream (Grafana/Forgejo) stays federated-login-shaped even after WebAuthn: the browser still trusts Authelia as IdP. WebAuthn hardens the Authelia login, it does not make Grafana/Forgejo logins unlinkable from Authelia — Authelia still sees each OIDC code exchange.

## 6. Recommendation for this household (single edge human + Roku/Jellyfin excluded)

Per `oidc-implementation-analysis-authelia.md` D1–D4: one edge human (operator), mother stays off-edge via Jellyfin native auth, no `subject:` ACL yet, OIDC clients deferred-shaped but now present for Grafana/Forgejo.

1. Keep Authelia as legal/operator RP (excluded-by-construction for anonymity where it guards admin). Do not try to make the admin login anonymous — make it phishing-resistant.
2. For any anonymity compartment: **separate roaming credential per compartment**, `attestation: none`, discoverability explicit, `userVerification: required` with **PIN not biometrics**, `prohibit_backup_eligibility: true` for those credentials, no sync, per-compartment browser profile + network path. Document handles without ever writing the compartment↔artifact map to git/Engram (ADR-014 L3-b).
3. Start 2FA enforcement where it pays first: `longhorn` (today open, classified two-factor in coverage doc) is the candidate the explorer flagged — but that is a product decision, not taken here.
4. Keep TOTP/KeePassXC fallback + break-glass (`docs/guides/sso-break-glass.md`). A passkey must never become a single point of lockout.
5. Verify live before claiming: origin/RP ID actually negotiated, ceremony over Tor, 302/200/403 matrix, no third-party requests during ceremony.

## 7. Does enabling WebAuthn need a full ODD plan? Yes — but this doc does not.

This file is research (`Risk: none`, no behavior change). Turning on WebAuthn **does** need ODD because it touches chart values + access-control policy + enrolment UX + break-glass + live validation (k3d + real-browser ceremony + identity-plane audit). It is not a one-line flip: defaults (`indirect` attestation, `preferred` UV, backup-eligible) are the wrong anonymity posture and must each be justified.

Proposed feature doc if you approve: `odd/tasks/webauthn-passkeys.md`, tasks T1–T10 mirroring `sso-authelia.md` shape:

- S1 objective: passkey replaces/accelerates verification without new surface; coexists with TOTP.
- S2 RP scope: explicit origin/RP ID + cookie domain, no domain changes.
- S3 config: versioned `webauthn:` stanza in `apps/authelia/base/helm-release.yaml` (timeout, attestation, UV, attachment, discoverability, filtering) + per-value rationale.
- S4 policy: which surfaces move to `two_factor` (starting candidate: `longhorn`) and whether `experimental_enable_passkey_uv_two_factors` is accepted.
- S5 lifecycle: enrolment/rotation/revocation, backup eligibility, loss recovery (TOTP/KeePassXC fallback).
- S6 fallback/break-glass: passkey never sole dependency; 302/200/403 matrix + `sso-break-glass.md` update.
- S7 ops/observability: registration logs, portal availability, no new secret material.
- S8 proof: k3d admission + real-browser register+login evidence + wrong-RP-ID fails + gates L1–L4 + `identity-plane-audit`.

Say the word and I open that task file as commit #1 on the feature worktree (per repo worktree/branch rules) — I do not start it implicitly.

## Sources

- Authelia WebAuthn docs: `https://www.authelia.com/configuration/second-factor/webauthn/`; chart `values.yaml` `webauthn:` block.
- Authelia source (v4.39.20 ref): `authelia:internal/handlers/handler_sign_webauthn.go` (RP ID from origin), `authelia:internal/middlewares/authelia_context.go` (cookie domain from target URI).
- W3C WebAuthn L1/L2/L3, FIDO2 / CTAP2, FedCM drafts.
- Local: ADR-119, `apps/authelia/base/helm-release.yaml`, `docs/conventions/identity-plane-coverage.md`, `ui-authentication.md`, `docs/guides/sso-break-glass.md`, `docs/research/sso-engines-dev-prod-2026-11.md`, `oidc-implementation-analysis-authelia.md`, `odd/tasks/sso-authelia.md`, `odd/tasks/authelia-rollout.md`.
- Threat model: `~/sysadmin/docs/conventions/anonymity-threat-model.md`, `~/sysadmin/docs/adr/014-anonymity-harness-ssot.md`.
