# ODD: headplane-ns-converge — converge headplane consumer to the secret payload contract

**Objective:** unblock PR #202's payload-contract GATE by converging the headplane
secret consumer to the contracted end-state (namespace `headplane`, secretName
`headplane-cookie`, mount-relative key), with a Vault-backed dedicated API key
delivered by ESO. Repo-native vehicles only.

**Branch:** `fix/headplane-ns-converge`, base `forgejo/main@71f1cda6`. Route:
delegated-direct (gentle-ai-worker, one manifests unit). **TDD:** disabled
(manifests/shell/docs; verify by effect). **Delivery:** `ask-on-risk`.
**Risk:** item 3 (shared CNP lane `headscale-cnp:1c` + secret rename consumed by
headplane) — full offline gates + live checkpoint before merge, no independent
verifier (RDD off, change is YAML-only, differential render proves it).

## Specs

- **S1 (goal is optimal, no patches).** User verbatim: "cual es lo mas optimo? no
  quiero romper estandares. Podemos hacer una implementacion optima y seguir los
  estandares del repo? no quiero 'workarounds/parches rapidos'" — full-contrato
  end-state via ESO+Vault per ADR-088 §11 (bao-operator skill). No allowlist
  interim, no reflector, no new dependencies.
- **S2 (scope).** User verbatim: "Full contrato: migrar a ns headplane" —
  ExternalSecret + headplane workload move to namespace `headplane`; secretName
  `headplane-cookie`; remoteRef.key mount-relative `k8s/headplane/headplane`
  (fixes the live key-form error). Absorbs the uncommitted worktree edit on
  `apps/headplane/base/external-secret.yaml` (same direction, incomplete).
- **S3 (api-key vehicle).** Dedicated headscale API key minted once via CLI
  (long-lived, no rotation fight — unlike pre-auth keys per S4 of
  headscale-access). Stored at Vault path `k8s/headplane/headplane` as an
  `external:` property `api_key` (contract entry extended additively per
  bao-operator §11 + rotation decision tree); delivered by ESO ExternalSecret in
  ns `headplane`. Rationale: `headscale-sample-api-key` is minted by the
  headscale operator in `headscale-system` (`headscale-server.yaml:79`) and
  Secrets cannot mount cross-namespace.
- **S4 (non-goals).** No changes to headscale server/operator; no ADR edits
  (history immutable — ADR-078 stays, README + this doc record the rename); no
  live writes by the worker (mint/converge/reconcile = T3 operator checkpoint).

## Tasks

- [ ] **T1 — S2 — worker** — Namespace move (manifests only): new
  `apps/headplane/base/namespace.yaml` (house labels per headscale-system mold,
  minus the external-gateway label — internal-gateway selects from All, verify
  in repo); kustomization `namespace:` pin → `headplane`; HelmRelease metadata
  ns + `targetNamespace` → `headplane`; route-http ns → `headplane` (backendRef
  stays same-ns); headplane-cnp ns → `headplane` (egress lane to headscale keeps
  its cross-ns pin); headscale-cnp lane 1c endpoint ns → `headplane`; configmap
  ns via pin; cookie persistence secretName → `headplane-cookie`; api-key
  persistence → ESO secret `headplane-cookie`?? NO — separate key `api_key`
  from the same ExternalSecret (see T2); README namespace/name updates.
  Checks: `kustomize build` base+production; kubeconform 0 invalid; render diff
  pre/post (only ns/name/key changes); `validate-kustomize.sh` +
  `validate-kubeconform.sh` green; `check-base-integrity.sh` PASS.
- [ ] **T2 — S3 — worker (repo part only)** — `secrets/contract.yaml` additive
  `api_key` property (`external` kind) on path `k8s/headplane/headplane` +
  ExternalSecret `data` entry for `api_key`; document the mint+converge ceremony
  in L5. If the harness blocks the contract.yaml edit, return the exact proposed
  diff as a gap — do NOT bypass via shell. No `bao`, no `kubectl`, no converge
  (explicit-auth live ops, T3). Checks: yaml validity; audit-shape reasoning
  (live `bao:audit` deferred to T3).
- [ ] **T3 — S1/S3/S4 — operator checkpoint (parent + user, NOT worker)** —
  mint key (`headscale apikeys create`), export env, `mise run bao:converge`,
  `mise run bao:audit --live` clean for headplane scope, Flux reconcile watch,
  live ESO sync + console health proof, old-ns remnants removed (helm storage
  secret + PVC in `headscale-system`, verify gone). Then push + PR (user
  decision per repo policy).

## Log

- L1 — Scope verbatim (2026-10-29): "Full contrato: migrar a ns headplane" +
  vehicle: "nose, cual es lo mas optimo? no quiero romper estandares. Podemos
  hacer una implementacion optima y seguir los estandares del repo? no quiero
  'workarounds/parches rapidos'".
- L2 — Gate evidence: payload-contract GATE red on PR #202 (docs-only) with 3
  pre-existing headplane errors (`naming-vocabulary`, `unknown-manifest`,
  `key-form` on `headscale-system/headplane-cookie-secret`), reproduced on clean
  `main@71f1cda6` via throwaway-worktree audit (3 errors, 4 warnings).
- L3 — API-key finding: operator-minted `headscale-sample-api-key` lives in
  `headscale-system`; cross-ns mount impossible → S3 dedicated Vault-backed key,
  not a copy mechanism (no precedent, no new dependency).
- L4 — Route/size note (2026-10-29): delegated-direct for the manifests unit (2 areas:
  headplane app + headscale CNP lane); TDD disabled with source = this doc;
  worker runs offline only; live ceremony stays a named checkpoint.
- L5 — Mint+converge ceremony (T3 operator checkpoint, NOT run by the worker):
  1. mint: `headscale apikeys create` (long-lived dedicated key for headplane);
  2. export: `HEADPLANE_API_KEY=<fresh key>` in the operator shell;
  3. converge: `mise run bao:converge -- --rotate-external --rotate
  k8s/headplane/headplane.api_key` (T2 contract entry declares
  `generator: external:HEADPLANE_API_KEY`, `rotationClass: external`,
  `rotationOwner: headscale`; the `--rotate-external` flag is the enforced
  provider-first acknowledgement per contract §9);
  4. audit: `mise run bao:audit --live` clean for the headplane scope;
  5. Flux reconcile watch, live ESO sync + console health proof, old-ns remnants
  removed (helm storage Secret + PVC in `headscale-system`, verify gone).
- L8 — PR #206 open (2026-10-29):
  https://forgejo.athanor.local/forgejo_admin/athanor/pulls/206 — base
  `main`, head `fix/headplane-ns-converge`, No Conflicts, body via
  `--description-file`. Merge left to the user (repo policy); post-merge
  reconcile lane (Flux watch, ESO sync, console, remnants) runs after it,
  then PR #202 rebase unblocks its gate.
- L7 — T3 Vault lane CLOSED (2026-10-29, operator-run): contract `api_key`
  entry + allowlist removal applied by human in this worktree; converge
  `--rotate-external --rotate k8s/headplane/headplane.api_key` wrote
  `api_key created len=87` (`preserved=32`, additive, nothing rotated);
  offline audit 0 errors + 3 pre-existing allowlisted warnings; `audit --live`
  0 errors 0 warnings. Leaked keys (`MRBt…`, `5ldoP…`) expired server-side
  before the final mint; final key never entered chat/history. REMAINING:
  post-merge reconcile lane (Flux watch, live ESO sync in ns `headplane`,
  console health, old-ns remnants) — runs after this PR merges.
- L6 — T1 verified parent-side (2026-10-29): spot diffs show only intended
  ns/name/key/URL changes (incl. worker's required cross-ns FQDN fix
  `headscale.headscale-system:8080`); `validate-kustomize.sh` PASS 163/0;
  `validate-kubeconform.sh` 1437 valid / 0 invalid (10 fewer resources vs the
  headscale-access worktree = that branch's T0–T2 manifests, not a loss);
  `check-base-integrity.sh` PASS (1 ahead, 0 behind). Audit differential:
  main's 3 headplane errors GONE (manifest now matches the contract path with
  a mount-relative key); remaining 2 errors point exactly at the missing
  contract declaration (`property-declared` + `target-keys` for `api_key`) +
  the allowlist `missing-manifest` entry now silent-stale. Both are the T3
  human lane (sensitive-path policy blocks agent edits to contract.yaml).
  Worker scratch `/tmp/gpnZWeYy` removed by parent (recreated: it is $TMPDIR).
