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

- T1 (S1-S3,S5) — Create `scripts/romm-bootstrap-admin.sh` + `scripts/tests/test-romm-bootstrap.sh` test-first: synthetic HTTP stub reproduces heartbeat, openapi.json version/shape, POST /api/users 201, login verification; fail-closed on missing tool, missing secret refs, unexpected schema, non-empty DB ambiguity, and any credential echo. Runner: `bash scripts/tests/test-romm-bootstrap.sh`. Route: writer in homelab. Commit: pending.
- T2 (S1-S2,S5-S6) — Wire the flag and the runbook: add `DISABLE_SETUP_WIZARD: "true"` to `apps/media/romm/base/helm-release.yaml` env block only when T1 is green; document the new step in `apps/media/romm/base/README.md` with credential refs (names only), the exact command, idempotency, rollback (remove flag → wizard returns on empty DB), and the live unknowns that must be verified before first apply. Route: writer. Commit: pending.
- T3 (S4) — Write `docs/research/romm-headless-admin-feature-request.md`: evidence-backed draft with title, problem, current behaviour quotes, proposed env/config keys (`ROMM_INITIAL_ADMIN_USERNAME/EMAIL/PASSWORD_FILE` or equivalent), idempotency semantics, and links to PR #2495 / issue #2346. Mark status `DRAFT — not submitted`. Route: writer. Commit: pending.
- T4 (S1-S6) — Run scoped checks (`bash -n`, `shellcheck`, focused test, doc-links) and record verdicts; live apply is explicitly NOT executed in this feature. Route: inline parent. Commit: n/a.

## Log

L1 (user request, verbatim): “Wizard no resuelve nada. Dice que deja crear el admin vía IPI o inyectando una fila. Y que es exactamente lo que a mí me gustaría. Me gustaría que vía API o alguna forma through code o Cline Commands configures todo lo necesario y toda la configuración de ROM. Así que no es eso data suficiente para crear esa config y añadirla como step del ODD. Y separado de eso, quizá deberíamos incluso subir un feature request para decirle a ROM che crea la extensión para poder configurar through a config file.”

L2 (evidence): RomM docs 5.4.0 — “The wizard collects a username, email, and password. The resulting account is always an Admin, regardless of any env var.” / “To skip the wizard (e.g. when provisioning via automation and you'll create users through the API), set: DISABLE_SETUP_WIZARD=true” / “You'll then need to create the first admin via the API or by injecting a database row at deploy time, because the UI won't offer a setup flow.” Env var page: `ROMM_AUTH_SECRET_KEY` required, `DISABLE_SETUP_WIZARD` default false, OIDC vars — no initial-admin credential key. OpenAPI at `https://demo.romm.app/openapi.json` (3.1.0, version 5.4.0): `POST /api/users` requires `username,email,password,role` with `Role` enum `user|admin`, declared security optional; no first-admin-specific endpoint. Live unknowns: unauthenticated POST on empty DB, CSRF cookie, role literal casing, login endpoint (`/api/login` spec vs `/api/auth/login` docs), idempotency detection (`GET /api/users` needs `users.read`). Upstream: PR #2495 merged (flag intended for OIDC), issue #2346 mentions initial admin not mandatory under OIDC; no open feature request for env/config-file first-admin found (discussions search inconclusive).

L3 (local evidence): ESO `apps/media/romm/base/security/external-secret.yaml:4,11-12,38-52` projects only `auth_secret_key` and `db_password` from `k8s/media/romm`; contract declared at `contracts/contract.yaml:543-556`; Helm consumers `helm-release.yaml:143-147,152-156`; OIDC deferred at `:193-196` and `README.md:124-126`; RomM behind Authelia ExternalAuth (`route-http.yaml:49-73`) with native login as break-glass (`README.md:26`). No existing ODD for RomM auth/setup.

L4 (non-goals): no credential values in repo/log/tests; no DB-row injection; no OIDC wiring; no route/filter change; no live apply against the running RomM; no upstream issue submission without operator approval; no push/PR.
