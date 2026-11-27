# Vaultwarden owner-only gates (web vault, WebAuthn, KeePassXC cutover)

**Status:** operator runbook — the agent does not perform these gates, does not
ask for credentials, and does not paste credential values into any artifact.
The gates stay last in `odd/tasks/vaultwarden-verify-harness.md` (S4, T10).
Run them from your own browser/shell after the agent's read-only checks are
recorded in `odd/vaultwarden/testing-plan.md`.

**Exposure context:** ADR-134's internal-only
`https://vaultwarden.athanor.local`, tailnet for off-LAN reachability and no
public route remain in force. ADR-140 supersedes its edge-filter decision: the
vault now uses Vaultwarden's native Authelia OIDC client, so no `ExternalAuth`
filter or Vaultwarden `ReferenceGrant` belongs on this route. Native Bitwarden
API clients remain a separate, unverified decision.

## Guard rails (non-negotiable)

- **Never disable the browser's built-in password store.** In Zen, both
  `signon.autofillForms` and `signon.rememberSignons` stay `true`. A
  KeePassXC/Vaultwarden migration is not a reason to turn off the fallback
  store; do not paste a "fix" that flips either preference.
- **No credential migration before one verified fill.** Gate A must produce at
  least one real, observed autofill/login into the web vault before any entry
  is moved out of KeePassXC. A redirect code or a static contract check is not
  a verified fill.
- **No machine credential moves into Vaultwarden.** KeePassXC is the local
  human vault; OpenBao remains the machine-material SSOT (ADR-134 reality
  check). Only human credentials are in scope for the cutover.
- **No native-client API lane without a new ADR decision.** The one Authelia
  OIDC client registered for the web vault by ADR-140 is the only authorized
  client; do not open an unfiltered `/api` route, register another client, or
  enroll a phone to work around the web path. Mobile constraints and the open
  TLS/tailnet question are recorded in
  `docs/guides/vaultwarden-mobile-integration.md`; that document makes no claim
  that mobile sync works. SSO does not remove the master password on any client.

## Measured edge facts (2026-11-22, pre-OIDC; retained as history)

| Observation | Measured result | What it does **not** prove |
|---|---|---|
| Anonymous `GET https://vaultwarden.athanor.local/` under the old edge filter | `302` to the Authelia login: `Location: https://auth.athanor.local/?rd=https%3A%2F%2Fvaultwarden.athanor.local%2F&rm=GET` (W8) | A valid session, a `200` backend render, mobile reachability, or the current ADR-140 SSO button/callback (the route no longer has an edge filter) |
| In-pod native API probe on an existing pod, no port-forward | `401` from `/api/accounts/revision-date` (W9, in-pod equivalent) | Browser edge behaviour or native-client reachability |
| Authelia scaled to 0 (W10 outage drill) | Edge `403` with HTTPRoute `ResolvedRefs=True`; after replicas were restored to 1 and the pod was Ready, edge returned `302` again | Break-glass success or route-filter revert; no wider drill was run |
| Production overlay | `DOMAIN=https://vaultwarden.athanor.local` (parity with the HTTPRoute hostname) | Runtime WebAuthn registration and absolute links — those are Gate B below |

Authelia's canonical host is `auth.athanor.local`, and the captured `Location`
uses that spelling. Quote the observed `Location` verbatim in your evidence;
if a future run shows a different hostname, log it instead of inventing a
second canonical name. Under ADR-140 the redirect is initiated by the app's
**Sign in with Authelia** button, not by an edge filter. The Vaultwarden
hostname itself was also observed as DNS `192.168.100.241` and HTTPRoute
`Accepted=True` / `ResolvedRefs=True`.

## Gate A — one real web-vault fill/login

1. In your own browser, open `https://vaultwarden.athanor.local/`. If you
   already signed in with Authelia at another internal app (for example
   Forgejo), expect no fresh Authelia prompt: the web-vault login offers
   **Sign in with Authelia**. In a clean session, the button starts the OIDC
   redirect to Authelia; do not bypass it with a direct backend address.
2. Click **Sign in with Authelia**, complete the Authelia login only if
   prompted, and confirm you return to the web vault. Then enter the Vaultwarden
   master password: SSO authenticates the account, but the master password is
   still required to decrypt the vault. The retained native email/password
   login (`SSO_ONLY=false`) is break-glass, not the primary path. Confirm the
   browser ends on the vault UI, not on an error or a loop.
3. Perform **one real fill**: create a harmless test item in the web vault and
   let Zen's built-in store autofill it into a test form (or fill a web-vault
   field from the store). Confirm the fill actually happens in the UI.
4. Keep credential values out of evidence: no screenshots of the master
   password, item values or session tokens, no pasted form contents. Report
   outcome, timing and observed HTTP result only.
5. Record the result against W7 in `odd/vaultwarden/testing-plan.md`. A failed
   fill stays `BLOCKED`/`FAIL`; it is never reported as a PASS from the `302`.

## Gate B — WebAuthn/FIDO2 registration with the real origin

1. Stay in the same browser session at `https://vaultwarden.athanor.local/`
   and register a hardware key in the web vault's two-step-login settings.
2. Confirm the relying-party origin shown by the browser/keys is the pinned
   `DOMAIN`, `https://vaultwarden.athanor.local` — scheme and host, not
   `http://localhost` and not the Authelia origin. Registration with the wrong
   origin is a failure, not a cosmetic warning.
3. Complete a real challenge with the registered key and record that the
   challenge succeeded. Do not enroll a phone or a native client here:
   ADR-140's web SSO path does not authorize native API clients or remove the
   master-password step (ADR-134, mobile guide).
4. Record the observation with a timestamp and the exact origin used. Never
   paste key material, recovery codes or credential values.

## Gate C — KeePassXC → Vaultwarden cutover

1. Gate A must have a verified fill first. If it did not, stop here.
2. Move only **human** credentials you own. Keep the KeePassXC KDBX as the
   local human vault until the cutover is confirmed; keep every machine
   credential in OpenBao. No bulk export of machine secrets, no credential
   files in git, no `kubectl` reads of `Secret` payloads.
3. Use the web vault UI for the transfer; do not print, log, or paste values.
   Where a count is useful, report counts only (for example "N entries
   reviewed"), never entry contents.
4. After the move, re-run Gate A's fill once from Vaultwarden and record the
   result before declaring the cutover complete. The native-client/mobile path
   remains out of scope unless a new ADR decision creates it.

## Evidence checklist to paste back

Copy this block and fill it in; omit anything you cannot observe. No values.

```text
Gate A (web-vault fill/login): PASS | FAIL | BLOCKED
  observed (HTTP result + fill happened, no values): ...
  timestamp (UTC): ...
Gate B (WebAuthn/FIDO2 at https://vaultwarden.athanor.local): PASS | FAIL | BLOCKED
  observed (origin shown + challenge result, no key material): ...
  timestamp (UTC): ...
Gate C (KeePassXC cutover, human credentials only): PASS | FAIL | BLOCKED
  observed (counts/result only, no values): ...
  timestamp (UTC): ...
Guard rails confirmed: Zen signon.autofillForms=true, signon.rememberSignons=true;
  no fill before Gate A; no machine credentials in Vaultwarden; no native API lane.
Location header observed verbatim (no credential values; historical W8 row): ...
Hostname in Location matches auth.athanor.local: yes | no
Sign in with Authelia button present: yes | no
Existing Authelia session from Forgejo/other internal app reused: yes | no | not tested
Master password entered after SSO (value never recorded): yes | no
```

## References

- `docs/adr/140-vaultwarden-authelia-sso.md` — native Authelia OIDC client,
  SSO button, native-login break-glass and the irreducible master password.
- `docs/adr/134-vaultwarden-exposure-options.md` — retained internal-only
  exposure and human-vs-machine boundary; its edge-filter decision is superseded.
- `docs/guides/vaultwarden-mobile-integration.md` — native-client and mobile
  gaps; no native API lane authorized here.
- `odd/vaultwarden/testing-plan.md` — W7/W8/W9/W10 measured rows and the
  remaining not-run owner gates.
- `docs/guides/vaultwarden-restore-drill.md` — the separate isolated restore
  drill; not part of these gates.
