# ODD Deploy: Headplane web console for Headscale

**Route:** user-executed in a STACKED worktree on `feat/headscale` tip (branch
`feat/headplane`; human creates worktrees, agent never runs `wt`/`git worktree`).
Stacked because U2 molds (`apps/headscale/...`) and the scaffolding exist only in
`feat/headscale`. Parallel-safe: no other track owns `apps/headplane/`.
**Authorized by:** user 2026-10-11 (Headplane selected over headscale-admin/ui after
web research; ADR-072 Accepted + `apps/headplane/README.md` design doc drafted in
`feat/headscale` as input — manifests are NOT there yet).
**Launch gate:** Step 0 reconciled (stacked base + dependency state recorded). Proceed
work-unit by work-unit; each greens its gates before the next starts.
**TDD:** disabled (manifests). Verification = commands below + live proof where marked
(L6 needs kubeconfig, never blind).
**Delivery strategy:** 3 work-unit commits (messages below). Conventional commits
only, no attribution, no push (publishing stays human-owned). PR strategy is stacked
(`feat/headplane` → `feat/headscale` → `main`, see `chained-pr`); collapsing into one
PR only if headscale merges first — record the choice at PR time.
**Delegation mandate (coordinator synthesizes, scouts explore):** coordinator writes
ZERO edits before parallel scouts return file:line evidence (Headplane upstream
config keys + image tag/digest, sibling app Deployment/Service/HTTPRoute/CNP molds,
ESO ExternalSecret shape (atuin mold), `headscale-sample-api-key` Secret key name); scouts return
evidence only, executor synthesizes. If executed directly, work U1→U3 inline in
order and record the fallback here.
**Scope constraint:** Headplane Deployment + PVC + Service + internal HTTPRoute + CNP
+ ConfigMap + ESO `cookie_secret` (Vault ceremony) + full gates + L6 proof ONLY. Explicitly OUT:
OIDC issuer/integration (no IdP exists — ADR-064 §3 holds), external route, relay
phase (`:3478`/`:41641` + LB), `HeadscalePreAuthKey` migration, `AutoApprover` /
`acl_policy` (`policy.mode=database` — follow-up), ANY ESO/management of
`headscale-sample-api-key` (read-only mount only — U3 invariant), secret values
(names only, never print). AGENTS.md + opencode.json untouched.
**Reference:** ADR-072 (selection rule: stable semver, digest-pinned, never
`:latest`/pre-release; colocation in `headscale-system`; read-only key mount;
internal-first); `apps/headplane/README.md` (arch, secrets table, config keys, ops);
ADR-037 (no DNS block) + ADR-040/061 (selector standard) + ADR-073
(cookie_secret via ESO) + ADR-026 (gateway placement).

## Skills to load before work

- `app-template-workload` — delivery-vehicle default (Headplane ships no native
  chart; repo convention for chartless apps + community precedent deploying it via
  bjw-s app-template with `GET /admin/healthz` probes). Owns the
  controllers/persistence/probes/service subset + schema check.
- `helmrelease-baseline` + `values-review` — ONLY if the vehicle resolves to
  app-template (envelope + values review).
- `namespace-contract` — namespace-reuse proof (no new labels; internal gateway
  allows all so no gateway label needed) + peer-intent handoff.
- `design-cilium-policy` — owns the CNP (Phase 0 needs cluster — signal, never gate).
- `internal-app-exposure` — owns U2 (internal route + CNP-minus-DNS + Blocky entry
  + gates; experimental, this track is its 2nd instance).
- `workload-decision-review` — owns the Step-0 censuses (vehicle, secret mechanism,
  K8s-integration requirements, metrics endpoint; read-only, verdicts only).
- `chained-pr` — PR-time only (stacked `feat/headplane` → `feat/headscale` slicing).

## Step 0 — reconcile inputs (do NOT skip)

1. Stacked worktree on `feat/headscale` tip; record base hash. `git status --short`
   must show ONLY the 7 scaffolding files (ADR-072/069, INDEX rows, this plan,
   `apps/headplane/README.md`, 2 skills) plus the foreign untracked files inherited
   from the base (`headscale-closure.md`, `desec-io-integration.md`,
   `layer-04-storage-refs.md` — never touch them here). Anything else dirty → STOP.
   No other track owns `apps/headplane/`. Regenerate the local skill
   registry first (`/skill-registry:refresh` — `.atl/` is gitignored by design, so
   a fresh worktree starts without it); resolve every Skills-section name through
   the refreshed registry before scouting.
2. Record dependency state (determines how far L6 can go; headscale manifests are
   guaranteed present by the stacked base):
   - Is `feat/headscale` merged (headscale live: `kubectl get headscale -A` shows
     `headscale-sample`)? If YES → full L6 in U3. If NO → manifests still land and
     build green, but U3 L6 waits for headscale live; record as pending, do not
     improvise the control plane here.
   - Resolve the Headplane stable tag + digest from upstream at execution
     (ADR-072 constrains the rule, not the tag — never copy a tag from this plan
     blindly).
   - Confirm live anchors: `headscale-sample-api-key` Secret key name, storage class
     `longhorn-strict-local` exists, internal gateway name/namespace/section.
   - Vault ceremony BEFORE U1: user generates a 32+ char `cookie_secret` into
     Vault `secret/data/k8s/headplane/headplane` (property per sibling mold,
     recorded at execution; values never printed, never committed). U1's ESO
     sync-True is the proof — the value is never read back.
3. `apps/` layer wiring: confirm how sibling apps register under layer-05
   (`clusters/athanor/05-applications.yaml` → `./apps` wholesale means a new
   `apps/headplane/` dir with its own `base/` + `production/` kustomizations needs
   no `clusters/` entry — verify, do not assume).
4. Delivery-vehicle gate (do NOT assume plain Deployment): prove from sibling
   evidence whether Headplane goes via bjw-s `app-template` HelmRelease (repo
   convention for chartless apps + community precedent) or plain manifests.
   Scouts must close: (a) the exact pinned app-template version + OCI source in
   use by siblings; (b) how the API-key file (`api_key_path`) and `cookie_secret`
   reach the pod under the chosen vehicle (existingClaim? secret volume? env?) —
   an unanswered secret path STOPS the track; (c) the real probe endpoints at the
   chosen serving root (community precedent: `GET /admin/healthz` under subpath —
   verify against the pinned Headplane, never copy blindly; (d) upstream
   `docs/integration/Kubernetes.md` in-cluster requirements (DNS-restart
   signaling, RBAC) at the pinned version. Record vehicle +
   mechanism; plain manifests ONLY with a recorded reason.
5. If any assumption above contradicts live evidence, STOP and report instead of
   building on a moved base.

## U1 — workload + storage + config + secrets

1. Author per the Step-0 vehicle. Default: `apps/headplane/base/helm-release.yaml`
   via the `app-template-workload` subset — controllers (Headplane image
   digest-pinned per Step-02 resolution, port 3000, probes liveness + readiness
   on the verified real endpoint), persistence (`1Gi` `longhorn-strict-local`
   for `/var/lib/headplane`, plus config + secret mounts per the proven Step-0
   mechanism), service (ClusterIP `:3000`) — plus the digest-pinned OCIRepository
   and `kustomization.yaml` (namespace `headscale-system`, SSOT labels:
   `app.kubernetes.io/name: headplane`, `part-of: headplane`,
   `athanor.io/delivery-method: gitops`). Plain manifests (`deployment.yaml` +
   `pvc.yaml` + `service.yaml` + `configmap.yaml` with `headscale.url`,
   `headscale.api_key_path`, `server.port: 3000`, NO oidc block) ONLY with the
   recorded Step-0 reason. `namespace.yaml` NOT needed either way (reuse
   `headscale-system` — ADR-072 §3; do not create a second namespace to
   "separate" the console). Probes are mandatory in both vehicles (real
   endpoints — never bare `enabled: true` theater). Config keys: `server.base_url`
   (public console URL, no `/admin` suffix), `server.cookie_secure: true` (TLS
   terminates at the gateway), `headscale.url: http://headscale:8080`,
   `integration.agent.enabled: false` explicitly (default off; revisit after the
   console is proven — it auto-generates ephemeral pre-auth keys under a Headscale
   user and only enriches node display data).
2. `external-secret.yaml` (`headplane-cookie-secret` via ESO from Vault
   `secret/data/k8s/headplane/headplane`, `creationPolicy: Owner` — atuin mold;
   ceremony complete in Step 0, values never in git) +
   `apps/headplane/production/kustomization.yaml` (`../base` + env-specific patch
   only as needed; keep minimal).
3. Verify: `kustomize build` base + production green; `kubeconform` 0 invalid on
   touched paths (Flux/CRD kinds skipped offline per doctrine); app-template
   values schema-checked per skill when applicable; ESO `headplane-cookie-secret`
   syncs True live (names/status only). No ServiceScrape: Headplane exposes no
   `/metrics` (upstream-verified 2026-10-11) — observability is probes + JSON logs.
4. Commit: `feat(headplane): deploy console with read-only API-key mount`.

## U2 — exposure (internal first) + policy + DNS

1. Internal `HTTPRoute` per `internal-app-exposure` (mold: headscale `route-http.yaml`:
   internal
   gateway `parentRefs`, hostname `<chosen>.athanor.local`, backend `headplane:3000`).
   NO external route in this phase.
2. CNP `headplane-cnp` per `internal-app-exposure` (mold: headscale CNP MINUS dns): ingress envoy →
   `:3000`; egress to headscale `Service :8080` (+ nothing else — no `world:443`
   until OIDC). No DNS egress block (ADR-037 — inherited via CCNP); selectors
   namespace-prefixed per ADR-040/061 (verify with the `rg` selector check).
3. Blocky `customDNS`: add the chosen `<host>.athanor.local` entry ONLY (do not
   reaudit Blocky here).
4. Verify: builds still green; `kubeconform` 0 invalid; `check-adr.sh` PASS; label
   verifiers PASS; `kube-linter` no NEW findings vs U1 baseline.
5. Commit: `feat(headplane): expose via internal route with policy and DNS`.

## U3 — gates + L6 proof

1. Re-run ALL gates: `kustomize build` (headplane base/production), `kubeconform`,
   `scripts/check-adr.sh`, label verifiers, `kube-linter`.
2. Prove the no-fight invariant: Secret `headscale-sample-api-key` has NO ownerRef
   added by this track and no ESO/ExternalSecret references it
   (`rg -l "headscale-sample-api-key" apps/headplane/` shows ONLY the Deployment
   volume mount + docs). Rotation stays sidecar-owned.
3. L6 live (needs kubeconfig, never blind; skipped-pending if Step-02 found
   headscale not live): Flux reconcile → Deployment Available + PVC Bound →
   open console URL → node list matches `headscale nodes list` (or API equivalent)
   → create + expire a TEST pre-auth key from the console, then delete it
   (ephemeral proof). Restart the Deployment once and confirm sessions survive
   (PVC persistence proof).
4. Commit: `docs(headplane): close deployment with L6 proof` (or fold into U2 if
   trivially small — record the choice).

## Acceptance criteria

- `kustomize build` of headplane base/production succeeds; kubeconform 0 invalid;
  `check-adr.sh` PASS; label verifiers PASS.
- Image digest-pinned stable (no `:latest`, no pre-release); exact tag recorded.
  App-template chart pin (if vehicle) single-source/single-version per skill.
- Zero `oidc:` block; zero external routes; zero ESO/ExternalSecret touching the
  API-key Secret (grep proof recorded); ESO `headplane-cookie-secret` syncs True.
- Console lists the same nodes as the control plane; test key created + expired +
  removed; sessions survive restart.
- ≤3 work-unit commits with the messages above, no attribution, unpushed.
- Follow-ups (NOT this task): OIDC + external route, relay phase, PreAuthKey
  migration, AutoApprover + `acl_policy`, MagicDNS-vs-Blocky full reconciliation.

## Execution record (2026-10-11, feat/headplane worktree)

- Step 0: base `feat/headplane` == `feat/headscale` tip `a38c7f6` (zero-divergence
  stack); status showed exactly the 7 scaffolding files; layer-05 needs no
  clusters/ entry (`path: ./apps` wholesale); vehicle app-template via shared
  OCIRepository `flux-system/app-template` 3.7.3 (chart digest
  `sha256:8c66ed23…6ec97ec`); ESO broad-read policy covers the ADR-073 path so
  no tofu change needed; Vault ceremony done by human pre-U1 (path
  `secret/data/k8s/headplane/headplane`, property `cookie_secret`). Delegation
  fallback: 3 `gentle-ai-explore` scouts failed systemically (0 tool calls) —
  Step 0 worked inline, U1/U2 via `gentle-ai-worker`; recorded, not silent.
- Image pin: Headplane `0.7.0` stable + GHCR digest
  `sha256:7bd6523a14567a43eb4ffa1e95e3d95456b8539c9d081757df3f228b9e836fb5`
  (crane-verified; requires headscale >= 0.27, live is v0.29.4). ACCEPTED
  DEVIATION (review gap 2): app-template 3.7.3 `values.schema.json` defines
  image keys `{pullPolicy, repository, tag}` only (`additionalProperties:
  false`, zero `digest` occurrences — helm-pull verified), so no digest key
  exists to set; digest recorded in `helm-release.yaml` comment, tag exact.
  Precedent tag-only: atuin (`v18.3.0`), linkding, forgejo-runner (zero `digest`
  in their values). PR note: re-pin digest-in-values if a future app-template
  adds an image digest key. ADR-072 untouched (rule stands, vehicle bounds it).
- U1 `1e2e13e`, U2 `ecaf4f4` (exact messages, no attribution, unpushed). U3:
  gates re-green (kubeconform 12/0, check-adr PASS, taxonomy PASS, kube-linter
  CLEAN; `check-scrape-labels.sh` FAIL pre-existing, zero `apps/headplane/`
  lines); no-fight invariant proven (mount + comment + docs only, live
  ownerRefs empty); L6-full + ESO sync-True BLOCKED on human push (Flux tracks
  remote `main`; commits local-only) — no L6 claims in this close.
- Review gaps closed here: (1) `integration.agent.enabled: false` explicit in
  ConfigMap; (3) explicit `headplane.athanor.local` Blocky entry
  (headscale explicit-over-wildcard precedent).
