# Add family members to self-hosted Ente Photos — one account per person

**Decision:** every family member gets their own self-hosted account with a compartment-unique credential, and keeps their own recovery key in their own KeePass entry. The admin's job is the registration policy plus CLI quotas — not collecting keys, and not buying a hosted Family plan. This slice onboards the **owner only** (100 GB); family onboarding is deferred by human decision (feature doc L11). This is a static WHAT reference; the executable HOW is `.agents/skills/ente-operator/SKILL.md`.

## Quick path

1. Register the first user; with `internal.admins` empty that account is treated as admin (documented upstream fallback, [users doc](https://help.ente.io/self-hosting/administration/users)).
2. Decide whether registration stays enabled; in this deployment that is the `ENTE_INTERNAL_DISABLE_REGISTRATION` env, not a `museum.yaml` key.
3. Each person signs up via mobile or desktop with a compartment-unique password.
4. Admin uses the CLI only for quotas and account maintenance ([admin CLI](https://ente.com/help/cli/admin)) — the CLI cannot create accounts.
5. Each person stores their own recovery key in their own KeePass entry; verify shared albums.

## Details

| Topic | Rule | Evidence |
| :--- | :--- | :--- |
| First user | Becomes admin when `internal.admins` is empty (fallback) | [Users](https://help.ente.io/self-hosting/administration/users); upstream server/configurations/local.yaml (upstream) |
| Admin list | `internal.admins`; not required for the first slice, so no numeric ID is in git | Feature doc T5; human decision L11 |
| Registration | `ENTE_INTERNAL_DISABLE_REGISTRATION`; open for onboarding, flipped to `true` after signup | `apps/ente/base/helm-release.yaml` |
| Quotas | `--storage`, `--expires`, `--no-limit` | [Admin CLI](https://ente.com/help/cli/admin) |
| Limits | CLI cannot create accounts; paid plans rejected | [Admin CLI](https://ente.com/help/cli/admin), [CLI](https://help.ente.io/self-hosting/administration/cli) |
| Slice scope | Owner only, 100 GB; family identities and their quota matrix deferred | Feature doc L11, T5 |
| House identity | One account per person; unique credential per compartment | `~/sysadmin/docs/conventions/anonymity-threat-model.md` (R1) |

Provider caveats are curated from the cited URLs; upstream wording was not re-fetched, so only the literals shown in code font are treated as verbatim. UI labels not supplied are marked unknown.

## Admin bootstrap and ongoing control

From the official [users doc](https://help.ente.io/self-hosting/administration/users): the first registrant becomes admin; admins are whitelisted in `internal.admins`; registration can be disabled after everyone is in; signup works from web, mobile or desktop. This deployment injects configuration as `ENTE_*` env (Viper's key replacer maps dots and hyphens to underscores) because the image documents `museum.yaml` as a relative path and states no absolute default — a mounted file would be an unverified assumption about the WORKDIR.

The consequence for admin bootstrap: with `internal.admins` empty, the first account created on this server *is* the admin, so the owner signup is also the admin bootstrap. That is why the flip of `ENTE_INTERNAL_DISABLE_REGISTRATION` to `true` matters — until it flips, anyone who can reach the endpoint can create an account and the first one wins the admin role. Do it right after the owner's recovery key is stored.

The [admin CLI](https://ente.com/help/cli/admin) can list and view users, set storage quota with `--storage`, `--expires` and `--no-limit`, disable TOTP, remove passkeys, delete a user, and test email. Paid plans are rejected by that CLI. It **cannot create accounts** ([CLI doc](https://help.ente.io/self-hosting/administration/cli)): account creation happens through the signup surface after registration is enabled.

## Hosted Family plan is not a prerequisite

The hosted Family plan (up to 5 invitees, private libraries, per-member limits, album sharing) is a **paid hosted feature** and is NOT required to self-host. Whether a hosted "Family Settings" UI exists in the self-hosted build is **unknown** — no provider evidence was supplied for it, so do not promise it during onboarding.

## House identity rule (R1)

One account per person, with a compartment-unique credential — R1 of `~/sysadmin/docs/conventions/anonymity-threat-model.md` reads, verbatim: “Unique credential per identity, never reused across compartments”. Each person's recovery key is stored in **that person's own KeePass entry**. The admin does not collect, copy or hold other members' recovery keys; an admin who holds them becomes a single point of key compromise and defeats the per-person separation. No key values are pasted into git, chat or this document.

Same-email caution from [ente-mobile-integration.md](ente-mobile-integration.md): the self-hosted account is separate from any hosted account even when the email matches, so each member needs the password and recovery key created on this server.

## Onboarding checklist

- [ ] Person signs up on this server (mobile or desktop) with a compartment-unique password.
- [ ] Owner signup completed; the OTP comes from pod logs (no SMTP is configured) and is never pasted anywhere.
- [ ] `ENTE_INTERNAL_DISABLE_REGISTRATION` flipped to `true` immediately after the recovery key is stored.
- [ ] Person creates/records their own recovery key in their own KeePass entry; admin holds no copy.
- [ ] Admin sets quota by CLI (`--storage` / `--expires` / `--no-limit`) if a limit is intended; no paid-plan expectation.
- [ ] Person verifies their library is empty/private to them and that one shared album works.
- [ ] Android client configured per [ente-mobile-integration.md](ente-mobile-integration.md); no iOS device in scope. A PC is the **desktop app** on the same endpoint — the browser build is not deployed (ADR-149 amendment).
- [ ] Backup posture understood per [ente-backup-strategy.md](ente-backup-strategy.md) — blobs in `athanor-vault`, DB in `athanor-backups/ente/`.

## Verification steps

1. Admin CLI lists the new user and shows the intended quota; a test email succeeds if that path is enabled.
2. The member signs in on their own device using only their own credential; admin never handles it.
3. A shared album reaches the member; a non-shared album does not appear in their account.
4. Member demonstrates recovery-key access from their own KeePass entry without asking admin.
5. `rg` for credential or recovery-key values in edited files returns nothing — references only, never values.

## Unknowns

- Whether a self-hosted "Family Settings" UI exists.
- Exact current CLI flag spelling beyond the literals above; verify against `--help` in the deployment slice.
- Any per-version behaviour of TOTP/passkey removal beyond the documented capability list.

## Next step

Run the owner signup, then flip registration; the ordered procedure with the exact commands and the gates it touches is in `.agents/skills/ente-operator/SKILL.md`. Do not declare success until the restore gate in [ente-backup-strategy.md](ente-backup-strategy.md) is documented and green.
