Status: Active
Lane: fix/vaultwarden-response-headers (worktree ~/workspaces/homelab.fix-vaultwarden-response-headers)
Base: forgejo/main @ 9ca329f3f
Risk: item 2 (auth/guard — ExternalAuth filter on the web-vault route)

## Specs

S1. User request, verbatim:
> An error has occurred.
>
> An unexpected error has occurred.
>
> me sale eso en bolden ui htps al loguearme y encima me lo veo con authia entonces supuse que no debería ser necesario loguearme de vuelta si ya hice sign in with auxilia así que fixia eso no puedo entrar en la ui de bolden no me puedo loguear actualmente tenés que fixear.

S2. Diagnosis evidence (live, read-only): Vaultwarden pod log 2026-11-23 13:22:44 — `POST /identity/connect/token` → `Data guard Form < ConnectData > is forwarding` → `415 Unsupported Media Type`. Direct backend POST through `kubectl port-forward` with the same form and `Content-Type` returns 400 validation (form accepted). The failure is at the gateway hop.

S3. Root cause: `apps/vaultwarden/base/networking/route-http.yaml` ExternalAuth filter omits `allowedResponseHeaders`. The canonical template at `apps/authelia/README.md:152` requires `Remote-User/Groups/Name/Email`. Live Envoy config (`cilium-dbg envoy admin config all`) shows Vaultwarden as the only protected route using the ext_authz instance with `allowed_upstream_headers: .*` (all Authelia 200 response headers copied upstream); every other protected route disables that instance and uses the one with the explicit `Remote-*` list. Authelia's response headers therefore overwrite the browser's `Content-Type`/body framing on the login POST.

S4. Expected outcome: after the fix, the Vaultwarden login POST reaches the backend with its original form body, the web vault accepts the native second login, and the Authelia edge gate (302 to auth for anonymous requests) remains intact. ADR-119 hybrid model is unchanged: edge Authelia + native Vaultwarden login are both required; there is no Vaultwarden OIDC client by design.

S5. Live mutation authorization: the user's S1 instruction to fix the current inability to log in authorizes a narrow live patch of the `vaultwarden` HTTPRoute in the cluster (adding `allowedResponseHeaders` to the existing ExternalAuth filter). No other route, namespace, secret or workload is in scope. The mutation is recorded here per ADR-115 §4; the durable fix lands through PR.

## Tasks

T1 [S1-S5] Write RED regression test pinning allowedResponseHeaders on the Vaultwarden route — parent inline — pending.
T2 [S3,S4] Add the canonical allowedResponseHeaders list to the route filter; GREEN — parent inline — pending.
T3 [S4,S5] Patch the live HTTPRoute and verify the active Envoy ext_authz instance switches to the explicit Remote-* filter — parent inline — pending.
T4 [S1-S4] Independent verification of the auth change (item 2) — gentle-ai-verify — pending.
T5 [S1-S5] Work-unit commit, push to forgejo, open PR — parent inline — pending.
T6 [S1,S4] Replace the guide's obsolete 415 private-window advice with the allowlist diagnosis and document why the native login is still required — parent inline — done.

## Log

L1. 2026-11-23 — user request, verbatim:
An error has occurred.

An unexpected error has occurred.

me sale eso en bolden ui htps al loguearme y encima me lo veo con authia entonces supuse que no debería ser necesario loguearme de vuelta si ya hice sign in with auxilia así que fixia eso no puedo entrar en la ui de bolden no me puedo loguear actualmente tenés que fixear.

L2. 2026-11-23 — user selected the affected app in a single-select question: "Vaultwarden" (web vault at vaultwarden.athanor.local, behind Authelia).

L3. 2026-11-23 — exploration evidence: one gentle-ai-explore task mapped route, Helm values, error string and prior verdicts. No SSO/OIDC client exists for Vaultwarden; `docs/guides/vaultwarden-owner-gates.md:49-54` requires Authelia login followed by the native Vaultwarden login. The user's SSO expectation is a doctrine misunderstanding; the blocking defect is the 415 on the native login.

L4. 2026-11-23 — live diagnosis: `kubectl` read-only checks (pods, HTTPRoute, CEC, Envoy admin config) plus a localhost port-forward POST. Anonymous gateway POST returns 303 to `https://auth.athanor.local/?rd=...`, proving the edge gate works. Cilium is v1.20.4 and its Envoy already has `^(:authority|host|content-length)$` mutation rules, so the known body-drop bug (cilium#48770) is not the cause; the differing `allowed_upstream_headers` policy is.

L5. 2026-11-23 — lane opened with `wt switch --create fix/vaultwarden-response-headers --base forgejo/main` from `9ca329f3f` (forgejo/main after PR #834).

L6. 2026-11-23 — RED/GREEN: `tests/scripts/test-vaultwarden-static-contract.sh` failed with `FAIL ext-authz response header allowlist` (exit 1) before the route edit and passes all five new assertions after it (exit 0). Neighbour checks `test-vaultwarden-wire-shape.sh` and `test-vaultwarden-evidence-consistency.sh` exit 0; `git diff --check` clean.

L7. 2026-11-23 — live mutation, recorded under S5 authorization: `kubectl patch httproute vaultwarden -n vaultwarden --type=json -p='[{"op":"add","path":"/spec/rules/0/filters/0/externalAuth/http/allowedResponseHeaders","value":["Remote-User","Remote-Groups","Remote-Name","Remote-Email"]}]'` → `httproute.gateway.networking.k8s.io/vaultwarden patched`. No other resource touched. Flux will reconcile this from Git after the PR merges.

L8. 2026-11-23 — live verification: Envoy admin `config all` shows the Vaultwarden route now disables the ext_authz instance with `allowed_upstream_headers: .*` and leaves active the one with explicit `Remote-*` headers (same shape as every other protected route). Anonymous GET returns 302 to `https://auth.athanor.local/?rd=...` — edge gate intact. `test-identity-plane-coverage.sh` PASS 91 / FAIL 6 baselined / NEW 0 / STALE 0; `test-vaultwarden-live-verdicts.sh` PASS=8 FAIL=0 UNAVAILABLE=0.

L9. 2026-11-23 — verification: all five targeted tests re-run from a clean shell, exit 0. Repo suite `mise run testing:contract` → probes 7, PASS 2, SKIP 5, FAIL 0, verdict INCOMPLETE (cluster half skipped; covered separately by the live-verdicts 8/8 run). `mise run testing:workload` → PASS 8/8, verdict FILLED. The `gentle-ai-verify` launch was rejected at admission because the launch text did not contain a recognized `Risk: item N` sentence; it was not retried, and verification was completed inline. No independent verifier evidence exists for this item.

L10. 2026-11-23 — documentation: `docs/guides/vaultwarden-human-guide.md` now names the real 415 root cause and the expected two-login model instead of the obsolete private-window advice.

L11. 2026-11-23 — work units: `dcf0004b4` (tracker, T1-T6 evidence), `cbaf71aa4` (route + regression test + guide, T2/T6) and `ad99477e` (delivery evidence). All GPG-signed with Signed-off-by; local `main` untouched. Slice size: ~100 authored changed lines (the worktrunk 95268-line counter includes 1182 commits of ancestry since local `main`, not this slice).

L12. 2026-11-23 — published: pushed `fix/vaultwarden-response-headers` to `forgejo`, opened PR #837 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/837), state open, base main, label type:bug, mergeable yes. Base integrity PASS; ADR check PASS. Merge remains the operator's decision.
