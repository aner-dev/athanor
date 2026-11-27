# Cloud exit — vendored reference for export, decoupling and account deletion

**Reference date:** 2026-11-26. **Register:** operator reference (technical).
**Companion:** the checklist a human actually follows is [cloud-exit-human-guide.md](cloud-exit-human-guide.md).
**Provenance of the research:** `odd/tasks/cloud-exit-transport.md` § Log L4 (explorer evidence,
captured 2026-11-25). This page **vendors** that evidence — it does not re-research it and does not
extend it. Where the vendored evidence is thin, the gap is named in
[Remaining uncertainty](#remaining-uncertainty) instead of being filled in.

**Deletion is human-only and irreversible.** No script in this repository deletes an account and none
will be written: every step below is authenticated per person, rate-limited, dark-patterned on
purpose, and unrecoverable once confirmed. The automatable half of a cloud exit is export and
inventory (§ [What is automatable](#what-is-automatable-and-what-is-not)). The irreversible half stays
in a human's hands on purpose.

## How to read the claims

Each claim carries one of three tags, because they do not have the same weight:

- **(L4)** — vendored from the delegated research evidence for this task: `odd/tasks/cloud-exit-transport.md`
  § Log L4 plus the T3 brief that carries it (captured 2026-11-25). This is the strongest thing on the
  page: someone checked it and wrote it down.
- **(doc)** — the provider's own documentation or its flow itself, cited in [References](#references).
  A vendor page describes intent; it is not proof the flow behaves that way today.
- **(mechanism)** — inference from a documented mechanism, explicitly **not** a quoted provider
  sentence. Treat it as a hypothesis to confirm in the flow.

A **†** marks a vendor-published number that was **not re-verified** during this research. The flow
prints the real date before you confirm anything; the printed date always wins over this table.

## Provider map

| Provider | Entry point | Approx. depth | Blocking gates | Grace period | App-only |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Google** | `myaccount.google.com/deleteaccount` — Settings → Data & privacy → Delete your Google Account | long: settings → data & privacy → delete → password → second factor → final confirm | Password **and** second factor; a Workspace subscription, Play balance or developer assets must be resolved by their owner first; a supervised (child) account needs the family manager | none — confirmation is final. Residual copies in backup systems persist for a period Google documents on that page (not zero) (doc) | no — web is the canonical path; the device entry deep-links here |
| **Apple** | `privacy.apple.com` → Delete your account; on-device Settings → [your name] → Delete Account | medium: sign in + 2FA → request deletion → reason → access-code confirmation | Signed out of iCloud/Find My on **every** device, because Activation Lock **cannot be disabled after deletion** (L4); AppleCare and subscriptions cancelled first, since refunds cannot be processed afterwards (mechanism); a confirmation code delivered to a trusted device | short cooling-off window — the confirmation prints the deletion date; "a few days" (†) | no — web works, but 2FA needs one trusted Apple device |
| **Meta / Facebook** | Accounts Center (`accountscenter.meta.com`) → Personal details → Account ownership and control → Deactivation or deletion → pick the profile → Delete account | long: the shared-login Accounts Center adds a profile-selection layer before the deletion screen | Password; Pages and business assets you **solely** own must be transferred or deleted first; apps and websites you logged in with Facebook must be disconnected first; if the Facebook login is also Instagram's login this is a shared-identity decision, not one profile's (mechanism) | 30 days (†), cancellable by logging back in; backups may hold copies longer | no |
| **Instagram** | the same Accounts Center path (the legacy `instagram.com/accounts/remove/request/permanent/` redirects into it) | **measured: 13 clicks / 11 screens** (CHI '26, via L4) — the slowest of the measured pair | Password re-entry; blocked while the account is sole owner of a Page or business asset; the shared Accounts Center login must be understood before deleting either side | 30 days (†), cancellable by logging back in | no, but the prompts render reliably only in the app |
| **WhatsApp** | app → Settings → Account → Delete my account → phone number → confirm | short — but gated (see below) | The phone/SIM: there is **no web deletion path**; any Channel you administer needs another admin first; WhatsApp Business API is a separate offboarding | **0 — immediate and irreversible** (L4), and it destroys the attached Google Drive / iCloud chat backup (L4) | **yes** — deletion exists only in the app |
| **X** | Settings → Your account → Deactivate your account (export separately: Settings → Download an archive of your data) | short path, long export: deactivation is a click, the archive takes hours to days | Password; **third-party app authorization revoked first** (L4) — a stale app token re-authenticates the account and resurrects it | 30 days (†) from deactivation; logging in during the window cancels the deletion entirely | no |

## The three ordering inversions

Order is not cosmetic here. Three of these flows run backwards from the intuitive order, and each one
converts a finished exit into a silent failure.

### 1. X — revoke OAuth *before* deactivating

A deactivation target is still a live account to any client holding a user-context token. A
background client that re-authenticates — a phone app with a stored session, a calendar or IFTTT-style
connector, an old desktop client — lands inside the 30-day window and cancels the deletion, on its own,
without telling you. So: revoke every connected app (Settings → Security and account access →
Apps and sessions), change the password (which invalidates every session), *then* export, *then*
deactivate. An app you forgot is an app that can undo the exit (L4).

### 2. Apple — sign out of every device *before* deleting

Activation Lock is bound to the Apple Account, and it **cannot be disabled after that account is
deleted** (L4). Delete first and the hardware stays locked to an account that no longer exists; the
only recovery left is a service intervention with proof of purchase/ownership. Sign out of iCloud,
turn off Find My, verify `Activation Lock: off` on every device, and only then delete the account.
The deletion flow's own warning is a restatement of this inversion, not a new one.

### 3. WhatsApp + Google idleness — the delete takes the backup with it, and the backup's owner can vanish

Deleting a WhatsApp account **destroys the chat backup in the linked Google Drive** (or iCloud) (L4):
the history lives behind the account that just died, so the deletion you perform as cleanup is the
deletion that removes the export source you were counting on. Compounding it, Google may delete an
account that has been **inactive for two years** (L4) — so an abandoned Google account holding that
Drive backup can disappear in the middle of a migration nobody was watching. Both point the same way:
the export must be complete **and verified** before any deletion, and the Google account holding the
WhatsApp backup must stay active (or have its content copied out) until WhatsApp is done.

## "Delete" is not "erase"

Two operations with different objects, different instruments and different answers. Neither
substitutes for the other.

| | Account termination | Data-subject erasure |
| :--- | :--- | :--- |
| Object | the contract and the login | the personal data itself |
| Authority | the provider's own settings page | a statutory right against the controller |
| Output | the account is closed | a written answer within a statutory term |
| Reversible | no | no, but scope-limited |
| Fails when | you are locked out, or a stale session reopens it | you cannot substantiate the request, or the provider claims an exception |

**Why they run in parallel rather than in sequence** — three reasons, and all three are about standing:

1. A termination flow never asks for, and never records, a statutory erasure request. Closing an
   account is not a request, and providers do not treat it as one.
2. An erasure request against a **live** account can be answered partially, or refused on
   contract-performance/legal-hold grounds. Its scope has to be argued while you still have standing.
3. Once the account is closed you lose the only authenticated channel through which you could prove
   receipt, contest a refusal, or correct a mistake — and an art. 16 habeas data remedy needs a
   respondent you can still address.

So the request goes out **before or at the same time as** the deletion, the receipts are kept, and the
deletion is expected to complete regardless of the answer.

## Legal route status

| Instrument | Status as of 2026-11-26 | What it gives you on deletion friction |
| :--- | :--- | :--- |
| **Ley 19.628** (Chile) **art. 12** — access, rectification, cancellation | **operative law today** | The one statutory "cancellation" lever that exists now: a written request to the data controller. No click ceiling, no per-platform remedy, nobody with a clock. |
| **Ley 19.628 art. 16** — habeas data | **operative law today** | A court remedy for a refusal or a deficient answer. Cost: a lawyer and time, per account. |
| **Ley 21.719** (new data-protection statute) | **not operative** — enforcement postponed | Would introduce a real regime with an agency behind it. It does not bind today, and it is a data-protection statute first, not an anti-dark-pattern rule. |
| **Ley 21.855** | published in the **Diario Oficial 2026-11-23** | The instrument that moved Ley 21.719's entry into force from 2026-12-01 to **2027-10-15**. |
| **FTC "click-to-cancel"** (Negative Option Rule) | **vacated 2025-07-08** | Removes the one US rule aimed squarely at cancellation friction. A vacated rule cannot be invoked against a flow that makes you click thirteen times. |
| **EU DSA** | **preliminary findings 2025-10-24** | Preliminary findings are not a decision: nothing enforceable follows from them, and nothing in them binds a per-account deletion flow. |
| **DMA fines** | **unrelated** | The large EU fines that did land concerned other obligations; reading them as deletion enforcement is a category error. |

**Conclusion: deletion friction is, in practice, largely unregulated.** The only reliable path is the
provider's own flow, walked by a human, with the evidence kept by hand. Nothing in the table above
gives a per-click limit, an enforced grace period, or a deadline you can hold a platform to before
2027-10-15 — and after that date the new statute still has to be read, not assumed (§
[Remaining uncertainty](#remaining-uncertainty)).

## Friction data

- **Schaffner et al., CSCW 2022** (L4): 20 platforms, 490 screens reviewed; **more than a third of
  deletion attempts never completed**. Termination is not a button, it is a process people abandon.
- **CHI '26 measure** (L4): Instagram **13 clicks / 11 screens** against TikTok **5 clicks /
  5 screens** — same class of action, roughly 2.5× the surface.

Read both as design evidence, not as anecdotes: the friction is unevenly distributed on purpose, and a
plan that budgets "just click delete" is off by a large constant.

## What is automatable and what is not

| Job | Automatable | Why |
| :--- | :--- | :--- |
| Import a Google Takeout archive into Immich | **yes** | `immich-go` consumes the archive and its JSON sidecars (dates, albums, descriptions) |
| Pull an iCloud photo library to disk | **yes** | `icloud_photos_downloader` (pyicloud); 2FA makes it interactive by design, not by accident |
| Request a Takeout archive for every service | **partly** | the request is per-service and per-prompt; the *download* and the archive's manifests can be scripted, and the manifests are the inventory |
| Export a WhatsApp chat | **partly** | per-chat export from the app; the end-to-end-encrypted backup format is not a documented offline parse target |
| Inventory **which apps hold a token on an account** | **yes, read-only** | X's archive contains the connected-apps list; Facebook's archive contains an apps-and-websites section. Both are file reads, not API calls |
| Inventory **where the account is somebody's login** | **partly** | grep the mail archive for "sign in with", "welcome to", "verify your email". A search, never a completeness proof — a negative result here is *false clean* territory |
| **Delete an account** | **no** | below |
| Verify a deletion actually happened | **partly** | the attempt to log in and its failure mode is the only proof; keep the confirmation page and email with their dates |

**Why no credible consumer deletion tool exists.** Consumer accounts expose no admin API with a
delete-account scope. The APIs that can offboard a user are *tenant* APIs — Google Workspace Admin
SDK, Data Transfer and Vault need a Workspace tenant and admin authority; Meta's offboarding lives in
Business Manager. A personal account is not a tenant (mechanism). On top of that, deletion demands a
fresh authentication step by design — password plus a second factor that differs per platform — and it
sits behind anti-automation surfaces (device checks, rate limits, "this action was suspended"). So a
"delete all my accounts" service would have exactly two possible designs: a browser bot holding your
credentials (a worse risk than the data), or a broker selling you a request. Neither is a tool you
should run.

## Data-loss traps

Reported traps, with the mechanism that produces them. Tagged as above; `(mechanism)` entries are
consequences, not provider warnings.

| Trap | Cost |
| :--- | :--- |
| **X:** a stale app token resurrects a deactivated account (L4) | the exit "completes", then reverses itself silently |
| **Apple:** Activation Lock cannot be disabled after deletion (L4) | hardware locked to a nonexistent account; recovery needs proof of purchase |
| **WhatsApp:** deleting the account destroys the Drive/iCloud backup (L4) | the history is gone at the exact moment you believed you had exported it |
| **Google idleness:** an account inactive for two years may be deleted (L4) | the Drive holding a WhatsApp backup disappears mid-migration |
| **Gmail address used as a login elsewhere** (mechanism) | the recovery address of every other service dies with it; lockout cascades into the accounts you kept |
| **Takeout archive links expire** (doc) | a half-finished download cannot be resumed on the old link; the exit restarts the wait |
| **Copies outside your account** — shared albums, partner libraries, a photo added to someone else's library (mechanism) | they are copies you cannot recall; deletion is per-account, never per-image |
| **Shared Accounts Center login** (mechanism) | deleting one profile leaves the other profile alive, or drops the login both used |
| **Sole-owned Pages and business assets** (mechanism) | the deletion is blocked, or the assets go with the account |
| **Purchases, subscriptions and AppleCare** (mechanism) | purchase history goes with the account; refunds cannot be processed after deletion |

## Checklist to hand to a human

The ordered, irreversible-last version of all of the above is
[cloud-exit-human-guide.md](cloud-exit-human-guide.md) (Spanish). This page is the *why*; that page is
the *do*.

## References

| Source | Used for | Date |
| :--- | :--- | :--- |
| `odd/tasks/cloud-exit-transport.md` § Log L4 + the T3 brief | the three ordering inversions, grace-period claims, both studies, the legal route | 2026-11-25 |
| Google — "Delete your Google Account" (`myaccount.google.com/deleteaccount`) | Google entry point and gates | read 2026-11-26 (doc) |
| Google Account Help — "Inactive Google Account Policy" | the two-year idleness rule | (doc) |
| Apple — Data & Privacy (`privacy.apple.com`) | Apple deletion entry point and warning | (doc) |
| Meta — Accounts Center (`accountscenter.meta.com`) | Facebook/Instagram deletion path | (doc) |
| WhatsApp FAQ — "How to delete my account" | app-only deletion path | (doc) |
| X Help — "How to deactivate your account" | deactivation window and export path | (doc) |
| Ley 19.628 (Chile), art. 12 and art. 16 | operative cancellation right and habeas data | in force |
| Ley 21.719 (Chile) | postponed data-protection regime | deferred to 2027-10-15 |
| Ley 21.855 | the postponement instrument | Diario Oficial 2026-11-23 |
| FTC Negative Option Rule vacatur | click-to-cancel status | 2025-07-08 |
| European Commission DSA preliminary findings | DSA status | 2025-10-24 |
| Schaffner et al., CSCW 2022 — 20 platforms / 490 screens | completion-rate friction | 2022 |
| CHI '26 — Instagram vs TikTok click/screen measure | measured depth | 2026 |
| [ADR-047](../adr/047-rustfs-s3-buckets-naming-convention.md) | where an exported library belongs locally (`athanor-vault` for irreplaceable personal media) | 2026-08-23 |
| [ADR-082](../adr/082-velero-kopia-backup-plane.md) | rclone is transport, never a backup plane — an export is not a backup | 2026-10-15 |

## Remaining uncertainty

1. **Every UI path and click count drifts.** Only Instagram and TikTok were *measured* (13/11 vs 5/5);
   the rest are qualitative. Re-read the flow before trusting this table, and treat a path that
   changed as expected, not as a broken document.
2. **Grace periods are (†) figures** — 30 days for Meta/Instagram/X, "a few days" for Apple, a
   multi-week residual window for Google — vendor-published and **not re-verified here**. The flow
   prints the real date; write that date down.
3. **The two studies are cited by author/venue and venue/measure only.** Their exact titles were not
   captured in the vendored evidence, and the CHI '26 measure arrived as a pair of counts without its
   methodology. Use them as indicative, not as an auditable source.
4. **Whether Meta's and Instagram's deletion clocks are independent** when Accounts Center shares a
   login is not established anywhere in the collected evidence.
5. **Ley 21.719's actual text was not read** — only its entry-into-force date. Do not infer erasure
   rights from the new statute until it is both read and operative (2027-10-15).
6. **Whether an art. 12 request survives closure of the account** is a legal question, not a technical
   one. This page *assumes* it does not, which is why the request goes out before the deletion.
7. **Completeness of an inventory is unproven by construction.** "No service found that uses this
   Google account as its login" is a search result, not a measurement; it does not survive contact
   with a service whose signup mail you deleted years ago.
