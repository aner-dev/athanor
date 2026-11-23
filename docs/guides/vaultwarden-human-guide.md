# Use the internal Vaultwarden web vault safely

This is the daily-use guide for the internal web vault at `https://vaultwarden.athanor.local`: an Authelia-gated browser UI for **human** credentials, accepted as ADR-134 Option A (internal-only `*.athanor.local`, tailnet for off-LAN, no public route). It is **not** a migration of KeePassXC, not a home for OpenBao machine material, and not a validated native-client or mobile service. KeePassXC remains the local human vault and today's browser fill is KeePassXC-Browser, verified by the owner with one real fill and no double-fill. After merge, read-only probes measured pod Running/Ready, HelmRelease Ready, ESO Ready, the `vaultwarden-admin` Secret by name only, HTTPRoute Accepted/ResolvedRefs, DNS A `192.168.100.241`, anonymous edge `GET` → `302`, in-pod native API `401`, and the live verifier 8/8 PASS.

## Quick path

1. From the LAN (or the tailnet when off-LAN), open `https://vaultwarden.athanor.local` in the browser. Expected: an anonymous request is redirected to Authelia (`302`), never served unauthenticated.
2. Complete the Authelia login for the internal identity plane. Expected: you return to the web vault with a valid session; the edge filter is browser-only.
3. If your email was invited by the operator but the login page shows no **Create account** button (`SIGNUPS_ALLOWED=false`), open `https://vaultwarden.athanor.local/#/register` directly. Enter the invited email and a master passphrase stored in your human KeePassXC vault, then submit. Expected: the vault unlocks. Vaultwarden checks `Invitation::take(&email)` before signup restrictions, so an invited account can register without SMTP. After that, log in normally at the root URL.
4. Set up TOTP as the second factor if it is required or if you are enrolling it, and keep the issued recovery codes in KeePassXC, outside the vault they protect. Expected: the second factor is accepted and recovery remains available without the web vault.
5. Use KeePassXC-Browser for browser fills and the web vault only for the vault records you choose to manage there. Expected: one fill, no double-fill, and no second copy of the same credential.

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
- Do not install or rely on the Bitwarden browser extension, phone app, or desktop client yet. Those clients are not validated here: the Authelia edge filter covers the browser web UI, native API clients cannot complete the interactive redirect, and no separate unfiltered API lane was authorized.
- The admin token exists only as `vaultwarden-admin` via ESO. Never print or paste its value; the admin panel is break-glass, not part of the daily flow.
- Send, organizations, emergency access, groups, event logs and passkey login are conditional, unconfigured, or not shipped/verified in this deployment. Do not rely on them without verification.
- Backup freshness (P6) is a known SIGNAL red and the backup drill is pending. No restore is promised; keep KeePassXC as the source you can already recover from.
- Exposure stays internal-only with no public route; off-LAN use requires the tailnet.

## If something looks wrong

| Observed signal | Meaning | Action |
|-----------------|---------|--------|
| Anonymous edge `GET` → `302` to `auth.athanor.local` | Expected fail-closed redirect (measured after merge) | None; continue the Authelia login |
| Edge returns `403` | Authelia is down and the filter fails closed, as accepted with Option A | Wait for Authelia recovery; route-scoped break-glass is an operator action, not a daily workaround |
| Native API probe → `401` | Expected app-native auth response (measured in-pod); not a browser failure | Do not install native clients or open an API lane |
| `vaultwarden.athanor.local` does not resolve to `192.168.100.241` | The internal name is not resolving from your network (Blocky is the LAN resolver; off-LAN needs tailnet routes and DNS) | Check resolver/LAN or tailnet status before entering any credential |
| Pod not Running/Ready | The workload is unhealthy; post-merge state was Running/Ready | Pause vault edits; check pod and HelmRelease status |
| Login shows "unexpected error" and logs show `POST /identity/connect/token => 415` | The route's ExternalAuth filter was missing `allowedResponseHeaders`, so Cilium copied Authelia's response headers into the login POST and broke its form framing | Check that the HTTPRoute filter declares `Remote-User`, `Remote-Groups`, `Remote-Name` and `Remote-Email` as response headers; a private-window retry is not a fix |
| After Authelia sign-in the web vault still asks for its own login | Expected: ADR-119 uses an Authelia edge gate **plus** the app's native login; there is no Vaultwarden OIDC client by design | Complete the native login with the account master passphrase; the Authelia session does not replace it |
| Backup SIGNAL red (P6) | Known signal; drill pending, no restore proof | Keep KeePassXC as the source; follow the testing plan, do not assume restore |

## What is not configured yet

| Area | Honest status | Pointer |
|------|---------------|---------|
| Mobile / native clients | Pending: the phone node is offline, private-CA/TLS trust on the device is unresolved, and native API clients are outside the browser-only edge filter. Link is documentation of pending work, not a solved path | [Vaultwarden mobile integration](vaultwarden-mobile-integration.md) |
| Send, organizations, emergency access, groups, event logs, passkey login | Conditional, unconfigured, or not shipped/verified; no reliance without verification | [Functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md) |
| Backup drill | Pending; P6 is a known SIGNAL red | [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) |
| WebAuthn / absolute-link proof | Static `DOMAIN`↔route origin parity is proven; runtime browser registration and absolute-link generation remain unverified | [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) and [ADR-134](../adr/134-vaultwarden-exposure-options.md) |

## Checklist

- [ ] I can open the URL and reach the Authelia login, or I know the `302` is the expected start.
- [ ] I signed in with an account that already exists; I did not invent a signup flow.
- [ ] KeePassXC stays my local human vault and KeePassXC-Browser is my browser-fill path.
- [ ] TOTP and its recovery codes are handled outside the vault they protect.
- [ ] I have not installed Bitwarden clients, bulk-imported credentials, disabled Zen's built-in store, or used the admin token.
- [ ] I know the backup drill is pending and I do not have a restore promise.

## Next step

Read the [Vaultwarden mobile integration guide](vaultwarden-mobile-integration.md) before attempting any phone path, the [ADR-134 exposure decision](../adr/134-vaultwarden-exposure-options.md) for why the edge is browser-only and internal-only, the [Vaultwarden functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md) for capability limits, and the [Vaultwarden testing plan](../../odd/vaultwarden/testing-plan.md) for what is proven and what remains pending.
