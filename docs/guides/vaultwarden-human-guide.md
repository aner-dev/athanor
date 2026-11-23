# Use the internal Vaultwarden web vault safely

This is the daily-use guide for the internal web vault at `https://vaultwarden.athanor.local`: an internal browser UI for **human** credentials that signs in with Authelia OIDC (ADR-139), while ADR-134's internal-only `*.athanor.local`, tailnet-for-off-LAN, no-public-route exposure stays in force. It is **not** a migration of KeePassXC, not a home for OpenBao machine material, and not a validated native-client or mobile service. KeePassXC remains the local human vault and today's browser fill is KeePassXC-Browser, verified by the owner with one real fill and no double-fill. The earlier edge-filter deployment was measured after merge (pod Running/Ready, HelmRelease and ESO Ready, the `vaultwarden-admin` Secret by name only, HTTPRoute Accepted/ResolvedRefs, DNS A `192.168.100.241`, anonymous edge `GET` → `302`, in-pod native API `401`, verifier 8/8 PASS); those probes predate the OIDC path, which is verified in the k3d lane before live rollout.

## Quick path

1. From the LAN (or the tailnet when off-LAN), open `https://vaultwarden.athanor.local` in the browser. If you already signed in with Authelia at another internal app such as Forgejo, the session is reused: no second Authelia login. Expected: the web-vault login page offers a **Sign in with Authelia** button.
2. Click **Sign in with Authelia**. In a browser with no Authelia session, this starts the OIDC redirect (`302` to `auth.athanor.local`); sign in there and return to the web vault. ADR-139 removed this route's edge filter, so the redirect comes from the app's SSO flow, not from the gateway.
3. Enter your Vaultwarden **master password** after SSO. It is still required to decrypt the vault: SSO replaces the email/password account login, not the key derived from the master password. No configuration removes this step. Keep the master password in your human KeePassXC vault.
4. If your email was invited by the operator but the login page shows no **Create account** button (`SIGNUPS_ALLOWED=false`), open `https://vaultwarden.athanor.local/#/register` directly. Enter the invited email and a master passphrase stored in your human KeePassXC vault, then submit. Expected: the vault unlocks. Vaultwarden checks `Invitation::take(&email)` before signup restrictions, so an invited account can register without SMTP. After that, use **Sign in with Authelia** at the root URL and enter the master password.
5. Set up TOTP as the second factor if it is required or if you are enrolling it, and keep the issued recovery codes in KeePassXC, outside the vault they protect. Expected: the second factor is accepted and recovery remains available without the web vault.
6. Use KeePassXC-Browser for browser fills and the web vault only for the vault records you choose to manage there. Expected: one fill, no double-fill, and no second copy of the same credential.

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
- One tool at a time for a given login: KeePassXC-Browser is the verified browser-fill path; the web vault is an internal browser UI. Do not cut over, bulk-import credentials, or disable Zen's built-in store.
- Do not install or rely on the Bitwarden browser extension, phone app, or desktop client yet. ADR-139 validates the web-vault SSO path only: native-client enrollment, private-CA trust and API reachability are unverified, no separate API lane is authorized, and the master password is still required on any client that does work.
- The admin token exists only as `vaultwarden-admin` via ESO. Never print or paste its value; the admin panel is break-glass, not part of the daily flow.
- Send, organizations, emergency access, groups, event logs and passkey login are conditional, unconfigured, or not shipped/verified in this deployment. Do not rely on them without verification.
- Backup freshness (P6) is a known SIGNAL red and the backup drill is pending. No restore is promised; keep KeePassXC as the source you can already recover from.
- Exposure stays internal-only with no public route; off-LAN use requires the tailnet.

## If something looks wrong

| Observed signal | Meaning | Action |
|-----------------|---------|--------|
| Anonymous edge `GET` → `302` to `auth.athanor.local` (historical edge-filter measurement) | Pre-ADR-139 behaviour: the gateway redirected before the app rendered; with native OIDC the vault login page loads and **Sign in with Authelia** starts the redirect | Click the SSO button when the vault login appears |
| Authelia sign-in fails during the SSO redirect | Authelia or the in-cluster issuer path is unavailable; ADR-139 removed the edge filter, so this affects new SSO sign-ins, not an already-unlocked vault | Retry when Authelia recovers, or use the retained native email/password login (`SSO_ONLY=false`) as break-glass; the master password is still required |
| Native API probe → `401` | Expected app-native auth response (measured in-pod); not a browser failure | Do not install native clients or open an API lane |
| `vaultwarden.athanor.local` does not resolve to `192.168.100.241` | The internal name is not resolving from your network (Blocky is the LAN resolver; off-LAN needs tailnet routes and DNS) | Check resolver/LAN or tailnet status before entering any credential |
| Pod not Running/Ready | The workload is unhealthy; post-merge state was Running/Ready | Pause vault edits; check pod and HelmRelease status |
| Login shows "unexpected error" and logs show `POST /identity/connect/token => 415` (historical, fixed in PR #837) | The old edge `ExternalAuth` filter copied Authelia response headers into the login POST and broke its form framing; ADR-139 removes that filter from this route | Do **not** inspect or restore `Remote-*` headers for this host. If 415 recurs, report a new app/token-exchange defect with a timestamp; a private-window retry is not a fix |
| After **Sign in with Authelia** the vault still asks for the master password | Expected under ADR-139: SSO authenticates the account; the master password derives the decryption key and cannot be replaced by SSO | Enter the passphrase from your KeePassXC vault; keep recovery codes outside the vault |
| No **Sign in with Authelia** button on the vault login page | The native OIDC client or Vaultwarden's `SSO_ENABLED` is missing or misconfigured; clearing the Authelia cookie is not the fix | Report to the operator; the retained native login (`SSO_ONLY=false`) remains break-glass |
| Backup SIGNAL red (P6) | Known signal; drill pending, no restore proof | Keep KeePassXC as the source; follow the testing plan, do not assume restore |

## What is not configured yet

| Area | Honest status | Pointer |
|------|---------------|---------|
| Mobile / native clients | Pending: the phone node is offline, private-CA/TLS trust on the device is unresolved, and ADR-139's OIDC client proves the web-vault path only. Native enrollment and master-password entry on a phone are unverified; no API lane is authorized. Link is documentation of pending work, not a solved path | [Vaultwarden mobile integration](vaultwarden-mobile-integration.md) |
| Send, organizations, emergency access, groups, event logs, passkey login | Conditional, unconfigured, or not shipped/verified; no reliance without verification | [Functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md) |
| Backup drill | Pending; P6 is a known SIGNAL red | [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) |
| WebAuthn / absolute-link proof | Static `DOMAIN`↔route origin parity is proven; runtime browser registration and absolute-link generation remain unverified | [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) and [ADR-134](../adr/134-vaultwarden-exposure-options.md) |

## Checklist

- [ ] I can open the URL and see **Sign in with Authelia**; if I had no Authelia session, the button took me to Authelia and back.
- [ ] An existing Authelia session from another internal app (for example Forgejo) was reused; I signed in with an account that already exists, and I did not invent a signup flow.
- [ ] I entered the master password after SSO and know that SSO cannot remove it.
- [ ] KeePassXC stays my local human vault and KeePassXC-Browser is my browser-fill path.
- [ ] TOTP and its recovery codes are handled outside the vault they protect.
- [ ] I have not installed Bitwarden clients, bulk-imported credentials, disabled Zen's built-in store, or used the admin token.
- [ ] I know the backup drill is pending and I do not have a restore promise.

## Next step

Read the [Vaultwarden mobile integration guide](vaultwarden-mobile-integration.md) before attempting any phone path, the [ADR-139 native OIDC decision](../adr/139-vaultwarden-authelia-sso.md) for the SSO button and master-password boundary (with [ADR-134](../adr/134-vaultwarden-exposure-options.md) still governing internal-only exposure), the [Vaultwarden functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md) for capability limits, and the [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) for what is proven and what remains pending.
