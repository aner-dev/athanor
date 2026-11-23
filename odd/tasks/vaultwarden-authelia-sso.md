Status: Active
Lane: feat/vaultwarden-authelia-sso (worktree ~/workspaces/homelab.feat-vaultwarden-authelia-sso)
Base: forgejo/main @ 0891f0a2a (after PR #837)
Risk: item 2 (auth/OIDC client, secret material and identity policy), item 3 (shared Authelia OIDC stanza and route shape consumed by other apps)

## Specs

S1. User request, verbatim:
> Warden y no me sale nada de Authia. Simplemente me sale el login y me pide mi email. Pongo mi email con el payload que tengo en KeePass y la password me da error. Así que quizás tengo el payload desactualizado. Y claramente hay algo mal, ya que no me sale en HTTPS Bot Warden el sign in with Authia. Debemos fixiar eso, tiene que salir ese mensaje y pop up o button UI en esa UI, ¿no?
>
> https://vaultwarden.athanor.local/#/login
> ahi estoy

S2. Operator's design decision, verbatim:
> deberias responder esta pregunta automaticamente by reading the homelab harness! todo debe ser sign in with authelia! si ya me hice 'sign in with authelia' en https://forgejo.athanor.local, el abrir 'https://vaultwarden.athanor.local' no deberia ni siquiera pedir log in!

S3. Domain constraint (upstream, must be documented honestly): Vaultwarden supports OIDC since 1.35 via `SSO_ENABLED`, `SSO_AUTHORITY`, `SSO_CLIENT_ID`, `SSO_CLIENT_SECRET`, `SSO_SCOPES`, `SSO_PKCE`; the Authelia integration guide pins redirect URI `https://vaultwarden.athanor.local/identity/connect/oidc-signin`. Upstream explicitly states "A master password will still be required and not controlled by the SSO". SSO can replace the email/password authentication step and reuse the Authelia session; it cannot remove the master password that derives the vault decryption key. This is not negotiable by configuration.

S4. Diagnosis evidence (live, 2026-11-23 13:51:04): `POST /identity/connect/token` returns `400` with `Username or password is incorrect. Try again.` for `dev-aner@proton.me`. The earlier 415 was fixed in PR #837; this is now a genuine credential rejection. Anonymous edge GET still returns 302 to Authelia, so a valid browser session explains the absent interstitial.

S5. House precedent: `odd/tasks/miniflux-authelia-sso.md` and PR #835 implement native generic OIDC with an Authelia confidential client, mirrored OpenBao contract entries, `Remote-*` claims policy, egress CNP to the in-cluster issuer on post-DNAT port 8443, issuer CNP consumer, hostAlias/NO_PROXY/SSL_CERT_FILE, and edge ExternalAuth **removed** (ADR-119 is either/or). ADR-134 accepted Option A (edge filter); adding native OIDC supersedes its Decision items 1-2 through a new ADR per ADR-053/055, with an atomic `docs/adr/INDEX.md` update.

S6. Execution guardrails: `contracts/contract.yaml` is not directly writable by an agent; follow `secret-contract-proposal` (/tmp proposal → `contract:apply --dry-run` → human applies → `bao:converge` → `bao:audit`). No secret value may be printed or committed. Keep `SSO_ONLY=false` so the native login remains the recorded break-glass fallback (ADR-119 §native login), while the UI offers the Authelia SSO button. The k3d-local-dev lane validates before any live mutation; live cluster stays post-merge single-writer.

## Tasks

T1 [S1-S5] ADR-135 superseding ADR-134 Option A decision items for native Authelia OIDC; atomic INDEX row; update owner guides and identity-plane coverage row — worker W1 — pending.
T2 [S2,S3,S5,S6] Wire the Authelia OIDC client, mirrored secret contract proposal, Vaultwarden SSO env/ESO, hostAlias/NO_PROXY/CA, issuer CNP consumer, app egress CNP, and remove the edge filter — worker W2 — pending.
T3 [S1-S5] Durable tests pinning client/redirect/scopes/secret refs/env/CNP/filter absence; update existing Vaultwarden wire-shape pins — worker W3 — pending.
T4 [S6] Human-approved secret contract apply + bao:converge + bao:audit — parent, waits on operator gate — blocked.
T5 [S3-S6] k3d-local-dev validation (discovery, SSO button, callback, master-password step, 401 native fallback), then merge-gated live verification — parent — pending.
T6 [S1-S6] Independent verification (item 2/3), work-unit commits, push, PR — parent — pending.

## Log

L1. 2026-11-23 — user request, verbatim:
Warden y no me sale nada de Authia. Simplemente me sale el login y me pide mi email. Pongo mi email con el payload que tengo en KeePass y la password me da error. Así que quizás tengo el payload desactualizado. Y claramente hay algo mal, ya que no me sale en HTTPS Bot Warden el sign in with Authia. Debemos fixiar eso, tiene que salir ese mensaje y pop up o button UI en esa UI, ¿no?

https://vaultwarden.athanor.local/#/login
ahi estoy

L2. 2026-11-23 — a single-select question offered keep-edge / add-OIDC / explain-only; the operator rejected the framing and answered verbatim:
deberias responder esta pregunta automaticamente by reading the homelab harness! todo debe ser sign in with authelia! si ya me hice 'sign in with authelia' en https://forgejo.athanor.local, el abrir 'https://vaultwarden.athanor.local' no deberia ni siquiera pedir log in!

L3. 2026-11-23 — one gentle-ai-explore mapping of the Miniflux OIDC precedent, ADR-119/134, contract procedure and Vaultwarden manifest shape. Evidence: edge filter and native OIDC are mutually exclusive in repo doctrine; Miniflux removed its filter. ADR-134 Decision §55-56 accepts one ExternalAuth filter and would need supersession.

L4. 2026-11-23 — upstream verification: Authelia's Vaultwarden OIDC integration guide (v4.39.28 / Vaultwarden 1.35.0) and Vaultwarden 1.37.4 `.env.template` SSO section. Authelia client needs `require_pkce: true`, `pkce_challenge_method: S256`, redirect `https://vaultwarden.athanor.local/identity/connect/oidc-signin`, scopes `openid offline_access profile email` and `token_endpoint_auth_method: client_secret_basic`. App env needs SSO_ENABLED, SSO_AUTHORITY, SSO_CLIENT_ID, SSO_CLIENT_SECRET, SSO_SCOPES, SSO_PKCE. Upstream states master password remains required.

L5. 2026-11-23 — lane opened with `wt switch --create feat/vaultwarden-authelia-sso --base forgejo/main` from `0891f0a2a`.

L6. 2026-11-23 — T1 delivered by worker W1: ADR-140 Accepted with `Supersedes: ADR-134`, ADR-134 status flipped to `Superseded by ADR-140` (Context/Decision/Consequences untouched), atomic INDEX rows, human guide/owner gates/coverage row updated. Local `check-adr.sh` PASS 6/6 and `--base forgejo/main` PASS 7/7; `git diff --check` clean.

L7. 2026-11-23 — T2 delivered by worker W2: Authelia `vaultwarden` OIDC client appended, Vaultwarden SSO env + ESO + hostAlias/NO_PROXY/CA, edge ExternalAuth filter removed, issuer CNP consumer and app egress on 8443. Structural RED 0/10 → GREEN 19/19; kustomize and helm template exit 0. Parent added `trust.athanor.io/root-ca: "true"` to `apps/vaultwarden/base/namespace.yaml` because the trust-manager mount requires it.

L8. 2026-11-23 — T4 secret gate. The stock broker refuses to amend an existing payload, so the operator explicitly authorized a direct edit: `oidc_client_vaultwarden_secret` was added to `authelia-cookie` (key + property, generator `external:VAULTWARDEN_OIDC_CLIENT_SECRET`). The new `vaultwarden-config` target went through `contract:apply` and the authorized `contract:ceremony` lane; the first attempt stopped at converge with 403 because a session child cannot write (bao-operator §credential table), and the resumed run with `bao:auth -- --root` wrote the material with the value staged only in-process (length 61; never printed). The live ExternalSecrets were applied and force-synced because Flux layer-05 is suspended: `authelia-cookie` and `vaultwarden-config` are Ready and expose the two expected key names. `bash scripts/validate-secrets-contract.sh` → PASS 0 errors; `mise run bao:audit --live` with root → PASS 0 errors, 3 pre-existing adopt-alias warnings. No secret value entered the transcript or git.

L9. 2026-11-23 — T3 delivered by worker W3: new `test-vaultwarden-oidc-sso.sh` (dynamic fork-point byte-equality, 50+ pins), plus OIDC replacements in the static and wire-shape scripts. Its only RED was the stale `vaultwarden` consumer in `apps/authelia/base/networking/reference-grant.yaml`, removed by the parent; all three scripts then exit 0. `test-identity-plane-coverage.sh` PASS 90 / baselined FAIL 6 / NEW 0 / STALE 0.

L10. 2026-11-23 — independent `gentle-ai-verify` ran: structural verdicts PASS for S1/S2, S3, S5 and S6, final HOLD because its probe helper could not set up in the worktree (it ran zero tests) and no runtime proof existed. Advisory findings were fixed by the parent: restored the identity-coverage-row pin, added explicit `Service/authelia-authelia` grant-target assertions in two scripts, removed the now-inert :9091 ext-authz egress lane, and corrected the contract note that still said "under the internal-only Authelia edge". All three targeted scripts exit 0 after the fixes. Scratch dirs left by the verifier were removed.

L11. 2026-11-23 — T5 k3d validation BLOCKED by host prerequisite, not by the change: `mise run k3d:loop` aborts with `/sys/fs/cgroup is not writable (no cgroup delegation for this session)`; `mise run k3d:instant` created the network and then failed to start the k3s node, rolling back completely. Both are host-root operations (cgroup leaf delegation or an ephemeral rootful podman socket) and stay human-executed per AGENTS.md; no retry was attempted. Consequence: no cluster-side proof of the OIDC callback, CNP verdict or Flux reconciliation. Static shape, contract gate and live secret availability are proven; runtime browser sign-in remains an acceptance step for the operator after merge.

L12. 2026-11-23 — ADR number collision: `forgejo/main` merged ADR-139 (Games Leg Retirement) while this lane was open. Branch is pushed/shared (`git rev-parse @{u}` = ca7e36a97), so per `update-strategy.md` rule 4 the base was integrated with a merge, never a rebase. Our ADR was renumbered to ADR-140 (file, INDEX row, supersession chain, ADR-134 status and every guide/test/contract reference); the games ADR-139 rows were left untouched. `check-adr.sh --base forgejo/main` PASS 7/7 over 138 ADR files; all targeted tests remain green after the merge. Merge commit `0b3f74bb3`; base integrity PASS against `32bdcca30`.

L13. 2026-11-23 — repo runners after merge: `mise run testing:contract` probes 7, PASS 2, SKIP 5, FAIL 0, verdict INCOMPLETE (cluster half skipped and blocked by L11). `mise run testing:workload` PASS 8/8, verdict FILLED. No runtime OIDC proof is claimed.

L14. 2026-11-23 — published: branch pushed to `forgejo`, PR #842 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/842) opened with title `feat(vaultwarden): wire native Authelia OIDC SSO [feat/vaultwarden-authelia-sso]`, label type:feature, state open. Merge remains the operator's decision. Acceptance still owed after merge: browser click-through of the SSO button and master password, plus resuming the suspended `layer-05-apps` Kustomization (pre-existing `spec.suspend: true`).
