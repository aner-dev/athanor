# Vaultwarden network/exposure test plan (T7, S8/S11)

Scope: the ADR-134 Option A slice — internal HTTPRoute on
`vaultwarden.athanor.local`, Authelia `ExternalAuth`, cross-namespace
`ReferenceGrant`, gateway-only CNP ingress, pinned identity-plane egress and
the Blocky entry. The wire-up is
`apps/vaultwarden/base/networking/{route-http,cnp,kustomization}.yaml`,
`apps/authelia/base/networking/reference-grant.yaml`,
`infrastructure/controllers/extended/networking/blocky/base/config.yaml` and
the contract row in `docs/conventions/identity-plane-coverage.md`.

**Status: no live check has been run.** No kubectl, no cluster, no Flux
reconcile, no secret value and no phone were touched in this slice. Every check
below that needs a cluster is `PENDING`. The disposable validation lane is the
`k3d-local-dev` house skill (`odd/tasks/vaultwarden-integration.md` T8); none
of these probes may be run against the production cluster pre-merge.

## Static check (no cluster)

| ID | Command | Expected | Result |
|----|---------|----------|--------|
| S1 | `bash tests/scripts/test-identity-plane-coverage.sh` | exit 0, `NEW 0`, `STALE 0`; the row, filter and grant agree | **PASS** in this worktree: `PASS 88 \| FAIL 6 \| baselined 6 \| NEW 0 \| STALE 0` (the 6 are pre-existing baselined failures) |
| S2 | `kustomize build apps/vaultwarden/base/networking` + strict kubeconform | render and schema-validate both authored objects | **PASS** in this worktree: 2 resources, 0 invalid |

S1 was red before the contract row and grant were added (`NEW 2`: `gate
vaultwarden.athanor.local`, `grant vaultwarden`) and green after both landed.
That is the observed RED/GREEN of the coverage contract, not a live auth proof.

## 200 / 302 / 401 / 403 matrix (all live checks PENDING)

The matrix is borrowed from ADR-134 Decision 4 and
`docs/conventions/ui-authentication.md`. A `200` is only a pass when it comes
from the Vaultwarden backend; `5xx` is a broken route, never a protected one.

| ID | Case | Setup and probe | Expected effect | Status |
|----|------|-----------------|-----------------|--------|
| M1 | `200` — valid session | In k3d, log in at `auth.athanor.local`, then `GET https://vaultwarden.athanor.local/` with the session cookie. Read the response body/source and the Authelia ext-authz decision | `200` from Vaultwarden's web vault; Authelia logs an allow for the host. Envoy forwards `Remote-User`/`Remote-Groups`; Vaultwarden has no trusted-sources setting and **does not consume them** — identity is enforced at the edge only | PENDING |
| M2 | `302` — anonymous browser | Clean client with no cookie: `GET https://vaultwarden.athanor.local/` | `302` with `Location: https://auth.athanor.local/?rd=<encoded original url>`; **not** `200` and not `5xx` | PENDING |
| M3 | `401` — app-native auth intact | k3d-only Service port-forward that bypasses the gateway; unauthenticated `GET /api/accounts/revision-date` (or the equivalent revision endpoint of the deployed version) against Vaultwarden itself | `401` from Vaultwarden, proving its own login was not silently replaced by the filter. A session-less request **through the gateway** is expected to answer `302` (M2), not `401`: Bitwarden native clients cannot complete that redirect, and no open API lane exists in this slice | PENDING |
| M4 | `403` — Authelia unreachable | In k3d, scale the Authelia deployment to zero, then repeat M2 | `403` (fail-closed; the CRD has no `failOpen`). Route status stays `ResolvedRefs=True`. This is the accepted Option A dependency, not a regression | PENDING |
| M5 | Grant/CNP diagnosis | Remove the `vaultwarden` line from `allow-externalauth-routes`, reconcile in k3d, inspect route status, then restore it | Without grant: `ResolvedRefs=False / RefNotPermitted` and gateway `500`, **no** Authelia decision log. With grant and no CNP ext-authz lane: same `500` but `ResolvedRefs=True`. This separates the two failure signatures before any blind policy edit | PENDING |
| M6 | Ingress peer | Hubble verdicts for the gateway → Vaultwarden `:80` hop during M1 | Allowed from the reserved `ingress` entity. If the ClusterIP hop evaluates as `world` (cilium#49297), record the verdict and add an evidenced address lane in a separate slice — do not widen `fromEntities` pre-emptively | PENDING |
| M7 | Inherited lanes | From a pod in `vaultwarden` in k3d, confirm DNS resolves via the cluster baseline and (only if the workload slice declares an S3 client) RustFS `:9000` is reachable | DNS and S3 work with **no** per-workload rule in `cnp.yaml`. No :53 lane is authored here (ADR-037); S3 needs both the namespace label and the pod-level `athanor.io/requires-s3` label in the slices that own them | PENDING |
| M8 | DNS name | `dig vaultwarden.athanor.local` against Blocky in k3d | `192.168.100.241` (internal gateway VIP); the wildcard already covers the zone, the explicit entry is the review point | PENDING |

## Route-filter-revert break-glass drill (all live checks PENDING)

General procedure: `docs/guides/sso-break-glass.md` §1. The invariant here is
that recovery is **route-scoped, in git, and reversible**; no gateway-wide
bypass is added, no live object is patched, and no Authelia data is changed.
The drill is not complete if it only measured the `403`.

| ID | Step | Expected | Status |
|----|------|----------|--------|
| D1 | Note the clock; in k3d remove **only** the `filters:` block from `apps/vaultwarden/base/networking/route-http.yaml`; signed commit, push to the test branch, let Flux reconcile | Route still serves the app; no gateway change needed | PENDING |
| D2 | Probe the host anonymously again | `200` from Vaultwarden's own login page, not `302` | PENDING |
| D3 | Log in through Vaultwarden's native form with the app-native credential material (names only; values stay in the host plane and never enter this repo or argv) | `200` and a working session; recovery does not depend on Authelia | PENDING |
| D4 | Revert the break-glass commit, reconcile, scale Authelia back to 1 | M2's `302` returns; route status healthy | PENDING |
| D5 | Record both timings (failure → native login, revert → edge restored) and any step that required a live edit in this file's Log | No live edit should be needed; a nonzero count is a finding, not a pass | PENDING |

## Not proven by this plan

- Mobile/Bitwarden native-client reachability over the tailnet: see
  `docs/guides/vaultwarden-mobile-integration.md`; the phone node is recorded
  offline and those tests are PENDING.
- Two-factor step-up on this host: none is added. The row inherits the single
  `one_factor` wildcard; changing it is a separate identity-plane decision
  outside this surface.
