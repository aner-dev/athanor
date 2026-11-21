# Allow declarative first-admin bootstrap via config/env (headless setup)

SUBMITTED — https://github.com/rommapp/romm/issues/5714 (OPEN, author `aner-dev`, verified by readback 2026-11-20).

Prepared from the evidence recorded in ODD Log L2
(`odd/tasks/romm-headless-bootstrap.md`, T3/S4), covering RomM 5.4.0. The
operator explicitly confirmed repo + title + body before publishing under the
agent credential C1a via `mise run gh:issue:new --publish`.

## Problem

RomM's first-run setup wizard is UI-only. Setting `DISABLE_SETUP_WIZARD=true`
does skip the wizard, but it does not replace it with a declarative equivalent:
after skipping, the documented ways to create the first admin are a post-start
API call or injecting a database row at deploy time. There is no environment
variable or `config.yml` key that supplies the initial admin identity and
credential, so an unattended, GitOps-style deployment cannot complete a clean
install without an imperative out-of-band step.

Declarative operators need a first-boot path that is: reproducible from versioned
configuration, idempotent across restarts, safe with secrets supplied by a file,
and compatible with deployments that use OIDC.

## Evidence (all statements below come from ODD Log L2)

### RomM 5.4.0 documentation — setup wizard page

URL: <https://romm.app/docs/> (documentation root; the deep URL of the wizard
page was not preserved in Log L2 and must be re-captured before publication).

> “The wizard collects a username, email, and password. The resulting account is always an Admin, regardless of any env var.”

> “To skip the wizard (e.g. when provisioning via automation and you'll create users through the API), set: DISABLE_SETUP_WIZARD=true”

> “You'll then need to create the first admin via the API or by injecting a database row at deploy time, because the UI won't offer a setup flow.”

### RomM 5.4.0 documentation — environment variables page

URL: <https://romm.app/docs/> (documentation root; the deep URL of the
environment variables page was not preserved in Log L2 and must be re-captured
before publication).

Recorded content: `ROMM_AUTH_SECRET_KEY` is required, `DISABLE_SETUP_WIZARD`
defaults to false, OIDC variables are documented, and there is **no** initial
admin username / email / password credential key.

### RomM 5.4.0 OpenAPI document

URL: <https://demo.romm.app/openapi.json> (verbatim from Log L2; OpenAPI 3.1.0,
API version 5.4.0).

Recorded shape: `POST /api/users` requires `username`, `email`, `password`, and
`role`; the `Role` enum is `user|admin`; the operation's declared security is
optional; there is no first-admin-specific endpoint. Log L2 also notes live
unknowns that were not resolved from the schema: whether an unauthenticated
POST works on an empty DB, CSRF cookie behaviour, role literal casing, the login
endpoint (`/api/login` in the spec versus `/api/auth/login` in the docs), and
idempotency detection (`GET /api/users` requires `users.read`).

### Upstream PR and issue

- PR #2495 (merged): <https://github.com/rommapp/romm/pull/2495> — introduced the
  wizard-skip flag; Log L2 records that it was intended for OIDC setups.
- Issue #2346: <https://github.com/rommapp/romm/issues/2346> — Log L2 records
  that it mentions the initial admin not being mandatory under OIDC.

The repository slug in those two URLs follows the published RomM image name
(`rommapp/romm`); it is not quoted verbatim in Log L2 and should be confirmed at
publication time.

## Proposal

Add an optional declarative first-admin bootstrap, expressed either as three
environment keys or as an equivalent `config.yml` block:

- `ROMM_INITIAL_ADMIN_USERNAME`
- `ROMM_INITIAL_ADMIN_EMAIL`
- `ROMM_INITIAL_ADMIN_PASSWORD_FILE` — path to a file containing the password;
  no password value is supplied inline in the environment or config.

Semantics:

1. Applies only on a fresh/empty user database at startup.
2. Idempotent: if any admin account already exists, do nothing and leave all
   existing accounts, roles, and credentials untouched. No rotation, no update,
   no duplicate creation.
3. Fail closed on partial configuration: if some but not all of the three keys
   are present, or the password file is missing/unreadable, refuse to start with
   an error that names the missing setting names but never any values.
4. Never log, echo, or include the password value in diagnostics, HTTP traces,
   or error messages.
5. Compatible with OIDC: an operator may use OIDC for human sign-in and still
   use this bootstrap for a local break-glass admin; it must not force local
   password login on users, and it must not change OIDC provisioning behaviour.

## Alternatives considered

1. **POST /api/users after startup.** This is the currently documented escape
   hatch, and it is the path used locally, but it is imperative, requires
   readiness/CSRF/auth handling on an empty DB, and needs an operator-supplied
   credential delivered out of band on every clean install.
2. **Inject a database row at deploy time.** Also documented, but it couples a
   declarative deployment to RomM's internal schema and bypasses application
   validation, making it fragile across upgrades.
3. **OIDC auto-provisioning.** Usable when every administrator has an OIDC
   identity, but Log L2 records that the wizard-skip flag was intended for OIDC
   and that the initial admin is not mandatory under OIDC. It does not cover
   deployments that need a local break-glass admin, and it still leaves the
   clean-install local-admin case unanswered.

## Scope boundaries

This request does not change authentication or authorization semantics, does not
add or alter a public API endpoint, and does not change the `Role` enum or any
existing permission check. It only adds an optional startup-time configuration
surface for creating the first admin when none exists.

## Publication status

No evidence was found that this feature request is already filed; the
discussions search was inconclusive (Log L2). That is an absence of evidence,
not proof of absence, and it must not be restated as proof of novelty upstream.

Blocking condition for publication: explicit operator approval. Until that
approval exists, this document stays a local DRAFT — not submitted. Before
submitting, re-verify the issue/discussion search and replace the two
documentation-root URLs with the exact 5.4.0 wizard and environment-variable
page URLs.
