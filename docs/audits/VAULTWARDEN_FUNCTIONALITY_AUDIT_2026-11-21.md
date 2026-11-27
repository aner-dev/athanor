# Vaultwarden Functionality Audit — 2026-11-21

Scope: T1 of `odd/tasks/vaultwarden-integration.md` (S1, S5, S7). Docs-only: no manifests, no cluster access, no secret reads, no commit. Capability statements come from established upstream knowledge of Vaultwarden/Bitwarden client-server behaviour plus the prior read-only scouting recorded in the task's Log; primary upstream pointers are listed at the end. No web source was fetched for this audit. Statuses that depend on a concrete Vaultwarden release are marked "verify against the deployed version" rather than asserted.

## Short answer

A networked human vault buys **continuity and a governed sharing boundary** that a local KDBX does not: one credential set reachable from browser, phone, desktop and web, changes that propagate to those clients, organization-owned collections with per-user access, and server-enforced 2FA, emergency access and Send. A local KDBX buys strong client-side encryption, offline ownership and zero service to maintain — but nothing propagates, nothing is shared with an access boundary, and there is no user lifecycle to govern.

That is the whole delta. Vaultwarden does **not** offer stronger encryption than KeePassXC, and it does **not** become the home for machine credentials.

## Current homelab baseline (names only, no values)

- Human secrets today: **KeePassXC local KDBX vault**, opened in the GUI on the workstation.
- Browser workflow today: **KeePassXC-Browser is absent** (prior scouting, task Log L5; a native messaging host exists only for Tridactyl). Browser logins are a manual copy-from-GUI step today.
- Machine material today: **OpenBao is the machine-material SSOT**; host agents materialize credentials into one process environment from it, and cluster workloads receive them through ESO.
- No Vaultwarden instance, no sharing topology, and no second human user have been established.

Verdict legend used below: **Covered locally** = existing tool already supplies it; **Client-side gap** = real friction, but fixable without a server; **Conditional** = value only appears if the multi-device/team trigger is real (S7); **Not a goal** = deliberately stays with another system; **Not shipped** = upstream does not provide it as an equivalent feature.

## Capability inventory

### A. Vault storage and cryptography

| Capability | What it gives the user | What it explicitly does NOT give | Current homelab alternative | Gap verdict |
|---|---|---|---|---|
| A1. Server-held, client-side-encrypted vault | Ciphertext stored server-side; any authorized client can fetch and decrypt it with the master password | No stronger encryption than a KDBX: both are client-side encrypted at rest; the server is trusted with metadata and availability, not with plaintext | KeePassXC local KDBX (encrypted database, opened in the GUI) | Covered locally. No cryptographic reason to move. |
| A2. Self-hosted data residency | The encrypted vault, attachments and metadata stay on infrastructure the operator controls | No automatic protection against a lost master password (no escrow, no admin plaintext recovery), and no legal/compliance guarantee by itself | Local KDBX file on operator-controlled storage | Covered locally. Residency is already satisfied. |
| A3. Structured vault types (logins, secure notes, cards, identities, attachments) | Uniform item model across all Bitwarden clients, with search and generated values | Not a general-purpose secret store for services; no TTL, dynamic issuance, leases or audit-driven machine authorization | KeePassXC entries and attachments; OpenBao for machine material | Covered locally for human use; Not a goal for machine use. |
| A4. Import/export and migration path | KeePassXC/KeePass data can be imported into Bitwarden clients; export exists for exit | Not an automatic two-way sync with KDBX; after migration the KDBX and the vault can diverge | KeePassXC local KDBX remains the source until any explicit migration decision | Covered locally. Migration is a human choice, not an implicit requirement. |

### B. Clients and sync

| Capability | What it gives the user | What it explicitly does NOT give | Current homelab alternative | Gap verdict |
|---|---|---|---|---|
| B1. Browser extension (autofill, capture, password generator) | Login fields filled from the vault in the browser session; new credentials captured and generated in place | Does not make the browser a safe place to store the master secret; does not remove the need to unlock a vault; extension must be trusted | KeePassXC-Browser is **absent** today; manual copy from the KeePassXC GUI (Log L5) | Client-side gap: installing KeePassXC-Browser addresses it without a server. Conditional on multi-device if sync is wanted. |
| B2. Mobile clients (iOS/Android), biometric unlock, offline cache | Human credentials available away from the workstation, with offline access to recently synced items | Offline cache is not a backup; a lost device still needs revocation of its access; biometrics unlock the local client, not the server | No mobile vault today (KDBX is workstation-bound per scouting) | Conditional — real only if a second device is an established need (S7). |
| B3. Desktop application | Full vault UI outside the browser, independent of a browser extension | Not a replacement for the CLI's scriptability; not a machine-secret source | KeePassXC desktop GUI | Covered locally on the single workstation. |
| B4. CLI (`bw`) and API access | Scriptable read/write of vault items against a self-hosted server URL; useful for human-vault automation and import | Not a machine-secret SSOT: scripts would inherit human vault access; no leases, dynamic credentials or fine-grained machine policy | OpenBao + `mise run gh:agent` / `gt:agent` / `podman:login` style materialization | Not a goal — OpenBao stays the machine-material SSOT (S5). |
| B5. Web vault | Server-hosted UI for vault access and account/organization administration from any browser | Requires reaching the server; not an offline fallback; the admin surface must be deliberately exposed | KeePassXC GUI plus local docs | Conditional — useful for administration, but creates an exposure decision owned by T2. |
| B6. Sync semantics across clients | One account state shared by all clients; item edits propagate | Self-hosted Vaultwarden does not provide the same push-relay behaviour as the hosted Bitwarden service; delivery/polling details are version- and proxy-dependent — verify before promising instant sync | No sync today; each KDBX edit is local | Conditional — sync is the core server value if multiple devices are real. |
| B7. Multiple-device enrollment | Adding a phone/browser is an account login plus 2FA decision, not a file copy | Every added device widens the human-vault attack surface and needs an explicit revocation story | Manual KDBX copies, if any | Conditional — unproven in this environment (S7). |

### C. Sharing and organization governance

| Capability | What it gives the user | What it explicitly does NOT give | Current homelab alternative | Gap verdict |
|---|---|---|---|---|
| C1. Organizations and collections | Shared containers with access separated from personal vaults; members see only assigned collections | No sharing obligation is created by deploying the server; the assumed environment has no team need (S7) | No human sharing today; OpenBao governs machine material, not people | Conditional — not an established need. |
| C2. Groups (Bitwarden enterprise-style) | Group-based collection assignment at scale, instead of per-user grants | **Verify against deployed version**: group support in Vaultwarden has been partial/version-dependent; do not assume enterprise parity | None; single human, no groups | Conditional and version-gated. No need demonstrated. |
| C3. Organization policies | Server-side constraints such as requiring 2FA, restricting Send or export in supported versions | Not the full hosted-Bitwarden enterprise policy catalogue; enforcement coverage varies by version — verify before relying on any named policy | Local discipline plus repo conventions (`AGENTS.md`, host-credential standard) | Conditional and partial. Do not count as a compliance control. |
| C4. Event / audit logs | Stream of security-relevant events for an organization if the server emits them | **Not shipped as hosted-Bitwarden-style event logs/audit export** in Vaultwarden; ordinary server logs are not a SIEM-grade trail | Repo git history, Forgejo audit surface, OpenBao audit device for machine material | Not shipped. A sharing need would make this a real limitation; none is asserted today. |
| C5. Emergency access | Trusted-contact workflow with a configured wait time for access to a vault | Not account recovery for the master password; not instantaneous; must be enabled/configured and tested | No equivalent today; KDBX recovery depends on operator backups and memory | Conditional — valuable only with a second human in the picture. |
| C6. Send (encrypted text/file links) | Share a time-limited, encrypted payload with someone outside the vault without exposing the vault | Not a file-hosting service or a backup; retention/size limits apply; must be enabled/configured per deployment | No equivalent today; ad-hoc transfer paths are out of scope here | Conditional — no recipient or sharing need established (S7). |

### D. Authentication

| Capability | What it gives the user | What it explicitly does NOT give | Current homelab alternative | Gap verdict |
|---|---|---|---|---|
| D1. Second factors: TOTP, email, Duo, YubiKey OTP | Extra factor on vault login; TOTP is the common self-hosted choice; recovery codes are issued | Email 2FA is weaker than TOTP/hardware keys; 2FA protects the vault, not every host login | KeePassXC has no server login to protect; host credentials come from OpenBao with the KeePassXC pop-up only for the OpenBao root token | Conditional — matters when the vault is network-reachable. |
| D2. FIDO2 / WebAuthn security-key 2FA | **Shipped** as a second factor with hardware keys; phishing-resistant login step for the vault | Not passwordless login; not a replacement for the master password; browser/platform support still matters | No current vault login; hardware-key use on other hosts is outside this audit | Conditional — shipped capability, no current need to consume it. |
| D3. Passkeys / passwordless login | In hosted Bitwarden, a passkey can be used to sign in without typing the master password | **Honest status: not shipped as a supported, equivalent Vaultwarden server login feature in this audit baseline.** Client-side passkey *records* may sync as ciphertext depending on client/server version, but "log in with passkey" parity must be demonstrated on the exact deployed version before it is claimed | None today; no passwordless human-vault flow | Not shipped (do not budget for it). Verify version before any future slice counts it. |
| D4. Account unlock / recovery controls | Recovery codes and admin-side account disablement/recovery paths for users | Admin cannot decrypt a user's vault by resetting a password; lost master password is still data loss | KDBX password/keyfile recovery is an operator backup problem | Covered locally, with the same loss risk. |
| D5. Master-password KDF and vault unlock | One human-memorable secret gates client-side decryption | Vaultwarden does not improve on KeePassXC's KDF options; unlock is per client/session | KeePassXC local KDBX with its own KDF | Covered locally — not a differentiator (S5). |

### E. Administration and API / integrations

| Capability | What it gives the user | What it explicitly does NOT give | Current homelab alternative | Gap verdict |
|---|---|---|---|---|
| E1. Admin panel (users, invitations, organizations, signup controls) | Self-service account lifecycle for a self-hosted human vault | An admin panel reachable on the network is itself an exposure decision; no need exists for a single human | No user lifecycle today; repo access is Forgejo + git, machine credentials in OpenBao | Conditional — only with a team or external users. |
| E2. SMTP / invitation configuration | Invite emails and account notifications from the server | No mail transport exists by mere deployment; running SMTP is an added subsystem | Existing repo notification paths are unrelated | Conditional and extra operational surface. |
| E3. Bitwarden API compatibility (CLI, SDK-shaped clients) | Standard clients and scripts can talk to the self-hosted endpoint | **Not shipped**: SCIM, LDAP sync, hosted-style SSO, webhooks and deep directory integration are not supplied by Vaultwarden as first-class equivalents | OpenBao plus existing `mise run *:agent` materializers | Not a goal for machine flow; OpenBao remains SSOT. |
| E4. Reverse-proxy / identity-aware exposure | Can sit behind TLS and an identity-aware proxy alongside other homelab apps | Proxying does not choose the exposure model; LAN-only, Authelia-gated internal, and public options are compared in the separate ADR (T2), not here | Existing website-exposure and host-credential conventions | Out of scope here — no requirement invented by this audit. |

### F. Operational surface

| Capability | What it gives the user | What it explicitly does NOT give | Current homelab alternative | Gap verdict |
|---|---|---|---|---|
| F1. Backup and restore of server state | One database plus attachments/config/keys to back up, instead of a full hosted stack | Ciphertext still needs backup discipline; restore must be tested; a bad backup is not rescued by client-side encryption | KDBX file backup plus OpenBao raft/backups under existing conventions | Covered locally today. Would become a new backup object only if deployed. |
| F2. Upgrade path | Single image/binary; digest pinning can be handled by the existing Renovate flow (pinning/grouping, `automerge: false`, per Log L5) | Renovate pinning is not an upgrade policy: release notes, DB migrations and pre-upgrade backup remain human decisions | Renovate already automates digest bumps for the homelab generally | No new capability; operational cost is additive, not removed. |
| F3. Security advisory monitoring | A new upstream component with its own advisories and release cadence to watch | No advisory feed or owner appears by deploying; no monitoring exists for a component that is not deployed | Existing Renovate/advisory posture covers repositories, not a new runtime service | Conditional — an owner and a revisit trigger would be needed only if deployment is chosen. |
| F4. Availability and maintenance model | Self-hosted service under operator control, with no third-party hosted dependency | No HA on a single node; downtime means no sync/web/admin, even though offline client caches keep working; maintenance is real work, not eliminated by Rust or popularity | KDBX is available whenever the file is; OpenBao is already an operated service | Cost to weigh in ROI; not a functional gap. |
| F5. Secret-material hygiene in operations | Vault contents remain encrypted client-side; admin and API paths need names-only handling | Does not authorize reading credential payloads into transcripts; no audit report may contain values | Repo rule: secrets are names-only, SOPS/Teller and OpenBao for material | Invariant kept — this report contains no values. |

## Reality check (S5, stated explicitly)

**KeePassXC is a local human vault. OpenBao is the machine-material SSOT. Vaultwarden's value is sync/sharing/governance — not stronger encryption and not machine-secret management.**

The user's premise in the task Log is correct: a KDBX opened in the KeePassXC UI is already strongly encrypted at rest with client-side keys, and OpenBao already governs machine material. Paying to deploy Vaultwarden cannot be justified by "better crypto" or by "a more Rust-native secret store". The only honest justification is a demonstrated need for networked human-vault behaviour: multiple devices needing the same credential state, shared collections with access control, and the governance features that come with them. None of those is established in the current single-node, single-human environment (S7).

The one friction point visible today — manual credential transfer into browser UIs — is primarily a **client-side** gap: KeePassXC-Browser is absent. Installing that extension addresses the workflow without introducing a server. Vaultwarden would address it too, but only as a side effect of accepting the server's deployment and exposure cost.

## Conditional ROI (S7 — assumptions, not established needs)

- **Single device, single human (current assumption):** ROI is dominated by cost. KeePassXC covers storage and crypto; OpenBao covers machine material; the browser-copy friction has a cheaper client-only remedy. Vaultwarden adds a service, an exposure decision, a backup object, an upgrade path and an advisory stream in exchange for sync/sharing that is not being used. No sharing need is asserted.
- **Multiple devices, same human:** sync becomes the trigger. The question changes from "is the crypto better?" to "is one authoritative, propagated human vault worth operating?" Offline mobile access and browser/desktop consistency are the concrete benefits; exposure and backup obligations are the concrete price.
- **Multiple humans / shared collections:** governance becomes the trigger — collections, user lifecycle, 2FA enforcement, emergency access and Send. This is the scenario where the server's value is hard to reproduce with KDBX. It is a **hypothetical trigger** here, not a finding.
- **Decision rule:** treat each trigger as a gate. Absent a real trigger, the correct ROI answer is "do not deploy"; present triggers should be recorded as evidence before any implementation slice is authorized.

## PROPOSAL — agentic "functionality audit" skill (T4, proposal only; nothing implemented here)

- **Inputs:** a named product/version, the audited environment's current toolchain and conventions, an explicit list of capability areas to cover, and the question being asked (what gap would this close?). No secrets, no live cluster state.
- **Checks:** enumerate capabilities per area; for each, record "gives / does not give / current alternative / gap verdict"; mark shipped, partial and not-shipped statuses with a version-verification flag; cross-check every claimed gap against an already-established need so hypothetical demand is not reported as fact.
- **Output shape:** short answer, baseline, per-area capability tables with the four columns used above, an explicit reality-check section, conditional ROI by trigger, and a references section separating fetched primary sources from recalled upstream knowledge.
- **Boundary:** proposal only. The skill itself is T4 and is not implemented, staged or authorized in this slice.

## Upstream references (known primary pointers; not fetched in this docs-only slice)

- Vaultwarden source: https://github.com/dani-garcia/vaultwarden
- Vaultwarden wiki (configuration and feature support): https://github.com/dani-garcia/vaultwarden/wiki
- Bitwarden help centre (client and hosted-feature semantics, including passwordless login): https://bitwarden.com/help/
