# RomM headless admin bootstrap + upstream feature request
Branch: `feat/arr-stack-videogames`. Delivery strategy: `ask-on-risk`. Runners: `bash -n <script>`, `shellcheck scripts/*.sh`, `bash scripts/tests/test-romm-bootstrap.sh`, `bash scripts/check-doc-links.sh`. Commit only feature paths.

## Specs

S1 — “Me gustaría que vía API o alguna forma through code o Cline Commands configures todo lo necesario y toda la configuración de ROM.”
Acceptance: a deterministic, idempotent bootstrap script that waits for RomM readiness, asserts the OpenAPI contract, creates the first admin via `POST /api/users` with operator-supplied credentials, and verifies by effect (login works). Credentials come from the existing ESO/OpenBao secret — names and refs only, never values, never printed.

S2 — “Wizard no resuelve nada. Dice que deja crear el admin vía API o inyectando una fila. Y que es exactamente lo que a mí me gustaría.”
Acceptance: the ODD records the exact documented behaviour — the wizard is first-run UI-only; `DISABLE_SETUP_WIZARD=true` skip it and the first admin must be created via API or DB row; the chosen path is API, not DB injection. Decision rationale recorded in Log.

S3 — “Añadirla como step del ODD.”
Acceptance: this is a tracked task with a test-first script, a runbook doc, and an explicit live-verification gate for the unknowns listed in Log (unauthenticated POST on empty DB, CSRF, role literal, login endpoint, idempotency).

S4 — “Deberíamos incluso subir un feature request para decirle a RomM que crea la extensión para poder configurar through a config file.”
Acceptance: a draft upstream feature request stored in the repo (`docs/research/romm-headless-admin-feature-request.md`), based on evidence that no env/config key for initial admin exists and no open issue is filed. The draft is NOT published — publishing needs operator approval.

S5 — Secret and public-repo boundary: the script reads credential NAMES/refs only; no values in code, docs, tests or logs. Follow `docs/guides/homelab-secret-management.md` §6 and ADR-088.

S6 — Non-goal boundary: RomM OIDC wiring remains a separate follow-up (`apps/media/romm/base/README.md:124-126`; `helm-release.yaml:193-196`). This feature does not change the route, the ExternalAuth filter, or the break-glass local login.

## Tasks

- T1 (S1-S3,S5) — DONE. `scripts/romm-bootstrap-admin.sh` + 14-case stub suite: RED 0/19 → GREEN 14/14. Flags: `--url --user-file --email --password-file [--timeout] [--dry-run]`; fail-closed 0/2/3/4/5/6; no credential echo proven by stub-log assertions. Commit: `c60e1fca9`.
- T2 (S1-S2,S5-S6) — DONE. `DISABLE_SETUP_WIZARD: "true"` appears exactly once in the HelmRelease env block; README runbook with credential refs (names only), idempotency, rollback, five live unknowns and unchanged identity-plane boundary. Commit: `c60e1fca9`.
- T3 (S4) — DONE. 128-line DRAFT feature request, `DRAFT — not submitted`, evidence from ODD L2 with URLs; publication requires operator approval. Commit: `c60e1fca9`.
- T4 (S1-S6) — DONE. Parent checks: bootstrap 14/14, doc-links PASS (3 files), `bash -n` OK, shellcheck clean, flag count 1. Live apply explicitly NOT executed. Commit: n/a.
- T5 (S1-S2,S5) — DONE (review-fix slice). First-admin creation now keys off `GET /api/setup/library` instead of `SHOW_SETUP_WIZARD`; OpenAPI validator requires that endpoint; suite 22/22 includes the shipped `DISABLE_SETUP_WIZARD=true` state, wrong-credentials and fail-closed probe cases. README reconciled with `romm-admin` projection and current resource tiers. Commit: c7021b7b.

## Log

L1 (user request, verbatim): “Wizard no resuelve nada. Dice que deja crear el admin vía IPI o inyectando una fila. Y que es exactamente lo que a mí me gustaría. Me gustaría que vía API o alguna forma through code o Cline Commands configures todo lo necesario y toda la configuración de ROM. Así que no es eso data suficiente para crear esa config y añadirla como step del ODD. Y separado de eso, quizá deberíamos incluso subir un feature request para decirle a ROM che crea la extensión para poder configurar through a config file.”

L2 (evidence): RomM docs 5.4.0 — “The wizard collects a username, email, and password. The resulting account is always an Admin, regardless of any env var.” / “To skip the wizard (e.g. when provisioning via automation and you'll create users through the API), set: DISABLE_SETUP_WIZARD=true” / “You'll then need to create the first admin via the API or by injecting a database row at deploy time, because the UI won't offer a setup flow.” Env var page: `ROMM_AUTH_SECRET_KEY` required, `DISABLE_SETUP_WIZARD` default false, OIDC vars — no initial-admin credential key. OpenAPI at `https://demo.romm.app/openapi.json` (3.1.0, version 5.4.0): `POST /api/users` requires `username,email,password,role` with `Role` enum `user|admin`, declared security optional; no first-admin-specific endpoint. Live unknowns: unauthenticated POST on empty DB, CSRF cookie, role literal casing, login endpoint (`/api/login` spec vs `/api/auth/login` docs), idempotency detection (`GET /api/users` needs `users.read`). Upstream: PR #2495 merged (flag intended for OIDC), issue #2346 mentions initial admin not mandatory under OIDC; no open feature request for env/config-file first-admin found (discussions search inconclusive).

L3 (local evidence): ESO `apps/media/romm/base/security/external-secret.yaml:4,11-12,38-52` projects only `auth_secret_key` and `db_password` from `k8s/media/romm`; contract declared at `contracts/contract.yaml:543-556`; Helm consumers `helm-release.yaml:143-147,152-156`; OIDC deferred at `:193-196` and `README.md:124-126`; RomM behind Authelia ExternalAuth (`route-http.yaml:49-73`) with native login as break-glass (`README.md:26`). No existing ODD for RomM auth/setup.

L4 (non-goals): no credential values in repo/log/tests; no DB-row injection; no OIDC wiring; no route/filter change; no live apply against the running RomM; no upstream issue submission without operator approval; no push/PR.

L6 (post-close, 2026-11-20): operator authorized all three follow-ups. (a) Feature request PUBLISHED as https://github.com/rommapp/romm/issues/5714 — `OPEN`, author `aner-dev` (C1a), readback verified, owner matches `rommapp/romm` with no rename redirect; local draft header updated to SUBMITTED. (b) Secret contract proposal staged shape-only at `/tmp/romm-admin-bootstrap.proposal.yaml` and accepted by `contract:apply --dry-run` on the third attempt: first refusal `responsibility 'admin-bootstrap' is outside the vocabulary` → fixed to `admin`; second refusal `property admin_username has no target.keys entry` (jq: array/string) → fixed `target.keys` from list to map; final diff inserts `# --- romm ---` payload with `secretName: romm-admin`, three `human-ceremony` properties and no material. NOT applied: human approves diff and runs apply + converge + ceremony. (c) Five live unknowns were probed read-only with bogus credentials only: Authelia intercepts EVERY RomM API path from the host (`/api/heartbeat` 302, `/openapi.json` 302 then 200 HTML=not JSON, `/api/login` and `/api/auth/login` 303 for JSON and form with bogus creds, `/api/users` 302). Therefore the unknowns are NOT resolvable from the host and remain gated; no admin was created and no real credential was used.

L5 (closure, 2026-11-20): all four tasks landed in signed commit `c60e1fca9`. Parent caught a real runbook/script interface mismatch — T2 documented `--username-file`/`--email-file` while T1 implements `--user-file`/`--email` — and aligned the README to the actual CLI before commit. No live apply: the five unknowns in L2 remain gated, and `DISABLE_SETUP_WIZARD` is authored but not applied. The upstream draft is local only.

L7 (review fix, 2026-11-21): PR #782 review comment 4714 found T1/T2 unreachable as shipped. Evidence: `apps/media/romm/base/helm-release.yaml:165-166` sets `DISABLE_SETUP_WIZARD: "true"`; RomM 5.4.0 and 5.4.1 `upstream:backend/endpoints/heartbeat.py` compute `SHOW_SETUP_WIZARD = len(get_admin_users()) == 0 and not DISABLE_SETUP_WIZARD`, so the flag hides the empty-DB state; the script treated `false` as "admin exists" and exited 5 before `POST /api/users`. The same source shows `GET /api/setup/library` is public only while no admin exists. RED: modified stub to model the shipped flag → 22 passed / 12 failed. GREEN: script probes that endpoint after a failed login and fails closed on 401/403/5xx/network error → 22 passed / 0 failed. New cases: `setup-wizard-false-empty-db-creates`, `admin-exists-wrong-credentials-skips-creation`, `setup-probe-unavailable-fails-closed`. The documented input-probe dump was repaired in `bec0d68c`. No live apply; no credential value was read or printed.
