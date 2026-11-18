# WebAuthn passkeys — an explicit, self-hosted relying party for the second factor

Feature: turn the implicit chart defaults under `https://auth.athanor.local` into a declared
self-hosted WebAuthn relying-party decision (versioned `webauthn:` stanza + per-value rationale),
then use it as the phishing-resistant second factor on the privileged surfaces.

Status: proposed, docs only. Lane: `feat/authelia`. Base: `forgejo/main`.
SSOT for every measurement below: `docs/research/webauthn-and-anonymity.md` (§3, §4.3, §5, §6, §7).

## Specs

- **S1** — **Objective and non-goals.** Objective: a password **plus a hardware roaming security key**
  as the second factor at `auth.athanor.local`, so that a privileged surface (`S4`) is reachable by a
  credential whose private key never leaves the token and whose signature the browser refuses to
  produce for any other origin. Non-goals, stated so no worker re-derives them: **passwordless passkey
  as a first factor is experimental in Authelia 4.39** (`enable_passkey_login`,
  `experimental_enable_passkey_upgrade`, `experimental_enable_passkey_uv_two_factors`) and must be
  treated as non-reliable — not proposed, not enabled, not validated by this feature; synced platform
  passkeys (iCloud / Google Password Manager) are out of scope and actively excluded (`S3`); this
  feature changes no cookie domain, no portal host, no OIDC issuer, and creates no new secret
  material; it does not de-enrol TOTP (`S6`); it does not re-litigate which routes carry the
  `ExternalAuth` filter (`S4`).

- **S2** — **Explicit relying-party scope: RP ID and allowed origin are declared, never derived.**
  The intended RP is `auth.athanor.local` with allowed origin `https://auth.athanor.local`
  (`https`, no port; not the `athanor.local` cookie domain, which is a session-cookie property and a
  distinct thing). Authelia 4.39 derives the RP ID from the request origin hostname
  (`internal/handlers/handler_sign_webauthn.go`), so the declaration is only real if it is written
  into git **and** asserted by effect: the stanza carries the RP ID and origin as explicit values
  where the chart/version exposes the field, and where it does not, the derivation is accepted as
  behaviour and pinned by the negative test in `S8`. Consequences the spec fixes: exactly one RP ID,
  no wildcard, no `*.athanor.local` and no `athanor.fyi` host may ever present this RP
  (two registrable domains cannot share a cookie and cannot share a credential); a credential minted
  under a different host is a different credential by construction, so re-homing the portal is a
  re-enrolment event, not a config edit. The live value stays an unmeasured uncertainty until `S8`
  measures it (`L2`).

- **S3** — **The `webauthn:` stanza is versioned in git, one rationale comment per value**, in
  `apps/authelia/base/helm-release.yaml` under `configMap`, so a chart bump cannot silently move the
  RP's posture. Six values are mandatory, each carrying a comment that states the value, whether it
  **deviates from** or **accepts** the upstream default, and why:
  1. **attestation** (`attestation_conveyance_preference`): `none` — **deviates** from upstream
     `indirect`. Attestation is a device-model/batch fingerprint (`AAGUID` + certificate chain) and a
     third party on the ceremony path when metadata is consulted; `none` sends no such statement.
  2. **attachment**: `cross-platform` — **deviates** from upstream `''` (no constraint). Keeps the
     credential on removable hardware and refuses a platform authenticator, which is the only way the
     "no synced passkey" rule is enforced at registration time rather than promised in prose.
  3. **user verification** (`user_verification`): `required` — **deviates** from upstream
     `preferred`. Presence-only touch is not a factor; `required` forces the token's PIN. PIN, never
     biometrics: a key can be rotated in seconds, a face cannot.
  4. **discoverability** (`selection_criteria.discoverability`): `preferred` — **accepts** the
     upstream default, explicitly and with a comment, because resident-key/usernameless flow is only
     exercised by passkey login, which `S1` leaves off; changing it later needs an `S3` amendment and
     is a re-enrolment event.
  5. **timeout**: `60s` — **accepts** the upstream default. A shorter window buys no anonymity and
     adds a failure mode on hardware touch + PIN; a longer window widens the ceremony for nothing.
  6. **metadata** (`metadata.enabled`): `false` — **accepts** the upstream default, and this value is
     load-bearing rather than incidental: enabling it pulls a vendor metadata feed, putting a third
     party in the ceremony and leaking `AAGUID` lookups.
  Plus `prohibit_backup_eligibility: true` — **deviates** from upstream `false` — commented honestly:
  it is a registration-time criterion, so it excludes a synced credential only as far as the
  authenticator honours it; it is not an enforcement mechanism and must not be documented as one.
  `enable_passkey_login` and both `experimental_*` keys stay `false` per `S1`, commented as such.
  The stanza is the whole config surface: no value is set outside it, and no rationale lives only in
  a PR description.

- **S4** — **Which surfaces move to `two_factor`, starting with `longhorn.athanor.local`.** Only the
  surfaces the contract already classifies `two-factor` — privileged state: volumes, secrets,
  identity, network (`docs/conventions/identity-plane-coverage.md`) — and only where the
  `ExternalAuth` filter actually attaches, because Layer B (`access_control`) is dead code without
  Layer A (`attach`); a `two_factor` rule on an unfiltered route is a silent no-op, not a protection.
  `longhorn.athanor.local` is the first surface: it manages volumes, snapshots and replicas, and the
  contract already reserves it `two-factor`. Its missing filter is **owned by
  `odd/tasks/identity-plane-coverage.md` (S3/T4)**, not by this feature — this feature gates on that
  attach and does not duplicate or pre-empt it. `grafana` and `forgejo` stay `one-factor` (OIDC-native
  daily use); `flux`/`hubble`/`vmui` stay `one-factor` (read-only). The resulting operational demand
  must be written down, not discovered at the prompt: the policy is **session-level, not app-by-app**
  — a `one_factor` session reaching a `two_factor` rule is **stepped up on entry to that surface**,
  once, and is not re-demanded for the next app the same session opens; `remember_me` (`1 month`)
  turns a per-session ceremony into a roughly **monthly** prompt, and `session.expiration` (1 hour) /
  `session.inactivity` (5 minutes) are the honest levers. The cost accepted: touching the key and
  typing the PIN when managing volumes, a control plane used a handful of times a month. Weakening the
  factor is never the lever.

- **S5** — **Credential lifecycle: enrol, rotate, revoke, and what a lost key costs.** *Enrol*: at
  `https://auth.athanor.local`, *Two-factor authentication → WebAuthn*, after the password; the token
  is a roaming security key with a PIN, and enrolment must be possible without any legal-identity data
  (no phone, no e-mail verification wall) — the moment recovery demands identity data, the credential
  stops being anonymity-compatible. Every registered credential is a distinct keypair per RP ID; the
  record of which key serves which purpose stays outside git and outside Engram (ADR-014 L3-b), and
  the user handle is never reused across compartments. *Rotate*: register the replacement key first,
  confirm a login with it, then revoke the old one — never the reverse, and never in the same sitting
  as a session expiry. *Revoke*: the credential is deleted in the portal, which revokes only that
  public key; the token itself needs no wiping, and the private key never existed server-side.
  *Backup eligibility* (`prohibit_backup_eligibility: true`): a backup-eligible credential is a cloud
  object tied to a vendor account, which reinstates a central observer, so sync is refused at
  registration (`S3`); the caveat in `S3` about honour-based enforcement applies. *Lost key*: the
  registration/replacement procedure is — log in with password + TOTP (`S6`), revoke the lost
  credential, register the spare hardware key, record the replacement. No admin-side recovery exists
  and none is invented: the token's private key cannot be re-derived, so "lost" means "revoked and
  replaced". Losing the Authelia PVC is a separate event: it restores sessions and enrolments together
  or it is a re-enrolment for every user.

- **S6** — **Fallback path: TOTP and the KeePassXC-held secret stay usable.** TOTP
  (`configMap.totp`, `default_2fa_method: totp`) and a WebAuthn credential coexist on purpose and
  either one satisfies a `two_factor` step-up; no task may de-enrol TOTP, remove `totp` from the
  allowed methods, or flip `default_2fa_method` as a side effect of adding a key. When the key is
  absent, the user completes the same step-up with a TOTP code from the authenticator app, whose
  secret the operator also holds in KeePassXC — that copy is the one that survives a PVC loss, since
  the TOTP secret is shown exactly once at enrolment. The fallback must be reachable by the same user
  in the same flow (the portal offers the choice of registered methods) and must be proven, not
  assumed. Explicitly excluded as fallbacks: anything that requires a phone number or a legal
  identity, and anything that turns the second factor into a SaaS dependency — the recovery path must
  never share a failure domain with the surface it recovers.

- **S7** — **Break-glass: what 302 / 200 / 403 each mean, and the only recovery route.** For a gated
  surface an anonymous request has exactly three readings and they are not interchangeable:
  **`302` → `https://auth.athanor.local`** is the only green: the gate is engaged and the surface is
  protected (an authenticated `one_factor` session hitting a `two_factor` rule also redirects here, to
  complete the step-up). **`200`** means the surface is **open** — the control is absent, which is a
  defect of `attach` (`S4`), not a protection; an open route is never evidence that WebAuthn works.
  **`403`** means denied: either a policy decision (`default_policy: deny`) or fail-closed because
  Authelia is unreachable (ADR-119 §6) — and a broken route that returns `5xx` is likewise not a
  protected route. Recovery goes **through `auth.athanor.local` only**, because the IdP keeps its own
  `one_factor` rule and therefore cannot be locked behind the thing being recovered; **never through
  another gated app**, and never by turning off a factor. Route-scoped `git revert` of the
  break-glass commit, then confirm `302` again, per `docs/guides/sso-break-glass.md`; the drill
  records timings and measures recovery, not just the failure.

- **S8** — **Proof obligations — and the two things that stay unmeasured.** Four proofs, all
  required, none substitutable by a render: (1) **k3d/local lane** — `kustomize build` + L2 render +
  L3 schema admission green, the pod boots with the stanza, and Authelia logs no config rejection; the
  lane is the pre-merge home of the config proof (`docs/guides/testing-and-validation.md` L1–L4).
  (2) **Real-browser ceremony** — with a live portal and a real authenticator, register a credential
  and then log in through a `two_factor` surface, observing the step-up; the ceremony is a human-owned
  step and its evidence is the recorded observation, not a screenshot of YAML. (3) **Negative test —
  a wrong RP ID fails**: a credential registered for `auth.athanor.local` must fail an assertion
  presented from another origin, and the same registration attempted from the wrong RP ID must be
  refused by the browser. This is the only proof that the RP scope in `S2` is real. (4)
  **`identity-plane-audit`** — the audit skill's checks on the touched surface, plus the `302` probe
  matrix. Recorded as **unmeasured uncertainties, never as assumptions**: the **live RP ID / origin
  actually negotiated** (derived by Authelia, declared in `S2`, measured only by (3)), and a
  **Tor-path ceremony** (register + login + step-up over Tor, which the threat model grades as a
  pass-condition and which nothing in this worktree has exercised). Neither may be promoted to
  "verified" without its own recorded measurement.

## Tasks

| ID | Specs | Route | Commit |
|----|-------|-------|--------|
| T1 | S2, S3 | Inline docs → `webauthn:` stanza in `apps/authelia/base/helm-release.yaml` with one rationale comment per value, RP ID/origin declared | — |
| T2 | S1, S3 | Inline docs → assert `enable_passkey_login: false` and both `experimental_*` keys `false`, each commented as experimental-and-rejected | — |
| T3 | S3 | Delegated writer → amend `docs/guides/identity-plane-second-factor.md` "TOTP now and WebAuthn later" with the six-value rationale table | — |
| T4 | S4 | Delegated writer → `two_factor` `access_control` rule for `longhorn.athanor.local`, gated on the `attach` owned by `identity-plane-coverage` T4 | — |
| T5 | S4 | Inline docs → write the operational demand (session level, step-up on entry, `remember_me`) into the second-factor guide before the rule lands | — |
| T6 | S5 | Inline docs → enrolment/rotation/revocation/lost-key procedure in the same guide, with the revoke-then-register ordering | — |
| T7 | S6 | Delegated writer → prove TOTP fallback on a `two_factor` surface; no method, no `default_2fa_method` change | — |
| T8 | S7 | Inline docs → 302/200/403 matrix + recovery-through-`auth.athanor.local` in `docs/guides/sso-break-glass.md` | — |
| T9 | S8 | Live with human → k3d lane render/admission, then the real-browser register + login + step-up ceremony | — |
| T10 | S8 | Live with human → negative test (foreign-origin assertion refused) + `identity-plane-audit` + `302` probe | — |
| T11 | S8 | Delegated writer → record the two unmeasured uncertainties (live RP ID, Tor-path ceremony) as open items, never as green | — |

## Log

- **L1** (user, verbatim) — "lo que te pide el operador que crees vos en tu sesión: Proponer/crear
  `odd/tasks/webauthn-passkeys.md` con S1-S8 del §7 del report".
- **L2** (peer-curated, 2026-11-16) — facts taken as given from a peer explorer, not re-derived here:
  Authelia chart `0.11.22` / app `4.39.24`; portal `https://auth.athanor.local`; session cookie
  domain `athanor.local`; server port `9091`; `default_2fa_method: totp`; **no `two_factor` rules** in
  `access_control`. **No `webauthn:` stanza in git**, so upstream defaults apply: `disable: false`,
  `enable_passkey_login: false`, `timeout: 60s`, `attestation_conveyance_preference: indirect`,
  `selection_criteria.discoverability: preferred`, `user_verification: preferred`,
  `prohibit_backup_eligibility: false`, `metadata.enabled: false`. The RP ID / origin is declared
  nowhere and Authelia derives it from the origin hostname — expected `auth.athanor.local`, **not
  measured live**. Edge `ExternalAuth` is attached to only **three** routes (`flux`, `hubble`,
  `vmui`); `vmagent` and `longhorn` answer **`200` open**; `grafana` and `forgejo` are OIDC-native.
  Binding threat model lives outside this repo at
  `~/sysadmin/docs/conventions/anonymity-threat-model.md` (R1–R7, E0–E3): OIDC federation tops out at
  `claimed` and can never pass, while WebAuthn roaming + self-hosted reaches R1 `pass-e1` and R7
  `pass-e0`. Standing consequence of the above: the open `vmagent`/`longhorn` attach stays an
  `identity-plane-coverage` item, and the RP ID stays an unmeasured uncertainty (`S8`).
