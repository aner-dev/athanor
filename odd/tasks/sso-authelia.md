# SSO Authelia — single verification for all homelab UIs

Status: Active. Base: `forgejo/main`. Worktree: `~/workspaces/homelab.feat-sso-authelia`.
Objective: one login covers every homelab UI; arr-wave UIs land SSO-native; break-glass tested.

## Specs

- S1 (ideal): "abrir mi homelab, pasar 1 solo step de 'verification' y tener acceso a TODAS mis UI despues de eso" — "grafana, forgejo, prowlarr, etc etc".
- S2 (fallback): "si authelia esta down, simplemente voy a keepassxc a fetchear 'grafana UI credentials' entry por el payload y listo, y lo mismo con todos los otros payloads. E incluso openbao es otra opcion." → per-app creds stay configured AND reachable without the proxy; revert path tested.
- S3 (model): "OIDC se integra facil si es ROI" → hybrid: OIDC native where the app speaks it (Grafana, Forgejo), forward-auth at the edge for the rest (*arr, qbit); one uniform policy at the proxy, never two systems.
- S4 (mechanism): Cilium 1.20.4 `ExternalAuth` HTTPRoute filter → Authelia `/api/authz/ext-authz` (`implementation: ExtAuthz`, headers Remote-User/Groups/Name/Email). Per route+rule scope — no gateway-level policy object exists in 1.20.
- S5 (failure): fail-closed is spec-mandated, no failOpen knob; break-glass is route-scoped GitOps revert, never gateway-scoped (external gateway is internet-visible via Cloudflare tunnel).
- S6 (sequencing): "quizas es mejor hacerlo ahora que antes del siguiente 70% workload del arr stack" → SSO pilot merges BEFORE arr UIs; arr UI tasks bind to SSO instead of inventing auth. Lanes may run parallel (disjoint surfaces); merge order is what sequences.
- S7 (scope): "es mejor empezar un ODD thorough definitivo de su deployment" → ADR + conventions + skills included (T1, T7), no pilot-only shortcut.

## Delivery

- **Strategy: `single-pr`** for this first slice, decided 2026-11-11 (session start). Reason: the engine, its gateway pattern and its two grants are one behaviour — an identity plane with no route and no grant cannot be exercised at all, and the docs (convention + runbook) are the reviewer's map of it. Measured size of the slice: `git diff --shortstat forgejo/main...HEAD` → 22 files, +1142/-2.
- **Slice 1 (this branch so far):** T1 + T2 + T3 + T5(runbook) + T7(docs). Commits `d6746f13` (ADR-119), `9de16083` (Authelia deployment), `24f74fc9` (gateway pattern), `2f3be792` (docs).
- **Slice 2 (blocked):** T9 runtime proof + the T5 drill, then T4/T6 route protection as one follow-up — **not** merged before the engine answers on a live cluster, because a filter on an unproven engine fails closed on every bound UI.

## Tasks

- [x] T1 — ADR auth architecture (S1,S3,S5,S6): engine choice (Authelia vs alternatives), hybrid model, break-glass design, rollout order. Route: delegated scout → coordinator synthesizes. Checks: ADR lifecycle (053/055), INDEX atomic update. **Done:** `docs/adr/119-identity-plane-authelia-hybrid-sso.md` + INDEX row (renumbered 117→118 in L7 after main took 117 for the media capability-class record); `scripts/check-adr.sh --base forgejo/main` 7/7 PASS.
- [x] T2 — Authelia deployment (S4): chart decision per ADR-113 (vendor chart wins), namespace + labels, config (users store, session secret, storage for sessions), backup lane, resource sizing. Route: delegated writer (2+ files). Checks: kustomize build, kubeconform, k3d apply, backup job fires. **Authoring done:** `apps/authelia/` (9 files) + one-line adoption in `apps/kustomization.yaml`; chart `authelia 0.11.22` (appVersion 4.39.24) via `https://charts.authelia.com`; L1 PASS, L2 `PASS: 87 | FAIL: 0`, L3 `Valid: 571, Invalid: 0, Skipped: 24`. **Runtime checks pending → T9** (blocked: the two contract payloads must be applied by the owner and converged under the authorized root-token unlock, and the k3d apply needs those secrets to boot). `validate-secrets-contract.sh` reports the two expected `unknown-manifest` errors until then.
- [ ] T3 — Gateway wiring pattern (S4,S5): ExternalAuth filter template + ReferenceGrant (mold: linkding), Authelia Namespace CNP (admit reserved:ingress), Envoy egress port lane (9091 NOT allowed today — pick allowed port or extend lane with reason), per-route scope documented. Route: delegated writer. Checks: k3d + Gateway API status (Accepted/Programmed), 200/302/401/403 matrix.
- [ ] T4 — Pilot routes (S1,S6): bind 1–2 low-risk UIs (linkding + prowlarr when landed) to SSO; app-level auth stays as fallback. Route: delegated writer. Checks: single-login session across both UIs; fallback login works with proxy bypassed.
- [~] T5 — Break-glass runbook + test (S2,S5): revert-one-filter drill on a pilot route (time it), emergency access paths (internal gateway LAN, port-forward), KeePassXC/OpenBao entries verified reachable. Route: inline (runbook) + live drill with human. Checks: drill recorded with timings; no gateway-scoped change. **Runbook written:** `docs/guides/sso-break-glass.md` (failure triage, route-scoped revert, users-file repair, out-of-band paths, drill script). **Drill pending:** needs a live cluster and a deployed filter → moves to T9.
- [ ] T6 — Rollout remaining UIs (S1,S3): bind prog wave (~13 existing + arr), OIDC-native apps keep proxy policy uniform. Route: stacked slices per app or small batches. Checks: per-route 200/302 matrix; zero NEW gate failures.
- [x] T7 — Conventions + skills (S7): UI-auth decision recorded (workload-decision-review), SSO operator skill or section, vocabulary terms if coined. Route: inline docs. Checks: rg new terms; skill loads. **Done:** `docs/conventions/ui-authentication.md` (per-route procedure, never-protect table, verification matrix), `docs/guides/README.md` rows, and three `ubiquitous-language.md` entries (`identity-plane`, `protected-route`, `break-glass-revert`). No separate skill created: the procedure is one page and the operator surface is `apps/authelia/README.md`; a skill would restate them. Remaining bit of the original wording — the `workload-decision-review` hook — is folded into T10 below rather than silently dropped.
- [ ] T8 — Gate evidence per task: L2 render + L3 schema green on every slice; check-base-integrity + check-adr where touched; fresh-session review before each merge (house rule).
- [x] T9a — Contract payloads declared (S4): `contract:apply` wrote both entries from the approved proposals. Done.
- [x] T9b — Material landed and proven (S4): six properties live on `k8s/authelia/authelia`; `validate-secrets-contract.sh` PASS (0 errors); `bao:audit --live` 0 errors. Material went outside the lane for the measured reason in L8.
- [ ] T9c — Report the two lane defects to #399/#400 (raw 404 + the duplicate-target refusal).
- [ ] T9d — Runtime proof + drill (S4,S5): k3d apply — pod boots non-root on the Longhorn RWO volume (`fsGroup: 1000`), SQLite initialises, backup RecurringJob fires; then the T5 drill (filter applied → Authelia down → 403 → route-scoped revert → native login works, both timings recorded).
  **Proposal to unblock it** (owner applies; the payload-contract file is harness-blocked for agents; no value below is real — `<generated>`/`<ceremony>` are placeholders). Append to the contract's payload list:

```yaml
    - namespace: authelia
      path: k8s/authelia/authelia
      responsibility: secrets
      target:
        secretName: authelia-secrets
        keys:
          session_secret: session_secret
          storage_encryption_key: storage_encryption_key
          jwt_secret: jwt_secret
          oidc_hmac_secret: oidc_hmac_secret
          oidc_issuer_private_key: oidc_issuer_private_key
      properties:
        - name: session_secret
          generator: random:hex32
          rotationClass: generated
          rotationOwner: converge
        - name: storage_encryption_key
          generator: random:hex32
          rotationClass: generated
          rotationOwner: converge
        - name: jwt_secret
          generator: random:hex32
          rotationClass: generated
          rotationOwner: converge
        - name: oidc_hmac_secret
          generator: random:hex32
          rotationClass: generated
          rotationOwner: converge
        - name: oidc_issuer_private_key
          generator: human-ceremony
          rotationClass: external
          rotationOwner: operator
      consumers:
        - apps/authelia/base/helm-release.yaml
    - namespace: authelia
      path: k8s/authelia/authelia
      responsibility: config
      target:
        secretName: authelia-config
        keys:
          users_database_yml: users_database.yml
      properties:
        - name: users_database_yml
          generator: human-ceremony
          rotationClass: external
          rotationOwner: operator
      consumers:
        - apps/authelia/base/helm-release.yaml
```

  Then: `mise run bao:converge` (creates the record + the four generated properties), supply the two ceremony properties by hand (`openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048` for the OIDC signing key — RSA >= 2048 or the release fails at boot; `authelia crypto hash generate argon2` for each user hash), then `mise run bao:audit --live`. Never through git, never through chat.

- [ ] T10 — Deferred by sequencing (S1,S3,S6): T4 pilots (OIDC clients for Grafana + Forgejo, then the first `ExternalAuth` filter on a read-only UI) and T6 rollout can only land after T9 proves the engine answers on a live cluster — ADR-119 §8 puts route protection after the engine, and shipping a filter first would fail closed on every bound UI. Also carries the `workload-decision-review` hook for UI auth (T7 remainder).

## Log

- L1 (2026-11-11, user verbatim): "es decir, el 'ideal scenario' seria abrir mi homelab, pasar 1 solo step de 'verification' y tener acceso a TODAS mis UI despues de eso. grafana, forgejo, prowlarr, etc etc. Eso seria un MONTON de ahorro en tiempo y cognitive load == + dinero. es correcto esto? dame feedback" → verdict: correct direction; SSO before arr-70% (S6).
- L2 (user verbatim): "si, pero no veo la necesidad de un 'piloto authelia', es mejor empezar un ODD thorough definitivo de su deplyoment en otro worktree, asi que ejecuta todo lo necesario antes de eso" → no pilot-only; gateway check executed as prerequisite (mem obs `sso-authelia-gateway-check`): CAPABLE ×5 — Cilium 1.20.4, ExternalAuth present, Authelia ext-authz documented, fail-closed no-knob, break-glass via GitOps revert, tailnet NOT a fallback (zero nodes enrolled).
- L3: worktree `feat/sso-authelia` created on `forgejo/main@35ff18f0`; this doc is commit #1. Delegation: full coordinator + parallel scouts when a task spans 3+ areas (T1–T4, T6); coordinator writes zero edits before scouts return file:line evidence.
- L4 (session 2026-11-11, execution start): base had moved 39 commits (`35ff18f0` → `6b662566`). Rebased, not merged: branch is private (no upstream configured) and short-lived, per `update-strategy.md` rule 4; patch-id of the task-doc commit identical pre/post (`265ed291`), so the rewrite changed no content. Consequences on the base: **ADR-116 is taken** (`116-never-wav-flac-archive.md`) → this ADR is **117**; `apps/media/` (prowlarr, app-template) is now adopted without a route, and linkding is still unadopted (`apps/kustomization.yaml:31`).
- L5 (pilot correction, S6-compatible): T4 named linkding + prowlarr, but neither has a route on the base — linkding is commented out of `apps/kustomization.yaml` and prowlarr landed inside `apps/media/` with no HTTPRoute. Pilot set revised per ADR-119 Decision §8: OIDC-native (Grafana, Forgejo) then read-only unauthenticated UIs (vmui, vmagent, hubble-ui, flux-operator), which is strictly lower risk than the original pair (no native login is lost) and does not wait on another branch.
- L7 (2026-11-12, contract + material landed): harness brought in by **merge** of `forgejo/main` (`1d0d1437`), not rebase — the branch is pushed, so it is shared and rule 4 forbids rewriting it. That merge surfaced a **number collision**: main took ADR-117 for the media capability-class record, so the identity-plane ADR is now **ADR-119** (file, title, 9 cross-references). `check-adr --base forgejo/main` 7/7.
- L8 (payload written by the broker): `contract:apply` inserted both entries (`+55` lines), so the paste step is gone. The **material** did not go through the lane, and the reason is now measured, not suspected: step `[c]` uses `bao kv patch` only ("patch, never put", to protect sibling properties) and KVv2 PATCH **requires the path to exist** — `bao kv patch -mount=secret k8s/_probe/nonexistent probe=-` → `Code: 404`. A brand-new record therefore can never be created by the lane. Second defect: the lane has **no resume after `[b]`** (`contract:apply` refuses `duplicate target authelia/authelia-secrets`), so a `[c]` failure (here: the OpenBao port-forward was down after a reboot, `connection refused`) leaves the contract written and the material unwritten, with no way back — and reverting the contract is harness-blocked for agents. Third, minor: `--ceremony-map` only accepts properties declared by that proposal, so two proposals need two maps. Reported to the lane owner (#399/#400) with the raw 404.
- L10 (2026-11-12, admission proof on the disposable lane): CI **run 718 → Success** on PR #393 (all 13 jobs), the contract gate included. `mise run k3d:up` succeeded against the **rootful** podman socket (`/run/podman-rootful/podman.sock`, started by the owner with `doas rc-service podman-rootful-k3d start`) — the rootless path fail-fasts at stage 1 because `/sys/fs/cgroup` is not writable (host-root delegation, one-time, human). Cluster `feat-sso-authelia`, Cilium 1.20.4. Against that apiserver: `kubectl apply --dry-run=server` of the chart rendered with the pinned values → **all four objects admitted** (ConfigMap, PVC, Service, Deployment) under the namespace's PSS `restricted` label, which is a real admission verdict, not a static opinion — that closes the "the pod spec may not satisfy restricted" risk. Rendered config confirmed on the wire: `implementation: 'ExtAuthz'`, `address: 'tcp://0.0.0.0:9091/'`, `cookies[0].domain: 'athanor.local'` with `authelia_url: 'https://auth.athanor.local'`, `default_policy: 'deny'` with the bypass rules ahead of the one-factor catch-all.
- L12 (2026-11-12, k3d lane closed): `k3d:validate` ran to the **informational** phase — the `cilium connectivity test` suite — and was still running its `cilium-test-*` namespaces after ~25 min, so it was stopped and the cluster torn down. Captured before the delete, because that is what the teardown rule protects (an unread state is the only thing `k3d cluster delete` destroys): node Ready, **12 pods Running / 0 failing** across `kube-system` (cilium, cilium-envoy, cilium-operator, coredns, local-path-provisioner, metrics-server) and `cilium-test-1`/`-ccnp1`/`-ccnp2`; the GATE (`cilium-dbg preflight validate-cnp`) has no mise pin and its sanctioned fallback — `kubectl apply --dry-run=server` of `apps/authelia/base/networking/cnp.yaml` — was **admitted**; PSS `restricted` admitted all four rendered objects. The connectivity baseline (77/79 on 1.20.3, unverified on 1.20.4 per the skill) stays an open measurement for whoever owns that baseline — it was not a gate for this slice and is not claimed here.

- L11 (scope correction for T9d): the house k3d lane **never bootstraps Flux** ("the ephemeral cluster ships no apps"), so it cannot prove the pod boot, ESO projection, SQLite on Longhorn, or the 200/302/403 ext-authz matrix. Those need the live cluster, which is post-merge single-writer by convention. The k3d lane's honest contribution is schema + CRD + admission + CNP validation, which is what L10 records.

- L9 (verified): record `k8s/authelia/authelia` at `current_version 3` with all six properties (`jwt_secret`, `oidc_hmac_secret`, `oidc_issuer_private_key`, `session_secret`, `storage_encryption_key`, `users_database_yml`). `validate-secrets-contract.sh` → **PASS, 0 errors, 2 warnings**. `mise run bao:audit --live` → **0 errors, 1 warning** (a pre-existing `adopt-alias: api-token→api_token` unrelated to this feature).

- L13 (2026-11-12, second renumber 118→119): merging `forgejo/main@08a11e72` (PRs #416/#417/#418/#419) surfaced another **number collision**: main took ADR-118 for the mise-env `BAO_ADDR` route-default record (#417), so the identity-plane ADR is now **ADR-119** (git mv + 50 reference rewrites + `docs/guides/sso-break-glass.md:3` follow-up; `check-adr.sh --base forgejo/main` 7/7 PASS). Same merge conflicted only in `docs/guides/README.md` (AirVPN row vs SSO break-glass row — kept both). Pre-merge verification re-run: no applied `ExternalAuth` filter, contract audit PASS (2 pre-existing allowlist warnings: linkding, atuin).

- L6 (evidence pack, T1 scouts): 4 read-only scouts, disjoint scopes (UI/auth census; house standards for a new workload + ADR/INDEX procedure; gateway ext-authz mechanics; engine research). Load-bearing findings recorded in ADR-119: no `failOpen` anywhere in the vendored CRD bundle; `required: [backendRef, protocol]`; Envoy world-lane allows only 80/3000/4000/8080/8200/9001/9080 (9091 must be added); exactly one ReferenceGrant (linkding, unadopted) and its route targets `:9090`, which is *not* in that lane — do not copy it as the CNP mold without measuring; `envoyConfig.enabled: false` at `infrastructure/controllers/core/networking/cilium/base/helm-release.yaml:279`; `secrets/contract.yaml` is harness-blocked for agent reads, so secret work lands as a proposal block (`secret-contract-proposal` skill), not a direct edit.
