# Choose the browser fill path: KeePassXC-Browser or the Vaultwarden extension

Start with the answer: **KeePassXC stays the local human vault and the owner-verified fill path.
The approved Bitwarden browser extension is for the smaller set of logins you deliberately manage
in the internal Vaultwarden.** This is not a migration, not "install both and let them compete", and
not a claim that a Rust server encrypts better than a KDBX file. It is a decision about *where one
credential lives* and *which single browser path fills it*. The daily procedure is in the
[Vaultwarden human guide](vaultwarden-human-guide.md); this document explains the trade-offs and
what configuration can actually be codified.

For "why does this exist at all", see [Vaultwarden usage intent](vaultwarden-usage-intent.md).

## Verdict first

| Your real situation | Choose | What you still accept |
|---------------------|--------|-----------------------|
| One workstation, no demonstrated second device or sharing need, credentials already in a KDBX | KeePassXC + KeePassXC-Browser (install the extension if it is genuinely absent) | No sync and no shared access boundary; manual keyfile/backup discipline stays yours |
| A login must be reachable from the internal web vault, or a real multi-device/sharing trigger is recorded | Bitwarden browser extension pointed at `https://vaultwarden.athanor.local`, for that login only | Authelia and the server become dependencies for new sign-ins; master password still required; backup drill P6 is pending |
| You want a guarantee that the server copy can be restored | Neither tool supplies that promise today | Keep KeePassXC as the source you can already recover; P6 is a known SIGNAL red, not a completed drill ([testing plan](../../odd/vaultwarden/testing-plan.md)) |
| You want "one UI for every password" by bulk-importing the KDBX | Do not do it | No bulk import, no cutover, no second copy of the same credential |

**Do not install both paths for the same login.** One fill path per login: KeePassXC-Browser *or*
the approved Bitwarden extension, never both. No machine material goes into either: OpenBao remains
the machine-material SSOT.

## What each path is good at — and what it lacks

### KeePassXC + KeePassXC-Browser

- **Good at:** a local, client-side-encrypted human database you own outright; works offline; no
  server, no account, no Authelia hop, no admin panel, no upgrade/advisory stream to operate.
  KeePassXC-Browser removes the manual copy-from-GUI step for entries in that database.
- **Lacks:** no server-backed sync to another device, no sharing with a per-user access boundary,
  no central user lifecycle, and no standard cross-client UX beyond the KeePassXC family. Browser
  fill ergonomics are good but are tied to that browser/profile and its native-messaging setup.
- **Not a differentiator:** a KDBX is already strongly encrypted at rest. Moving it to a server
  does not improve the cryptography ([functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md)).

### Bitwarden extension + self-hosted Vaultwarden + Authelia OIDC

- **Good at:** one server-backed vault state reachable through standard Bitwarden clients and their
  familiar autofill/generator UX; SSO reuses the existing Authelia session from another internal app
  instead of adding a second identity plane (ADR-140, extended for the extension by ADR-142). The
  web vault and the extension see the same account; access stays internal-only
  ([ADR-134](../adr/134-vaultwarden-exposure-options.md)).
- **Costs, stated plainly:**
  - The server and Authelia are runtime dependencies for new sign-ins. Authelia down means the OIDC
    hop fails; the retained native login (`SSO_ONLY=false`) is break-glass, not a daily convenience.
  - **SSO does not remove the master password.** It authenticates the account; the passphrase
    derives the decryption key on every unlock. Bitwarden's own
    [log in vs unlock](https://bitwarden.com/help/understand-log-in-vs-unlock/) and
    [SSO FAQs](https://bitwarden.com/help/sso-faqs/) document that boundary. No setting here
    removes it; keep the passphrase in KeePassXC and the recovery codes outside the vault they
    protect.
  - **No restore promise.** Backup freshness (P6) is a known SIGNAL red and the drill is pending;
    the server being client-side encrypted does not make a bad backup good.
  - **Desktop and mobile are not validated** for this deployment (ADR-142): phone private-CA trust,
    native-client enrollment and a separate API lane are unresolved. "Bitwarden has apps" is not a
    statement about this Vaultwarden.
  - More UI surface: account email, SSO action, master password, per-profile fill preferences. Some
    of it can be preset; most of it cannot (next section).
- **Also not a differentiator:** "widely recommended" and "Rust-based engine" describe adoption and
  implementation, not a stronger guarantee for human credentials than KeePassXC already provides.

## How to choose per login

| Login situation | Fill path | Rule |
|-----------------|-----------|------|
| Existing entry in your KDBX, single workstation | KeePassXC-Browser | Leave the Bitwarden extension logged out or ignore that login; do not create a duplicate Vaultwarden item |
| New human login you deliberately put in the internal web vault because sharing/sync is now real | Approved Bitwarden extension | Create it once in Vaultwarden; do not also store the same value in KeePassXC |
| Account setup, invite, recovery-code handling, or an audit of what is stored | Web vault or KeePassXC GUI, as appropriate | The web vault is an internal browser UI, not a second fill path; keep TOTP recovery codes outside the vault they protect |
| Machine/host credentials, tokens, admin material | Neither | OpenBao and the repo's governed credential flows; the admin token is break-glass, not a password-manager record |
| A login whose owner is no longer sure which vault holds it | Pause | Find the one record, disable the other path for that site, then proceed; never let two extensions auto-fill one form |
| Off-LAN access without the tailnet | Neither | ADR-134 forbids a public route; off-LAN use requires the tailnet |

## Config as code: what is real and what is not

Server-side configuration and browser-extension state are different systems. The hostname, route,
TLS, Authelia OIDC client, Vaultwarden SSO settings and network policies are GitOps-managed in this
repo ([ADR-134](../adr/134-vaultwarden-exposure-options.md),
[ADR-140](../adr/140-vaultwarden-authelia-sso.md),
[ADR-142](../adr/142-vaultwarden-browser-extension.md)). The extension's account selection, login
action, unlock state and fill preferences live in the **browser profile**, outside Flux.

| Area | Config-as-code status | Evidence and consequence here |
|------|-----------------------|-------------------------------|
| Server URL at install | **Yes — browser managed policy.** Chromium and Firefox can preconfigure the self-hosted URL when the extension is installed | [Configure self-hosted clients](https://bitwarden.com/help/configure-clients-selfhost/) describes the per-extension `policies.json` / `ExtensionSettings` path. The upstream [managed_schema.json](https://github.com/bitwarden/clients/blob/main/apps/browser/src/managed_schema.json) contains only `environment.{base,webVault,api,identity,icons,notifications,events}`; `base` is normally enough. Set it to `https://vaultwarden.athanor.local`, never a Bitwarden cloud URL. This replaces only the manual "set server URL" click, and only for fresh/reset extension installs |
| Other extension policies | **No production keys beyond `environment.*`.** The same schema has no SSO-identifier, login, unlock, timeout, autofill or deny-switch entries | Do not mistake an in-flight MDM framework (`libs/managed-settings`) for shipped behaviour. Disabling the browser's native password manager remains a manual browser-settings step documented by [Bitwarden](https://bitwarden.com/help/disable-browser-autofill/), not an extension policy key |
| `bw` CLI | **Its own client state only.** `bw config server` / the CLI's server setting configure the CLI, not the browser extension | See [Bitwarden CLI](https://bitwarden.com/help/cli/). It cannot change an extension's account, SSO flow, unlock state or per-profile fill toggles; it is also not a machine-secret channel here ([functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md)) |
| Bitwarden API | **Its own client state only.** API calls address the server endpoints and use their own auth | See [Bitwarden API](https://bitwarden.com/help/api/). No API call writes Chrome/Firefox extension policy or performs the browser's interactive Authelia redirect |
| Organization policies stored on the server | **Partial and version-dependent.** Vaultwarden implements only a subset of Bitwarden's organization policies; do not promise `Require SSO`, vault-timeout or `Remove export` enforcement here | See the [Vaultwarden wiki](https://github.com/dani-garcia/vaultwarden/wiki) and the audit's C3 row. These are server-side org constraints, not extension configuration; absence of a policy is not a client-side toggle you can script |
| SSO identifier, SSO login action, master-password unlock, per-login fill-path choice | **No managed key and no API call.** These remain human UI actions in each browser profile | [Using SSO](https://bitwarden.com/help/using-sso/) and [SSO FAQs](https://bitwarden.com/help/sso-faqs/) describe the interactive flow; [understand log in vs unlock](https://bitwarden.com/help/understand-log-in-vs-unlock/) explains why the passphrase step survives SSO. There is no key that supplies an SSO identifier, starts the login, or unlocks the vault, and no positive "enable SSO" toggle to set |
| Changing the server environment later | **Documented procedure, not magic state sync** | [Change client environment](https://bitwarden.com/help/change-client-environment/) explains how clients repoint. An existing browser profile still needs its own attention; GitOps changes to the Vaultwarden workload do not rewrite extension state |

### Mandatory UI steps that remain (per browser profile)

1. Install the approved extension from the browser's add-on store (policy can force installation; it
   does not create a usable session).
2. Set the server URL to `https://vaultwarden.athanor.local` — preset the extension's
   `environment.base` managed policy **before installation**, or click it in the sign-in screen if no
   policy is in place. An already-installed extension needs a reset/reinstall to pick up the policy.
   Never use the Bitwarden cloud server.
3. Enter the invited account **email**, then click **Use single sign-on**. There is no policy key for
   either action.
4. Complete the Authelia hop (an existing internal session is reused) and return through
   Vaultwarden's callback. Authelia unavailability affects this step.
5. Enter the Vaultwarden **master password** to unlock. This happens on every unlock; SSO cannot
   derive the key. Keep the passphrase in KeePassXC.
6. Enrol or verify TOTP if required, and store the issued recovery codes outside the vault they
   protect. No configuration removes this custody task.
7. Decide, per login, that this extension is the one fill path for that record and leave
   KeePassXC-Browser alone for it. Per-profile fill preferences are profile state, not repo state.

A reset browser profile means repeating steps 2–7. That is an honest limitation, not a defect in this
guide. The gap was raised upstream as [bitwarden/clients#24987](https://github.com/bitwarden/clients/issues/24987)
(preset SSO identifier and first-run settings via managed configuration); it is a request, not a
capability you can rely on today.

## Guardrails that do not change

- KeePassXC remains the local human vault; OpenBao remains the machine-material SSOT.
- One fill path per login. No bulk import, no cutover, no second copy of the same credential, no
  disabling the browser's built-in store in favour of a blanket migration.
- Internal-only exposure with no public route; off-LAN use needs the tailnet (ADR-134).
- Desktop/mobile clients stay out of scope (ADR-142); see the
  [mobile integration guide](vaultwarden-mobile-integration.md) before any phone path is proposed.
- The admin token exists as `vaultwarden-admin` via ESO and is break-glass; no value is printed,
  pasted into a vault, or used for daily sign-in.
- Backup drill P6 is pending: no restore is promised. Keep the KDBX you can already recover.

## Checklist

- [ ] I picked the fill path per login before touching either extension.
- [ ] I can say which vault owns each credential; no credential exists in both.
- [ ] I know the server URL can be preset by managed policy, but email → SSO → master password
      cannot.
- [ ] I know SSO reuses the Authelia session and does not replace the master password.
- [ ] I have not installed or enrolled desktop/mobile clients, bulk-imported the KDBX, or used the
      admin token.
- [ ] I know the backup drill is pending and I have no restore promise.

## Next step

Follow the [Vaultwarden human guide](vaultwarden-human-guide.md) for the actual sign-in and daily
use, [ADR-142](../adr/142-vaultwarden-browser-extension.md) for the approved two-hop extension SSO
path, [ADR-140](../adr/140-vaultwarden-authelia-sso.md) for the master-password boundary,
[ADR-134](../adr/134-vaultwarden-exposure-options.md) for internal-only exposure, and the
[functionality audit](../audits/VAULTWARDEN_FUNCTIONALITY_AUDIT_2026-11-21.md) for what the
server does and does not supply.
