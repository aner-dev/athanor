Status: Active
Lane: feat/vaultwarden-browser-extension (worktree ~/workspaces/homelab.feat-vaultwarden-browser-extension)
Base: forgejo/main @ 0b17a0241
Risk: item 3 (contract consumed by clients: ADR-140's "exactly one client / browser-only" decision and the human guide's fill path)

## Specs

S1. User request, verbatim:
> listo parece andar y me está recomendando que añada la extensión de bitwarden así que puedo usar y debería para aprovechar toda la máxima funcionalidad que este deployment puede otorgarme el instalar bitwarden extension y usar vaultwarden as the engine? o no?

S2. Operator's selected option: "Sí, extensión primero" — enable and validate the Bitwarden **browser extension** against this Vaultwarden; desktop/mobile and mobile CA trust stay out of scope.

S3. Upstream evidence: browser extension SSO is two-hop. Extension calls Vaultwarden `/identity/connect/authorize` with `client_id=browser` and `redirect_uri=<DOMAIN>/sso-connector.html`; Vaultwarden redirects to Authelia with its own registered callback `<DOMAIN>/identity/connect/oidc-signin`; after Authelia returns, Vaultwarden redirects back to the stored client `sso_auth.redirect_uri` (`sso-connector.html`) where the extension receives `code/state`. Therefore **no new Authelia redirect URI and no Vaultwarden extension-specific flag are required**. DOMAIN is already pinned to `https://vaultwarden.athanor.local` and supplies both URLs; CORS already allows the domain plus browser-extension schemes without a new setting.

S4. Live read-only probe already measured on this lane: `GET /identity/connect/authorize?client_id=browser&redirect_uri=.../sso-connector.html&response_type=code&scope=api%20offline_access&...` → **307** to `https://auth.athanor.local/api/oidc/authorization?...client_id=vaultwarden...&redirect_uri=https://vaultwarden.athanor.local/identity/connect/oidc-signin...`. Server-side shape proven.

S5. Repo conflict to resolve: ADR-140 `:52,:59` pins exactly one client/one redirect and `:115-116` records native clients as unverified; `docs/guides/vaultwarden-human-guide.md:28-29` says "Do not install or rely on the Bitwarden browser extension" and KeePassXC-Browser is the verified fill path. New ADR-142 must supersede only those statements, keep ADR-134's internal-only exposure and the human-vault/machine-secret boundary, and state that the master password remains mandatory.

S6. Acceptance limit: no browser automation harness exists in this repo and k3d is blocked by host cgroup delegation, so a real extension click-through is operator-attested (human-attest), not agent-proven. Tests may pin the static shape and a live read-only authorize probe; they must not claim the extension itself was exercised.

## Tasks

T1 [S1-S5] ADR-142 superseding ADR-140's native-client-unverified and exact-shape statements; atomic INDEX row and chain; update the Vaultwarden human guide guardrails/steps/checklist to allow the browser extension with SSO while keeping KeePassXC as the human vault and prohibiting bulk import/cutover — worker W1 — pending.
T2 [S3,S4,S6] Durable probes: pin DOMAIN/sso-connector shape in the existing static tests and add a live read-only `browser-sso-307` probe to test-vaultwarden-live-verdicts.sh (no Authelia redirect change to assert) — worker W2 — pending.
T3 [S1-S6] Independent verification, work-unit commits, push, PR — parent — pending.

## Log

L1. 2026-11-23 — user request, verbatim:
listo parece andar y me está recomendando que añada la extensión de bitwarden así que puedo usar y debería para aprovechar toda la máxima funcionalidad que este deployment puede otorgarme el instalar bitwarden extension y usar vaultwarden as the engine? o no?

L2. 2026-11-23 — single-select answer: "Sí, extensión primero" (browser extension only; desktop/mobile out of scope).

L3. 2026-11-23 — gentle-ai-explore mapped upstream Bitwarden/Vaultwarden source and repo pins; evidence in S3/S5. Next free ADR number is 141.

L4. 2026-11-23 — lane opened with `wt switch --create feat/vaultwarden-browser-extension --base forgejo/main` from `0b17a0241`; live `client_id=browser` authorize probe measured 307 to Authelia as recorded in S4.

L5. 2026-11-23 — W1 delivered T1: ADR-142 Proposed, superseding only ADR-140's one-web-redirect client shape and native-client-unverified statement; atomic INDEX row and 140 → 142 chain; ADR-140 status-only flip; human guide now documents the extension install/SSO flow while keeping KeePassXC as human vault, no bulk import/cutover and internal-only exposure. `check-adr.sh --base forgejo/main` PASS 7/7 over 139 ADR files; `git diff --check` clean.

L6. 2026-11-23 — W2 delivered T2: `browser-sso-307` live probe (9 probes total) plus static pins for DOMAIN and exactly one Authelia redirect URI. Parent reconciled three inherited assertions: the stale `edge-anonymous-302` → `ui-anonymous-200` expectation, the duplicate `S1_client_set_delta` expected set after PR #842, and the ADR status pins after W1's supersession. Final: live verdicts PASS=9 FAIL=0, oidc-sso PASS, static-contract PASS, evidence-consistency PASS, `check-adr.sh` PASS 7/7.

L7. 2026-11-23 — independent `gentle-ai-verify` verdict: S1-S6 all met, no blockers. Advisories: (a) the live probe originally matched `redirect_uri` by substring, which could accept `<callback>.attacker.test`; parent changed it to extract the decoded parameter and compare exact equality; (b) ADR-142 is Proposed while ADR-140 is Superseded, accepted by `check-adr.sh` and by S5. Verifier scratch dirs removed. No runtime extension click-through is claimed; that remains operator-attested per S6.

L8. 2026-11-23 — second ADR collision: main merged its own ADR-141 (Miniflux domain profiles) while this lane was open. Branch was still private (no upstream) but was integrated by merge anyway to preserve history; our ADR was renumbered to ADR-142 across file, INDEX row, 140 status, chain row, guide, tests and tracker. `check-adr.sh --base forgejo/main` PASS 7/7 over 140 ADR files / 138 INDEX rows; all targeted tests remain green.

L9. 2026-11-23 — published: pushed `feat/vaultwarden-browser-extension` to `forgejo` and opened PR #854 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/854), state open, mergeable yes, label type:feature. Merge is the operator's decision; real browser click-through stays operator-attested.
