# Workload conformance plan — Vaultwarden internal web vault (ADR-134 Option A)

- **Feature:** `odd/tasks/vaultwarden-integration.md` (S8/S11, T7/T8)
- **Engine / pinned version:** `docker.io/vaultwarden/server:1.37.5` @ `sha256:4fe17f415f90087377d37c755e0ea3cf189dcc6794e49cdd2a9adbb4937d9e1f`; app-template `5.3.0`; Cilium `1.20.4` (`apps/vaultwarden/base/helm-release.yaml:42-45`)
- **Lane:** `disposable-full` — CNP + Gateway API + Authelia wiring. The GATE ran in the per-branch k3d lane; app-level rows remain `not-run` because the workload was not reconciled there and no live cluster is touched pre-merge.
- **Intake:** deployment intent is recorded in `odd/tasks/vaultwarden-integration.md` S8/S9 and `docs/adr/134-vaultwarden-exposure-options.md` (internal-only, human vault, no public route). No machine credential is in scope; OpenBao remains the machine-material SSOT.
- **Phase:** `post-exec full` — 2026-11-22 (post-merge close-out evidence added after PR #804 merged; original exec 2026-11-21). Executed rows carry evidence; rows needing a wider break-glass drill or the owner's browser stay `not-run`, and W12 is **PASS** on the fresh re-read of the merged policy. Nothing is inferred green. This plan update made no live cluster call.

## 1. Fetch log

| # | Source (URL / path) | Layer | Fetched | What it decided |
|---|---------------------|-------|---------|-----------------|
| F1 | `apps/vaultwarden/base/networking/route-http.yaml`, `cnp.yaml`, `kustomization.yaml` | L2 | 2026-11-21 | Internal host, one `ExternalAuth` filter, gateway-only ingress, post-DNAT pod port `8080`, pinned Authelia `:9091` egress fallback |
| F2 | `apps/authelia/base/networking/reference-grant.yaml` + `docs/conventions/identity-plane-coverage.md` | L2 | 2026-11-21 | Cross-namespace `backendRef` is permitted by one `vaultwarden` grant; one edge row with `one_factor` inherited from the wildcard; no second access-control rule |
| F3 | `docs/adr/134-vaultwarden-exposure-options.md` + `docs/conventions/ui-authentication.md` | L2 | 2026-11-21 | Accepted Option A: fail-closed `403`, route-filter break-glass, 200/302/401/403 matrix, no public route |
| F4 | `/tmp/vw-k3d-validate.log` (in-pod `cilium-dbg preflight validate-cnp`) | L2 | 2026-11-21 | `Validation OK!` for `vaultwarden/vaultwarden-cnp` and `All CCNPs and CNPs valid!`; the full connectivity suite is informational and failed on no-external-egress timeouts |
| F5 | `tests/scripts/test-vaultwarden-static-contract.sh`, `tests/scripts/test-identity-plane-coverage.sh` | L2 | 2026-11-21 | Static contract 16/16; identity coverage `PASS 88 / FAIL 6 baselined / NEW 0 / STALE 0` |
| F6 | `docs/guides/vaultwarden-mobile-integration.md` + headscale peer message `8dfaefc0…` | L2 | 2026-11-21 | Phone node 5 remains offline; control-plane GREEN is not a mobile path; native-client lane is a separate decision |
| F7 | post-merge read-only probe transcript for the merged workload (T3 handoff, 2026-11-22); re-runnable shape in `tests/scripts/test-vaultwarden-live-verdicts.sh` | L3 | 2026-11-22 | ESO Ready=True (`secret synced`); Secret exists by name only; pod Running/Ready; HelmRelease Ready/Released with `app-template@5.3.0`; HTTPRoute Accepted + ResolvedRefs; DNS `192.168.100.241`; anonymous edge `302` code only; in-pod native API `401` (in-pod equivalent replaced the planned port-forward) |
| F8 | bounded 25 s `cilium-dbg monitor --type policy-verdict` on `pod/cilium-d62r8`, three concurrent edge curls, and `cilium-dbg bpf policy get 403` (2026-11-22) | L3 | 2026-11-22 | W8 `Location` = `auth.athanor.local` with the encoded Vaultwarden redirect target; W12 four verdicts to `10.42.0.200:8080` with `remote ID host` / `action allow`, while `reserved:ingress 8080/TCP` has 0 packets |
| F9 | authorized Authelia-down probe with EXIT-trap restore (2026-11-22) | L3 | 2026-11-22 | `deploy/authelia/authelia-authelia` 1→0→1; edge `403` during outage with HTTPRoute `ResolvedRefs=True`; edge `302` after the new pod was Ready |
| F10 | post-merge live re-read (2026-11-22): PR #804 merge commit `480d0b2456790c9a0f60d21959b9abd0a565191a`, all seven Flux Kustomizations at `refs/heads/main@sha1:480d0b245...` Ready=True, `bash tests/scripts/test-vaultwarden-live-verdicts.sh` 8/8 PASS, live HelmRelease values, CNP spec, and fresh `cilium-dbg bpf policy get 2065` on pod `vaultwarden-cd8c9f46f-rc5zx` (`10.42.196.88`) during three concurrent edge curls | L3 | 2026-11-22 | W12 PASS: gateway hop is `reserved:host` on 8080/TCP with 4470 bytes / 50 packets; `reserved:ingress 8080/TCP` inert at 0 packets; inherited `reserved:host ANY` at 0 packets; all three edge curls returned 302; no `world` peer. Live values `DOMAIN=https://vaultwarden.athanor.local`, `IP_HEADER=X-Forwarded-For`, `IP_HEADER_TRUSTED_PROXIES=10.42.61.59/32`; CNP `spec.ingress[0].fromEntities` = `["ingress","host"]` |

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
| W6 | Does DNS resolve the internal host? | `dig +short +tries=1 +time=5 vaultwarden.athanor.local A` against Blocky | `192.168.100.241` (measured 2026-11-22) | api-read | live | F1,F7 | TLS trust on the phone |
| W7 | `200` — valid session reaches the backend | browser: log in at `auth.athanor.local`, then `GET https://vaultwarden.athanor.local/` | `200` from Vaultwarden; Authelia allow decision; headers not consumed by the app | human-attest | live | F1,F3 | native-client auth |
| W8 | `302` — anonymous browser redirected | `curl -skD - -o /dev/null https://vaultwarden.athanor.local/` | `302` + `Location: https://auth.athanor.local/?rd=https%3A%2F%2Fvaultwarden.athanor.local%2F&rm=GET` (measured 2026-11-22); redirect target now verified; never `200`/`5xx` | api-read | live | F3,F7,F8 | mobile path |
| W9 | `401` — app-native auth intact | `kubectl -n vaultwarden exec deploy/vaultwarden -- curl -sS -o /dev/null -w '%{http_code}' --max-time 10 http://127.0.0.1:8080/api/accounts/revision-date` | `401` from Vaultwarden (measured 2026-11-22 via in-pod equivalent; no port-forward created) | api-read | live | F3,F7 | browser edge behaviour |
| W10 | `403` — Authelia down, fail-closed | `kubectl -n authelia scale deploy/authelia-authelia --replicas=0` with an EXIT-trap restore, then repeat W8 | `403`, route `ResolvedRefs=True` (measured 2026-11-22; restored to `302` after Ready) | api-read | live | F3,F9 | wider break-glass drill (W11/W14/W16) |
| W11 | Grant vs CNP failure signatures | remove grant line, reconcile, inspect route; restore; then remove ext-authz egress lane | no grant → `ResolvedRefs=False / RefNotPermitted`; no lane → `500` with `ResolvedRefs=True` | api-read | disposable-full | F2,F3 | production impact |
| W12 | The gateway hop is `reserved:host`, admitted by the merged workload CNP on 8080/TCP, not `world` | `CIL=$(kubectl -n kube-system get pods -l k8s-app=cilium -o name \| head -1); kubectl -n kube-system exec "$CIL" -c cilium-agent -- cilium-dbg bpf policy get 2065` on the new pod during three concurrent edge curls | **PASS** (post-merge re-read 2026-11-22, F10): on `vaultwarden-cd8c9f46f-rc5zx` (`10.42.196.88`, endpoint 2065) `Allow Ingress reserved:host 8080/TCP` shows 4470 bytes / 50 packets; `Allow Ingress reserved:ingress 8080/TCP` is inert at **0 packets**; the old inherited `reserved:host ANY` is also at 0 packets. All three edge curls returned 302. Conclusion: gateway hop is `reserved:host`, admitted by the workload CNP on 8080/TCP; not `world`. The earlier `ingress` expectation was wrong for this cluster; that lane remains loaded but inert | api-read | live | F1,F4,F8,F10 | cluster-wide host baseline; no authenticated session |
| W13 | Baseline DNS/S3 lanes inherited | from a `vaultwarden` pod, resolve cluster DNS and reach RustFS `:9000` only if S3 client is declared | works with no per-workload `:53`/`:9000` rule | api-read | live | F1 | secret material |
| W14 | Break-glass starts with a route-scoped git edit | remove only `filters:` in `route-http.yaml`, signed commit, reconcile test branch | app still served, no gateway-wide bypass | human-attest | live | F3 | no live patch |
| W15 | Native login works during break-glass | log in through Vaultwarden native form (values stay in host plane) | `200` and working session | human-attest | live | F3 | Authelia availability |
| W16 | Revert restores the edge | revert the break-glass commit, reconcile, scale Authelia back | W8's `302` returns; both timings recorded | human-attest | live | F3 | mobile native-client reachability |

W1 also asserts, after the T13 fix, that `DOMAIN` is absent from the env-agnostic
base and that the production overlay sets `https://vaultwarden.athanor.local`,
derived from the single HTTPRoute hostname. This is static origin parity only:
WebAuthn registration and absolute-link generation still need a live browser
gate and are not claimed here.

## 4a. Post-merge measured evidence (2026-11-22)

Source: the read-only post-merge transcript supplied with T3 (F7). This slice
recorded that evidence and added the re-runnable verifier; it did not contact a
cluster. The offline fixture proves the verifier's 0/1/2 exit contract without
any live call.

| Probe | Measured state | Evidence shape | Not proven |
|---|---|---|---|
| W1 static contract | 18/18 `PASS` | `bash tests/scripts/test-vaultwarden-static-contract.sh` (includes the two DOMAIN overlay checks added in PR #797) | runtime behaviour |
| ESO `vaultwarden-admin` | `Ready=True`, message `secret synced` | status condition only | payload value or OpenBao state |
| Secret `vaultwarden-admin` | exists; `kubectl ... -o name` returned `secret/vaultwarden-admin` | name only; no keys or values read | key names, value, rotation |
| Pod labelled `app.kubernetes.io/name=vaultwarden` | `Running` and `Ready=True` | pod status phase + Ready condition | authenticated app session |
| HelmRelease `vaultwarden` | `Ready=True`, released; chart `app-template@5.3.0` | Helm status conditions | chart values at runtime |
| HTTPRoute `vaultwarden` | hostname `vaultwarden.athanor.local`, `Accepted=True`, `ResolvedRefs=True` | route spec + parent status conditions | identity decision or packet path |
| W6 DNS | A `192.168.100.241` | `dig +short` against Blocky | TLS trust on the phone |
| W8 anonymous edge | `302` with `Location: https://auth.athanor.local/?rd=https%3A%2F%2Fvaultwarden.athanor.local%2F&rm=GET` | `curl -skD - -o /dev/null` | mobile path only; redirect target is now proven |
| W9 native API | `401` | in-pod GET `/api/accounts/revision-date` on an existing pod; replaced the planned Service port-forward | browser edge behaviour; no port-forward was created |
| W12 Hubble | **PASS** — gateway hop is `reserved:host` on 8080/TCP (4470 bytes / 50 packets); `reserved:ingress 8080/TCP` lane inert at 0 packets; inherited `reserved:host ANY` 0 packets | fresh `cilium-dbg bpf policy get 2065` on `vaultwarden-cd8c9f46f-rc5zx` (`10.42.196.88`, F10) during three concurrent edge curls, all 302 | cluster-wide host baseline; no authenticated session |
| W10 fail-closed | `403` during outage, `ResolvedRefs=True`, restored to `302` after Ready | scaled `deploy/authelia/authelia-authelia` 1→0→1 with EXIT trap | wider break-glass variants W11/W14/W16 |

The branch fix naming `host` alongside `ingress` on the same 8080/TCP rule
(`apps/vaultwarden/base/networking/cnp.yaml`) merged in PR #804. The fresh
post-merge re-read (F10) closes W12 as PASS: the workload CNP admits the
gateway hop as `reserved:host` on 8080/TCP, while the `ingress` lane is inert
at 0 packets. The earlier `ingress` expectation was wrong for this cluster;
no policy was widened and no `world` peer was observed.

W6 is closed as PASS. W8 is PASS with the redirect target captured. W9 is PASS
through the in-pod equivalent, which replaced the planned port-forward. W10 is
PASS with fail-closed `403` and a verified restore. W12 is PASS on the merged
policy with measured packet counts. W7 and W11/W14/W16 remain not-run;
W13/W15 are owner/scope-dependent. No SKIP is reported as PASS.

## 5. Out of scope — what this plan deliberately does not assert

- Mobile/Bitwarden native-client reachability over the tailnet: node 5 is offline (F6).
- A second `access_control` policy, OIDC client, public route or unfiltered API lane.
- Bitwarden-vs-Vaultwarden client compatibility after a future client upgrade.
- Secret values, OpenBao writes, or any production/live mutation before merge.

## 6. Verdict

| Field | Value |
|---|---|
| Workload verdict | `unverifiable` |
| Assertions | 10 passed / 0 failed / 6 not-run (2026-11-22 post-merge close-out: W1-W6, W8-W10 and W12 passed; W7/W11/W13-W16 remain not-run) |
| Unverifiable surfaces | owner browser 200/WebAuthn (W7/W15); wider break-glass variants and restore drill (W11/W14/W16); mobile/native-client reachability (node 5 offline). W12 is closed PASS by the merged-policy re-read, not an unverifiable surface |
| Blocked assertions | W7/W11/W13-W16: owner/browser and wider break-glass gates outstanding; W6/W8/W9/W10/W12 are closed by read-only or restored probes |
| Envelope verdict | `mise run testing:contract` → `INCOMPLETE` in both vehicles (`live` PASS 3/SKIP 3/SIGNAL 1; `k3d` PASS 4/SKIP 2/SIGNAL 1). One vehicle cannot satisfy the other's probes; no SKIP is reported as PASS |
| Pre-PR phase | `unverifiable` + `INCOMPLETE` = **not a pass**; the post-merge read-only evidence does not replace the pair, and the PR body must say so instead of claiming green |

The full Cilium connectivity suite failed informationally (27/79) on external-egress timeouts and an absent Hubble Relay; the GATE is the `cilium-dbg preflight validate-cnp` row, which passed.
