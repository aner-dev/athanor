# Workload conformance plan — Vaultwarden internal web vault (ADR-134 Option A)

- **Feature:** `odd/tasks/vaultwarden-integration.md` (S8/S11, T7/T8)
- **Engine / pinned version:** `docker.io/vaultwarden/server:1.37.5` @ `sha256:4fe17f415f90087377d37c755e0ea3cf189dcc6794e49cdd2a9adbb4937d9e1f`; app-template `5.3.0`; Cilium `1.20.4` (`apps/vaultwarden/base/helm-release.yaml:42-45`)
- **Lane:** `disposable-full` — CNP + Gateway API + Authelia wiring. The GATE ran in the per-branch k3d lane; app-level rows remain `not-run` because the workload was not reconciled there and no live cluster is touched pre-merge.
- **Intake:** deployment intent is recorded in `odd/tasks/vaultwarden-integration.md` S8/S9 and `docs/adr/134-vaultwarden-exposure-options.md` (internal-only, human vault, no public route). No machine credential is in scope; OpenBao remains the machine-material SSOT.
- **Phase:** `post-exec full` — 2026-11-21. Executed rows carry evidence; rows needing a reconciled workload or the owner's browser are `not-run`, never inferred green.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `apps/vaultwarden/base/networking/route-http.yaml`, `cnp.yaml`, `kustomization.yaml` | L2 | 2026-11-21 | Internal host, one `ExternalAuth` filter, gateway-only ingress, post-DNAT pod port `8080`, pinned Authelia `:9091` egress fallback |
| F2 | `apps/authelia/base/networking/reference-grant.yaml` + `docs/conventions/identity-plane-coverage.md` | L2 | 2026-11-21 | Cross-namespace `backendRef` is permitted by one `vaultwarden` grant; one edge row with `one_factor` inherited from the wildcard; no second access-control rule |
| F3 | `docs/adr/134-vaultwarden-exposure-options.md` + `docs/conventions/ui-authentication.md` | L2 | 2026-11-21 | Accepted Option A: fail-closed `403`, route-filter break-glass, 200/302/401/403 matrix, no public route |
| F4 | `/tmp/vw-k3d-validate.log` (in-pod `cilium-dbg preflight validate-cnp`) | L2 | 2026-11-21 | `Validation OK!` for `vaultwarden/vaultwarden-cnp` and `All CCNPs and CNPs valid!`; the full connectivity suite is informational and failed on no-external-egress timeouts |
| F5 | `tests/scripts/test-vaultwarden-static-contract.sh`, `tests/scripts/test-identity-plane-coverage.sh` | L2 | 2026-11-21 | Static contract 16/16; identity coverage `PASS 88 / FAIL 6 baselined / NEW 0 / STALE 0` |
| F6 | `docs/guides/vaultwarden-mobile-integration.md` + headscale peer message `8dfaefc0…` | L2 | 2026-11-21 | Phone node 5 remains offline; control-plane GREEN is not a mobile path; native-client lane is a separate decision |

## 2. Testable surface census

| Surface | Present | Evidence (F#) |
|---|---|---|
| internal HTTPRoute with edge auth filter | present | F1,F2 — `vaultwarden.athanor.local`, one `ExternalAuth` filter, one grant |
| CiliumNetworkPolicy with gateway-only ingress | present | F1,F4 — `vaultwarden/vaultwarden-cnp`, GATE green |
| identity-plane coverage row and 200/302/401/403 matrix | present | F2,F3,F5 — row present, coverage gate green with NEW 0 |
| real application health endpoint for probes | present | F1 — `/alive` on named port `http` → `8080`, verified at the pinned image revision |
| Prometheus `/metrics` endpoint | absent | F1 — no metrics lane authored; absence recorded in `apps/vaultwarden/README.md` |
| reconciled workload in the disposable lane | absent | F4 — only policies were applied for the GATE; no Flux reconcile of the HelmRelease |

## 3. Decoupling check

- Assertions below are application/network *behaviour*, not a repetition of envelope shape: the static script (W1) proves FORMA↔ESO↔route consistency; W2–W6 prove policy validity and reachability; W7–W11 prove the auth matrix; W12–W16 prove break-glass.
- No assertion depends on the live cluster or on a secret value. Native-client and mobile reachability are explicitly out of scope (F6).
- Confirmed: no row assumes the phone is online and no row treats the informational connectivity suite as a gate.

## 4. Assertions

| W# | Business question | Command (exact, from repo root) | Expected | Class | Lane | Fetch | Cannot prove |
|----|-------------------|--------------------------------|----------|-------|------|-------|--------------|
| W1 | Do FORMA, ESO, image pin and route agree statically? | `bash tests/scripts/test-vaultwarden-static-contract.sh` | exit 0, 16 `PASS` lines | api-read | L2-L3 local | F5 | runtime behaviour |
| W2 | Does the workload render and schema-validate? | `kustomize build apps/vaultwarden/production \| kubeconform -strict -ignore-missing-schemas -summary -skip=VMProbe,VMSingle -schema-location=default` | 5 valid, 0 invalid | api-read | L2-L3 local | F1 | reconcile behaviour |
| W3 | Is the identity-plane coverage contract intact? | `bash tests/scripts/test-identity-plane-coverage.sh` | `NEW 0`, `STALE 0`, pre-existing 6 baselined | api-read | L2-L3 local | F2,F5 | live auth decision |
| W4 | Is the new CNP valid in Cilium? | `kubectl -n kube-system exec ds/cilium -- cilium-dbg preflight validate-cnp` | `Validation OK! vaultwarden/vaultwarden-cnp` + `All CCNPs and CNPs valid!` | api-read | disposable-full | F4 | reachability of the Gateway hop |
| W5 | Is the edge auth row consistent with the grant? | `bash scripts/check-adr.sh --base forgejo/main` + `bash scripts/check-odd-plan.sh odd/tasks/vaultwarden-integration.md` | ADR `PASS 7/7`; plan `PASS 1 / FAIL 0` | api-read | L2-L3 local | F3 | route status |
| W6 | Does DNS resolve the internal host? | `dig vaultwarden.athanor.local` against Blocky | `192.168.100.241` | api-read | disposable-full | F1 | TLS trust on the phone |
| W7 | `200` — valid session reaches the backend | browser: log in at `auth.athanor.local`, then `GET https://vaultwarden.athanor.local/` | `200` from Vaultwarden; Authelia allow decision; headers not consumed by the app | human-attest | live | F1,F3 | native-client auth |
| W8 | `302` — anonymous browser redirected | clean client `GET https://vaultwarden.athanor.local/` | `302` to `auth.athanor.local`, never `200`/`5xx` | api-read | live | F3 | mobile path |
| W9 | `401` — app-native auth intact | Service port-forward bypassing the gateway; unauthenticated `GET /api/accounts/revision-date` | `401` from Vaultwarden | api-read | live | F3 | browser edge behaviour |
| W10 | `403` — Authelia down, fail-closed | scale Authelia to 0, repeat W8 | `403`, route `ResolvedRefs=True` | api-read | live | F3 | break-glass success |
| W11 | Grant vs CNP failure signatures | remove grant line, reconcile, inspect route; restore; then remove ext-authz egress lane | no grant → `ResolvedRefs=False / RefNotPermitted`; no lane → `500` with `ResolvedRefs=True` | api-read | disposable-full | F2,F3 | production impact |
| W12 | Ingress peer is `ingress`, not `world` | Hubble verdicts during W7 | allowed from reserved `ingress`; any `world` verdict is recorded, policy not widened | api-read | live | F1,F4 | ClusterIP parity limits in k3d |
| W13 | Baseline DNS/S3 lanes inherited | from a `vaultwarden` pod, resolve cluster DNS and reach RustFS `:9000` only if S3 client is declared | works with no per-workload `:53`/`:9000` rule | api-read | live | F1 | secret material |
| W14 | Break-glass starts with a route-scoped git edit | remove only `filters:` in `route-http.yaml`, signed commit, reconcile test branch | app still served, no gateway-wide bypass | human-attest | live | F3 | no live patch |
| W15 | Native login works during break-glass | log in through Vaultwarden native form (values stay in host plane) | `200` and working session | human-attest | live | F3 | Authelia availability |
| W16 | Revert restores the edge | revert the break-glass commit, reconcile, scale Authelia back | W8's `302` returns; both timings recorded | human-attest | live | F3 | mobile native-client reachability |

W1 also asserts, after the T13 fix, that `DOMAIN` is absent from the env-agnostic
base and that the production overlay sets `https://vaultwarden.athanor.local`,
derived from the single HTTPRoute hostname. This is static origin parity only:
WebAuthn registration and absolute-link generation still need a live browser
gate and are not claimed here.

## 5. Out of scope — what this plan deliberately does not assert

- Mobile/Bitwarden native-client reachability over the tailnet: node 5 is offline (F6).
- A second `access_control` policy, OIDC client, public route or unfiltered API lane.
- Bitwarden-vs-Vaultwarden client compatibility after a future client upgrade.
- Secret values, OpenBao writes, or any production/live mutation before merge.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 5 passed / 0 failed / 11 not-run (2026-11-21: W1-W5 passed; W6-W16 need a reconciled workload, live probes or the owner's browser) |
| Unverifiable surfaces | reconciled workload in the disposable lane; mobile/native-client reachability (node 5 offline) |
| Blocked assertions | W6-W16: no Flux reconcile of this branch, no production live access, owner UI checks outstanding |
| Envelope verdict | `mise run testing:contract` → `INCOMPLETE` (5 probes need a cluster). That is an honest open half, not a PASS |
| Pre-PR phase | `unverifiable` + `INCOMPLETE` = **not a pass**; the PR body must say so instead of claiming green |

The full Cilium connectivity suite failed informationally (27/79) on external-egress timeouts and an absent Hubble Relay; the GATE is the `cilium-dbg preflight validate-cnp` row, which passed.
