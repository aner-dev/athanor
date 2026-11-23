# Fix: Miniflux Authelia SSO and admin bootstrap

Status: Ready for merge. Base forgejo/main e01c4ed58547d05425bab77459444b41bd06580c (refreshed by merge 45c141cd).
Branch/worktree: fix/miniflux-authelia-sso @ /home/aner/workspaces/homelab.fix-miniflux-authelia-sso.
Risk: item 2 (SSO credential flow and OpenBao payload), item 3 (shared Authelia OIDC stanza already serves Grafana and Forgejo).

## Specs

S1. "https://miniflux.athanor.local/ Sign in with authentic en esrl me redirige a la página de login de mini flux. Es decir, no tiene sentido. Se supone que me estoy logueando con autelia para no tener que loguearme en mini flux. Y encima el password que pongo me dice incorrecto y no me loguea. Así que hay que actualizar el payload y o dame el bao command para agarrar el payload, ponerlo en un tmp file y yo lo copio. Y bueno, fixié, ya que tendría que signearme dentro de mini flux, simplemente logueándome con autelia. O quizá el username y password no está creado. El admin user. Lee el contexto de config as code. Or through API context del home lab. Ya que tenés que aplicar y ejecutar eso en mini flux, testearlo y asegurarte de que está óptimamente implementado."

S2. "Sign in with authentic en esrl me redirige a la página de login de mini flux. Es decir, no tiene sentido. Se supone que me estoy logueando con autelia para no tener que loguearme en mini flux."

S3. "Y encima el password que pongo me dice incorrecto y no me loguea."

S4. "hay que actualizar el payload y o dame el bao command para agarrar el payload, ponerlo en un tmp file y yo lo copio."

S5. "fixié, ya que tendría que signearme dentro de mini flux, simplemente logueándome con autelia."

S6. "O quizá el username y password no está creado. El admin user."

S7. "Lee el contexto de config as code. Or through API context del home lab. Ya que tenés que aplicar y ejecutar eso en mini flux, testearlo y asegurarte de que está óptimamente implementado."

## Tasks

T1 [x] S1-S3, S6 — Confirm live root causes by reading manifests, route, pod env, logs and API behavior; parent inline; commit: doc-only evidence below.
T2 [x] S4 — Broker contract changes for the two mirrored OIDC client-secret properties and stage the secret ceremony; parent inline + contract broker; commit: ee3a7385.
T3 [x] S2, S5 — Add the Miniflux OIDC client and groups claim to Authelia without disturbing Grafana/Forgejo; parent inline; commit: ee3a7385.
T4 [x] S2, S5 — Wire Miniflux native OIDC env, in-cluster issuer host alias, CA trust, CNP egress and remove the duplicate edge ExternalAuth filter; parent inline; commit: ee3a7385.
T5 [x] S3, S4, S6 — Rotate the admin password payload and reset the existing Miniflux admin through the supported CLI/API path; parent inline; commit: ee3a7385.
T6 [x] S2-S7 — Apply on the live cluster, verify discovery/token endpoints, admin login, SSO redirect and no regressions; parent inline; commit: ee3a7385.
T7 [x] S7 — Run gates, independent verifier, docs updates and commit the reviewed slices; parent inline + gentle-ai-verify; commit: fabe7785.
T8 [x] S2 — Bypass the feed proxy for the in-cluster OIDC issuer on discovery and token legs; parent inline; commit: 6dee8580.
T9 [x] S2-S7 — Execute the native-oidc-consumer skill, document the learning, and refresh the shared branch by merging forgejo/main; parent inline + fresh review; commit: b6d05a4c, merge: 45c141cd.

## Log

L1 (user, verbatim): "https://miniflux.athanor.local/ Sign in with authentic en esrl me redirige a la página de login de mini flux. Es decir, no tiene sentido. Se supone que me estoy logueando con autelia para no tener que loguearme en mini flux. Y encima el password que pongo me dice incorrecto y no me loguea. Así que hay que actualizar el payload y o dame el bao command para agarrar el payload, ponerlo en un tmp file y yo lo copio. Y bueno, fixié, ya que tendría que signearme dentro de mini flux, simplemente logueándome con autelia. O quizá el username y password no está creado. El admin user. Lee el contexto de config as code. Or through API context del home lab. Ya que tenés que aplicar y ejecutar eso en mini flux, testearlo y asegurarte de que está óptimamente implementado."

L2 (diagnosis evidence, 2026-11-23):
- Live `HTTPRoute/miniflux` has only an `ExternalAuth` filter to `authelia-authelia:9091` (`/api/authz/ext-authz/`). No `OAUTH2_*` env exists in the live Deployment. Authelia validates the HTTP request but creates no Miniflux session, so Miniflux correctly renders its own login. High confidence for S2.
- Live Miniflux Deployment has `CREATE_ADMIN=1`, `ADMIN_USERNAME`/`ADMIN_PASSWORD` from `miniflux-admin`, and `RUN_MIGRATIONS=1`. Logs: `Skipping admin user creation because it already exists username=admin`. The admin user is not missing. High confidence against S6's hypothesis.
- Live `ExternalSecret/miniflux-admin` reads `k8s/miniflux/miniflux.admin_username` and `.admin_password`. The OpenBao record contains exactly those two properties. SHA-256 prefixes for record field and pod env matched for both fields (no values printed): password `85a296c04500c659`, username `8c6976e5b5410415`. Sync is healthy.
- A direct API probe through a temporary port-forward with the payload password returned `HTTP 401 token_present=False error=access unauthorized` from `POST /v1/login`. The stored Miniflux password therefore diverged from the payload after first boot; `CREATE_ADMIN` is one-shot. High confidence for S3.
- The live Authelia OIDC provider has only `grafana` and `forgejo` clients; no Miniflux client or OIDC secret exists. The in-cluster TLS issuer bridge is live at `10.43.250.10` and already used by Forgejo/ABS.
- `kustomization/layer-05-apps` reports applied revision `refs/heads/main@sha1:5cebb8dbeaf32a1e3da7c556437b595b83cb1902`; principal `main` is dirty with unrelated work and is never written by this lane.

L3 (decisions):
- Use native Miniflux generic OIDC with Authelia (ADR-119: one identity engine, one login). Keep local auth enabled as break-glass; remove the redundant edge ExternalAuth filter so there is one identity check per request.
- Add a dedicated Authelia client `miniflux` with redirect URI `https://miniflux.athanor.local/oauth2/oidc/callback`, a dedicated generated secret mirrored into `k8s/authelia/authelia` and `k8s/miniflux/miniflux`, `one_factor`, implicit consent, no PKCE requirement (Miniflux's generic OIDC client uses client_secret_basic).
- Serve the server-side OIDC legs through the existing in-cluster issuer: `hostAliases` to `10.43.250.10`, trust-manager CA mount + `SSL_CERT_FILE`, and a narrow CNP egress lane. Browser traffic is unchanged.
- Request the `groups` scope, add `groups: [admins]` to the Authelia user's OpenBao payload, and set Miniflux `OAUTH2_ADMIN_GROUP=admins` + `OAUTH2_GROUP_CLAIM=groups`, so the Authelia identity is created as an admin at first OIDC login. This avoids direct DB mutation.
- Rotate the existing `admin_password` payload and reset the already-existing Miniflux admin through the supported CLI with a pseudo-terminal, then verify by `POST /v1/login`. Print no values.
- Give the human an explicit `bao` command that writes only the requested payload to a temp file for copying; the agent never prints secret material.

L4 (implementation evidence, 2026-11-23):
- Two disjoint workers wrote the Authelia and Miniflux manifest halves. Their RED/GREEN structural assertions passed (14/14 and 46/46); `kustomize build apps/miniflux/base` exited 0. A parallel check confirmed all pre-existing OIDC clients and ESO entries were preserved byte-for-byte.
- The base branch lacks `--amend` in its bundled broker, so the reviewed amend-mode broker from `refine/contract-amend` was invoked with an explicit `--contract` path. Dry-runs showed only the two new properties; both were applied and `bash scripts/validate-secrets-contract.sh` ended `PASS` (67 converge, 51 audit, 32 live-audit checks).
- `bao:converge` added exactly two properties (`added=2`, `preserved=76`), one per record, sourced from one `MINIFLUX_OIDC_CLIENT_SECRET` env value. Their SHA-256 prefixes matched (`341cce4bb5a09664`); no value was printed. The rotated admin payload and staged reset file matched (`8e88d0f876f9c75c`). The Authelia users payload now carries `admins` (shape only; no hash printed).
- Live apply: Authelia HR/ESO and Miniflux kustomization applied, both ESOs forced to sync, both deployments rolled out cleanly. Projected key lists contain `oidc_client_miniflux_secret` and `oidc_client_secret` respectively. `HTTPRoute/miniflux` now has `filters: []`.
- First live OIDC probe failed. Cilium drop monitor showed `Policy denied` to `authelia-in-cluster-issuer:8443`. Two concrete corrections: the app CNP lane must name targetPort 8443, and the issuer CNP needs `miniflux` as an explicit consumer in namespace `miniflux`. After both, discovery from inside the Miniflux pod returned `issuer=https://auth.athanor.local`, the token/userinfo endpoints, and `scopes_supported` including `groups`.
- Authelia authorization endpoint with `client_id=miniflux`, the exact callback and a long `state` returns 302 to the Authelia portal, proving client registration and redirect-URI acceptance. Miniflux root now renders `Sign in with Authelia` with `href=/oauth2/oidc/redirect`.
- Admin password was reset through the supported CLI (`Password changed!`). `GET /v1/me` with OpenBao Basic credentials returns 200, `username=admin`, `is_admin=true`. The first two verification attempts were wrong API contracts (`/v1/login` with JSON body, then the same path with Basic auth), not product failures.
- Local gates: `kustomize build apps/miniflux/base` PASS, Authelia YAML parse PASS, contract gate PASS, `git diff --check` PASS.

L5 (remaining human-only proof): the full browser click-through with the real Authelia credentials is not runnable by the agent. Expected observation after the click: Authelia portal → redirect to `https://miniflux.athanor.local/oauth2/oidc/callback` → authenticated Miniflux session, with the Authelia identity mapped to admin by the `groups` claim.

L6 (verification and slice boundary, 2026-11-23):
- Implementation slice: `ee3a738568ae4688d225b61633e2bed60f79c686` — `fix(identity): wire Miniflux native Authelia OIDC` (signed, 11 files, 220 insertions / 39 deletions). It holds T1-T6 and the live evidence above.
- Independent `gentle-ai-verify` verdict: PASS for committed configuration and git hygiene, no blockers. It reproduced the contract gate (150 checks), `kustomize build` (484 lines), 78 static assertions and a durable 34-assertion probe; existing OIDC clients, ESO entries and admin properties are byte/canonical-equal to base.
- Durable probe landed as `tests/scripts/test-miniflux-authelia-sso.sh`; `BASE=5cebb8d… tests/scripts/test-miniflux-authelia-sso.sh` exited 0 with `PASS`.
- `bash scripts/check-base-integrity.sh --base forgejo/main --all` PASS: HEAD descends from 5cebb8dbe, 0 tree drift, 1 ahead / 0 behind.
- Closing slice: test + evidence only, no new behavior. Live click-through remains the one human-only acceptance step (L5).

L7 (fix round after human UI report, 2026-11-23):
- The human reported that `Sign in with Authelia` did not redirect and local login also failed. Reproduced with `GET /oauth2/oidc/redirect` → `302 /` and logs showing `Failed to initialize OIDC provider ... context canceled` / `Service Unavailable`.
- Root cause: Miniflux's `HTTP_PROXY`/`HTTPS_PROXY` point at `miniflux-gost` for feeds; Go's proxy selection also captured the server-side OIDC discovery and token legs. Earlier in-pod proof used `wget` with proxies unset, so it did not exercise the app's real path.
- The local login failure was a different, expected cause: logs showed `Incorrect username or password ... username=authelia`; the Miniflux local user is `admin`, not the Authelia account name. The rotated admin credential itself was already proven by `GET /v1/me` → 200, `is_admin=true`.
- Fix: add `NO_PROXY`/`no_proxy` for `auth.athanor.local`, `10.43.250.10`, `localhost`, `127.0.0.1` to the app container, preserving the feed proxy. Extended the durable probe with both assertions.
- Post-fix live proof: HR generation 10 reached Ready, fresh pod logs show no OIDC init errors, `GET /oauth2/oidc/redirect` returns a 302 with PKCE S256 to the Authelia authorization endpoint, that authorization URL returns 302 to the Authelia portal, and `GET /v1/me` with the rotated payload returns 200 with `is_admin=true`.

L8 (human acceptance and durable learning): the human confirmed the UI login works after `Sign in with Authelia` and sees the authenticated Miniflux unread view. Recorded the distilled lesson in `docs/til/2026-11-23-miniflux-oidc-proxy-and-cnp-dnat.md`, indexed in `docs/til/README.md`, and added native-consumer checks to `docs/conventions/oidc-authelia.md` and `docs/conventions/in-cluster-client-endpoints.md`. The TIL is the candidate input for a future harness extension or Gentle skill around native-OIDC consumers; no new skill was invented in this slice.

L9 (skill execution, 2026-11-23): the human authorized executing the harness extension. Created `.agents/skills/native-oidc-consumer/SKILL.md` with the five-check runtime contract from L8 and linked it from the TIL. No `AGENTS.md` or `catalog.yaml` registration was changed: house skills land as `.agents/skills/<name>/SKILL.md`, and the catalog files belong to the Flux OCI Catalog (see docs/guides/arr-stack-standards.md §52).

L10 (fresh review correction, 2026-11-23): a fresh `gentle-ai-verify` review returned NO-GO for two fixable reasons: the required PR GATE was red because the shared branch was 20 commits behind `forgejo/main` (the failing Jellyfin ConfigMap quote was already fixed on main), and tracker/PR metadata still described the pre-skill state. Per `docs/conventions/update-strategy.md` rule 4, the pushed branch is shared → merge only, never rebase. `git rev-parse @{u}` proved the remote ref; `git merge --no-ff -S --signoff forgejo/main` produced signed merge `45c141cd`, leaving 0 behind / 7 ahead. This entry, T9, the refreshed base header and the corrected PR body close that finding. The reviewer also flagged the TIL phrase "checklist below"; corrected to "above".

L11 (identity-plane gate correction, 2026-11-23): the post-correction re-review returned NO-GO for a new in-scope failure: `docs/conventions/identity-plane-coverage.md` still classified `miniflux.athanor.local` as `edge`, while the route dropped its `ExternalAuth` filter. The identity-plane coverage gate reported `NEW 1` against the base. Changed the census row to `oidc | n/a | n/a (oidc)` and added `S2_census_class` plus the identity-coverage gate to `tests/scripts/test-miniflux-authelia-sso.sh`. This is the last review finding; no unrelated baseline failure remains in the branch diff.
