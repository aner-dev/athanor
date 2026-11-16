# Identity plane — the second factor (TOTP now, WebAuthn later)

How the homelab's identity plane does a second factor: why it is TOTP and not Duo or a cloud push
service, why a second factor is only worth something once two artefacts stop falling together, where
the enrolments actually live, and what the `two-factor` policy costs in prompts.

- Decisions: ADR-119 (`docs/adr/119-identity-plane-authelia-hybrid-sso.md`).
- Contract for *which* surface demands a second factor: `docs/conventions/identity-plane-coverage.md`
  (the mandatory `policy` column, `two-factor` reserved for privileged state).
- What hardware to buy and in what order: `docs/guides/hardware-pending-purchases.md`.
- When the plane itself is down: `docs/guides/sso-break-glass.md`.

## State today (measured, not planned)

- TOTP is **enabled** in `apps/authelia/base/helm-release.yaml` (`configMap.totp`, issuer
  `athanor.local`, 30-second period, `skew: 1`, 32-byte secret) and `default_2fa_method: "totp"`.
  Enabling the method changed **no** `access_control` rule: the internal plane is still `one_factor`
  everywhere, so nothing demands a code yet.
- **No hardware is required to enrol**, which is the whole point of starting with TOTP: the operator
  enrols at `https://auth.athanor.local` with a phone or desktop authenticator app.
- WebAuthn is **not enrolled anywhere**. The chart carries a `configMap.webauthn` block that stays at
  chart defaults, so adding a key later is additive configuration, not a migration.

## Why not Duo, and why not "a free cloud push provider"

Question this answers: *does a Duo-style setup make sense here, or should a free cloud 2FA provider be
leveraged?*

No — and the reason is **dependency posture, not scale**.

- Authelia's supported second factors are TOTP, WebAuthn and **Duo**, and the Duo integration speaks
  Duo's own cloud API (the chart's `configMap.duo_api` block; `default_2fa_method` names that path
  `mobile_push`, which is Duo's push notification, not a self-hosted one). There is no "free cloud
  2FA" plug-in at all, so that option does not exist rather than being rejected.
- Node count is not an argument. Identity does not become more trustworthy because the cluster grew,
  and this cluster is single-node by design.
- The decisive asymmetry: **the second factor is what you reach for when the network is behaving
  strangely.** Putting a SaaS on that path inverts the priority — the recovery path would share a
  failure domain with the thing it exists to survive. A cloud push provider also adds an account, a
  vendor outage mode and a privacy boundary that the homelab does not otherwise have.
- The self-hosted analogue of Duo is privacyIDEA, which Authelia cannot speak to. For a self-hosted
  plane the real choice is therefore **TOTP or WebAuthn**, both of which Authelia serves itself.

## Two artefacts that do not fall together

The governing rule, and the one that survives every tool choice:

> **Two factors mean two artefacts that do not fall together.**

A password plus a TOTP secret kept in the *same* KeePassXC database is one longer password against
host compromise or database exfiltration: whoever obtains that database obtains both factors, and the
second factor is worth zero for that threat. KeePassXC as it stands is still acceptable — it is the
copy that travels and it does separate against "someone looked at my phone" — but it is not factor
separation.

Which is why **a local TOTP app on the same Linux host is negative ROI**, not an improvement. It does
not create a second factor; it is the same factor twice, plus a second secret store to guard, plus
one more thing to maintain. Answer to *"should I have a TOTP app on my host for GitHub too?"*: no.

**A hardware key is the only option here that separates**, because the private key exists on no host
at all. That is why its ROI rises once this reasoning is explicit, and why it ranks first in
`docs/guides/hardware-pending-purchases.md`.

The corollary that prevents self-inflicted lockouts: every factor needs a **recovery path that lives
outside the factor** — the false assumption in "the recovery code is optional". Recovery codes,
printed or offline, are what turn 2FA into a recoverable control instead of an eventual locked door.

## TOTP now and WebAuthn later, additively

- **TOTP** costs nothing, works offline, and needs no purchase — but it is **phishable**: a code typed
  into a look-alike page is a code handed to the attacker. It is a real second factor, not a strong
  one against a targeted attacker.
- **WebAuthn is not phishable**: the credential is a key pair generated inside an authenticator, the
  private key never leaves it, and the browser refuses to sign for an origin other than the one the
  credential was registered against. That same property is why the second factor cannot be talked out
  of the device by a convincing page.
- On a Linux desktop there is **no platform authenticator**, so WebAuthn here means hardware.
- Authelia accepts both simultaneously, so the migration is **additive**: enrol TOTP today, register a
  key whenever it arrives, keep both. Nothing has to be un-enrolled to add the stronger method.

## Biometrics: where a fingerprint is read, stored and shared

Question this answers: *can the scope of the biometric itself be controlled — local, private,
encrypted?*

With WebAuthn the biometric **never travels, by construction**, and with a hardware key there is **no
biometric at all**.

- The protocol sends a **public key** and a signature. No server — including Authelia — ever receives
  biometric data. There is nothing to store server-side beyond a public key, so "keep it local,
  private and encrypted" is satisfied by the protocol rather than by a configuration option.
- **Hardware authenticator** (YubiKey / Nitrokey / Token2): user verification is a **PIN**, or simply
  touching the key for presence. No biometric is captured, ever. This is the strongest privacy answer
  available here, and it is the recommended one.
- **Platform authenticator** (Touch ID, Windows Hello, Android fingerprint): the template is matched
  **on the device, inside a secure enclave/TEE**, is non-exportable and non-recoverable, and is never
  transmitted. That locality is exactly why it also cannot be backed up.
- Honest bounds: the enclave is closed firmware, so privacy is as good as the OEM's implementation,
  and a compromised device compromises the template. On this homelab's Linux desktop the question is
  moot — there is no platform authenticator, so no biometric is in play at all.
- Face recognition is weaker than a finger in most consumer implementations (spoofing, liveness) and
  is not recommended for this plane.

## Where the enrolments live — and what losing them costs

- The **user database** (logins, argon2id hashes) is a `file` backend projected by ESO from OpenBao
  into `/config/users_database.yml`: it lives in git-adjacent declarative form (the hash file never
  enters git) and survives a volume loss.
- The **second-factor enrolments** live **only in Authelia's SQLite database**, `db.sqlite3` on the
  persistent volume (`/config`, PVC on `longhorn-strict-local`, `helm.sh/resource-policy: keep`,
  enrolled in the Longhorn recurring-job group `authelia`). There is no external store for TOTP
  secrets, so this is not a design choice — it is the only path.
- The same database holds **session state** and the OIDC session data. A restore that brings back the
  PVC without the database therefore invalidates every session *and* every enrolment.
- Consequence: **the PVC is a backup target in its own right.** Losing it is a **re-enrolment event**
  for every user, which grows with the number of users and cannot be done remotely by an admin —
  each user must re-scan at `https://auth.athanor.local`. The TOTP secret is shown **once**, at
  enrolment, so the operator's own copy (KeePassXC) is the only fallback that survives a PVC loss.

## What `two-factor` costs operationally

The `two-factor` policy is not free, and the cost must be stated rather than discovered later.

- **Session level, not app-by-app.** An Authelia session carries its authentication level. A
  `one_factor` session that reaches a `two_factor` rule is **stepped up**, which means the second
  factor is demanded **on entry to that surface** — not on every UI, and not again for the next app
  the same session opens.
- **The prompt count is governed by the session, not by the number of protected apps.** The levers
  are `session.expiration` (`7 days`), `session.inactivity` (`12 hours`) and `remember_me`
  (`1 month`) in `apps/authelia/base/helm-release.yaml`. With `remember_me` accepted, a per-session
  code becomes roughly a **monthly** prompt, and an elevated session lasts the whole window — so the
  seven days are also seven days of elevated Longhorn. Tuning the session is the honest lever;
  weakening the factor is not. The window was 5 minutes / 1 hour until 2026-11-16, which is shorter
  than reading one log: it produced "twenty logins a day" while the mechanism was correct
  (ADR-119 Amendment §7).
- **Cost accepted:** typing six digits when managing volumes, snapshots and replicas. That is a
  control plane touched a handful of times a month — a monthly prompt there is not friction, it is
  the price of the surface.
- **Which surfaces pay it:** only those the contract marks `two-factor` in
  `docs/conventions/identity-plane-coverage.md` — currently `longhorn.athanor.local`, the surface that
  manages volumes. Daily-use UIs (forge, dashboards, metrics) stay `one-factor`.
- **Fail-closed interaction:** a `two-factor` surface inherits ADR-119 §6 — if Authelia is
  unreachable, the route returns `403`. Recovery is the route-scoped revert in
  `docs/guides/sso-break-glass.md`, and the IdP itself keeps its own `one_factor` rule so the
  enrolment path is never behind the thing being recovered.

## Operating it

1. **Enrol:** log in at `https://auth.athanor.local`, open *Two-factor authentication → One-Time
   Password*, scan the QR with the authenticator app and confirm one code. Store the same secret in
   KeePassXC (that is the copy that survives a PVC restore).
2. **Use a code once, on the privileged surface:** reaching a `two_factor` route steps the session up;
   the rest of the plane keeps using the same session.
3. **Add a key when hardware exists:** register the WebAuthn credential at the same page, keep TOTP as
   the fallback — the two coexist on purpose.
4. **Lose the PVC:** restore the volume; sessions and enrolments are restored with it. With no
   restore, every user re-enrols and every session is invalidated — budget for that before the loss.

## Related

- `docs/guides/hardware-pending-purchases.md` — which key to buy, why two of the same class, and where
  the ROI lands first.
- `docs/guides/sso-break-glass.md` — recovery when the identity plane is down.
- `docs/conventions/identity-plane-coverage.md` — the `policy` column that decides what is
  `two-factor`.
- ADR-119 — the plane's design (hybrid OIDC + edge ext-authz, SQLite state, fail-closed).
