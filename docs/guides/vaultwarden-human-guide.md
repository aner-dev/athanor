# Use the internal Vaultwarden web vault and browser extension safely

This is the daily-use guide for the internal web vault at `https://vaultwarden.athanor.local` and the approved Bitwarden browser extension: an internal browser path for **human** credentials that signs in with Authelia OIDC (ADR-140, extended for the extension by ADR-142), while ADR-134's internal-only `*.athanor.local`, tailnet-for-off-LAN, no-public-route exposure stays in force. It is **not** a migration of KeePassXC, not a home for OpenBao machine material, and not a validated desktop or mobile service. KeePassXC remains the local human vault; KeePassXC-Browser is the owner-verified fill path and the Bitwarden browser extension is an approved alternative for records you choose to manage in Vaultwarden — one fill path per login, never both. The earlier edge-filter deployment was measured after merge (pod Running/Ready, HelmRelease and ESO Ready, the `vaultwarden-admin` Secret by name only, HTTPRoute Accepted/ResolvedRefs, DNS A `192.168.100.241`, anonymous edge `GET` → `302`, in-pod native API `401`, verifier 8/8 PASS); those probes predate the OIDC path, which is verified in the k3d lane before live rollout. The extension's `client_id=browser` authorize request was probed read-only and measured `307` to Authelia (ADR-142 S4); a real extension click-through is operator-attested, not agent-proven (S6).

For "why does this exist at all", see [Vaultwarden usage intent](vaultwarden-usage-intent.md).

## Quick path

1. From the LAN (or the tailnet when off-LAN), open `https://vaultwarden.athanor.local` in the browser. If you already signed in with Authelia at another internal app such as Forgejo, the session is reused: no second Authelia login. Expected: the web-vault login page offers a **Sign in with Authelia** button.
2. Click **Sign in with Authelia**. In a browser with no Authelia session, this starts the OIDC redirect (`302` to `auth.athanor.local`); sign in there and return to the web vault. ADR-140 removed this route's edge filter, so the redirect comes from the app's SSO flow, not from the gateway.
3. Enter your Vaultwarden **master password** after SSO. It is still required to decrypt the vault: SSO replaces the email/password account login, not the key derived from the master password. No configuration removes this step. Keep the master password in your human KeePassXC vault.
4. If your email was invited by the operator but the login page shows no **Create account** button (`SIGNUPS_ALLOWED=false`), open `https://vaultwarden.athanor.local/#/register` directly. Enter the invited email and a master passphrase stored in your human KeePassXC vault, then submit. Expected: the vault unlocks. Vaultwarden checks `Invitation::take(&email)` before signup restrictions, so an invited account can register without SMTP. After that, use **Sign in with Authelia** at the root URL and enter the master password.
5. Set up TOTP as the second factor if it is required or if you are enrolling it, and keep the issued recovery codes in KeePassXC, outside the vault they protect. Expected: the second factor is accepted and recovery remains available without the web vault.
6. Use KeePassXC-Browser or the approved Bitwarden browser extension for browser fills, and the web vault only for the vault records you choose to manage there. Expected: one fill path per login, no double-fill, and no second copy of the same credential.

## Browser extension (approved path)

ADR-142 approves the Bitwarden browser extension for this Vaultwarden. Desktop and mobile clients
are not approved here.

1. Install the Bitwarden browser extension from your browser's add-on store.
2. On the extension's sign-in screen choose the self-hosted server and set the server URL to
   `https://vaultwarden.athanor.local` — never the Bitwarden cloud server.
3. Enter your Vaultwarden account **email** first; the extension then offers **Use single sign-on**.
4. Click **Use single sign-on**. Expect a redirect to `https://auth.athanor.local`. An existing
   Authelia session (for example from Forgejo or the web vault) is reused: this is the mandatory
   OIDC hop, not a second login.
5. Authelia returns to Vaultwarden's own `https://vaultwarden.athanor.local/identity/connect/oidc-signin`
   callback and Vaultwarden redirects to the extension's stored
   `https://vaultwarden.athanor.local/sso-connector.html` with `code`/`state`. No new Authelia
   redirect URI and no Vaultwarden extension flag are needed (ADR-142).
6. Enter the Vaultwarden **master password** in the extension to decrypt the vault. SSO
   authenticates the account; it cannot derive the key. Keep the master password in KeePassXC and
   the issued recovery codes outside the vault they protect.

## What to do daily

| Task | Where | Expected result |
|------|-------|-----------------|
| Generate a password | The generator of the one vault you are using for that entry | A generated value stored once, not in two vaults |
| Store a login | Web vault item editor, or a KeePassXC entry — pick one | One record in one place; no bulk import or cutover |
| Change a login | The site's change form plus that entry's editor | New value replaces the old one in the chosen vault |
| Use TOTP | Vault account settings / your TOTP authenticator; KeePassXC-Browser for fills | Second factor works; recovery codes stay in KeePassXC |
| Audit an entry | Review the record in the web vault or KeePassXC | You can say what is stored and where; no extra copy is created |
| Copy from web vault | Web vault item view → the target login form | One value copied while KeePassXC-Browser does not also fill it |

## Guardrails

- Keep human credentials and machine material apart: KeePassXC is the local human vault, OpenBao remains the machine-material SSOT. No machine secret goes into Vaultwarden.
- One tool at a time for a given login: KeePassXC-Browser is the owner-verified fill path and the Bitwarden browser extension is the approved Vaultwarden path — never both for one login. The web vault is an internal browser UI. Do not cut over, bulk-import credentials, or disable Zen's built-in store.
- The Bitwarden **browser extension** is an approved client for this Vaultwarden (ADR-142): it uses the same Authelia OIDC account login, the same master password, and no new redirect URI or extension flag. Desktop and phone apps stay out of scope: private-CA trust on a phone and native-client enrollment are unverified, and no separate API lane is authorized. The read-only `307` probe is server-side evidence; real click-through is operator-attested, not agent-proven.
- The admin token exists only as `vaultwarden-admin` via ESO. Never print or paste its value; the admin panel is break-glass, not part of the daily flow.
- Send, organizations, emergency access, groups, event logs and passkey login are conditional, unconfigured, or not shipped/verified in this deployment. Do not rely on them without verification.
- Backup freshness (P6) is a known SIGNAL red and the backup drill is pending. No restore is promised; keep KeePassXC as the source you can already recover from.
- Exposure stays internal-only with no public route; off-LAN use requires the tailnet.

## If something looks wrong

| Observed signal | Meaning | Action |
|-----------------|---------|--------|
| Anonymous edge `GET` → `302` to `auth.athanor.local` (historical edge-filter measurement) | Pre-ADR-140 behaviour: the gateway redirected before the app rendered; with native OIDC the vault login page loads and **Sign in with Authelia** starts the redirect | Click the SSO button when the vault login appears |
| Authelia sign-in fails during the SSO redirect | Authelia or the in-cluster issuer path is unavailable; ADR-140 removed the edge filter, so this affects new SSO sign-ins, not an already-unlocked vault | Retry when Authelia recovers, or use the retained native email/password login (`SSO_ONLY=false`) as break-glass; the master password is still required |
| Native API probe → `401` | Expected app-native auth response (measured in-pod); not a browser failure or extension health check | Do not install desktop/mobile clients or open an API lane |
| `vaultwarden.athanor.local` does not resolve to `192.168.100.241` | The internal name is not resolving from your network (Blocky is the LAN resolver; off-LAN needs tailnet routes and DNS) | Check resolver/LAN or tailnet status before entering any credential |
| Pod not Running/Ready | The workload is unhealthy; post-merge state was Running/Ready | Pause vault edits; check pod and HelmRelease status |
| Login shows "unexpected error" and logs show `POST /identity/connect/token => 415` (historical, fixed in PR #837) | The old edge `ExternalAuth` filter copied Authelia response headers into the login POST and broke its form framing; ADR-140 removes that filter from this route | Do **not** inspect or restore `Remote-*` headers for this host. If 415 recurs, report a new app/token-exchange defect with a timestamp; a private-window retry is not a fix |
| After **Sign in with Authelia** the vault still asks for the master password | Expected under ADR-140: SSO authenticates the account; the master password derives the decryption key and cannot be replaced by SSO | Enter the passphrase from your KeePassXC vault; keep recovery codes outside the vault |
| No **Sign in with Authelia** button on the vault login page | The native OIDC client or Vaultwarden's `SSO_ENABLED` is missing or misconfigured; clearing the Authelia cookie is not the fix | Report to the operator; the retained native login (`SSO_ONLY=false`) remains break-glass |
| Extension offers no **Use single sign-on** after the email | Wrong server URL or an account that has not been invited/registered; the extension must point at `https://vaultwarden.athanor.local` first | Set the server URL, enter the invited email first, then retry SSO; do not switch to a desktop/mobile client or use the admin token |
| Backup SIGNAL red (P6) | Known signal; drill pending, no restore proof | Keep KeePassXC as the source; follow the testing plan, do not assume restore |

## What is not configured yet

| Area | Honest status | Pointer |
|------|---------------|---------|
| Desktop / mobile clients | Out of scope (ADR-142): the browser extension is approved, but desktop/mobile enrollment and master-password entry on a phone are unverified, the phone node is offline, and private-CA/TLS trust on the device is unresolved. No separate API lane is authorized; the link is pending work, not a solved path | [Vaultwarden mobile integration](vaultwarden-mobile-integration.md) |
| Send, organizations, emergency access, groups, event logs, passkey login | Conditional, unconfigured, or not shipped/verified; no reliance without verification | [Functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md) |
| Backup drill | Pending; P6 is a known SIGNAL red | [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) |
| WebAuthn / absolute-link proof | Static `DOMAIN`↔route origin parity is proven; runtime browser registration and absolute-link generation remain unverified | [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) and [ADR-134](../adr/134-vaultwarden-exposure-options.md) |

## Checklist

- [ ] I can open the URL and see **Sign in with Authelia**; if I had no Authelia session, the button took me to Authelia and back.
- [ ] An existing Authelia session from another internal app (for example Forgejo) was reused; I signed in with an account that already exists, and I did not invent a signup flow.
- [ ] I entered the master password after SSO and know that SSO cannot remove it.
- [ ] KeePassXC stays my local human vault; I use one fill path per login (KeePassXC-Browser or the approved Bitwarden browser extension), never both.
- [ ] TOTP and its recovery codes are handled outside the vault they protect.
- [ ] I installed only the approved Bitwarden browser extension, set its server URL to `https://vaultwarden.athanor.local`, and used email → **Use single sign-on** → Authelia → master password; I have not installed desktop/mobile clients, bulk-imported credentials, disabled Zen's built-in store, or used the admin token.
- [ ] I know the backup drill is pending and I do not have a restore promise.

## Next step

Read the [Vaultwarden mobile integration guide](vaultwarden-mobile-integration.md) before attempting any phone path, the [ADR-140 native OIDC decision](../adr/140-vaultwarden-authelia-sso.md) for the SSO button and master-password boundary and [ADR-142](../adr/142-vaultwarden-browser-extension.md) for the approved browser-extension two-hop path (with [ADR-134](../adr/134-vaultwarden-exposure-options.md) still governing internal-only exposure), the [Vaultwarden functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md) for capability limits, and the [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) for what is proven and what remains pending.
