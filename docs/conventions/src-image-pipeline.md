# src/* Image Pipeline Standard (CI assembly + Flux pin)

**Status:** doctrine. **Decided:** 2026-10-30 (ODD src-image-pipeline, piloted on portfolio).
**Audience:** any agent adding a `src/<app>/` image, touching
`.forgejo/workflows/src-build-verify.yaml`, or wiring per-app image automation.
Read this whole file first.

## WHY (the taxes this kills)

Per-push human build+push+pin (`apps/portfolio-site/base/helm-release.yaml`
HUMAN step): every content change needed a workstation `podman build`, a manual
push, and a hand-edited digest pin. This standard replaces it with: PR-time
SIGNAL assembly check → main-push automatic `latest` publish → Flux
Image-Automation pin. The human tax drops to zero after onboarding.

The engine surprise (measured, not assumed): `podman build` is **impossible**
inside CI job sandboxes on this node — four independent walls, all verified
with real runs 2026-10-30 (ODD T1): buildah context-mount EINVAL on a kernel
without userxattr (runs 375/379), chroot `setgroups EPERM` (run 370), crun
proc-mount EPERM (run 385), single-UID map with no `newuidmap` (run 403).
Neither runtime (crun/runc) nor isolation (chroot/rootless) nor static-podman
5.5.2 escapes it. So CI does **not** build: it assembles (native static build
+ oras-fetch/extract/chown/`podman import` of the pinned upstream image —
the pull/create/commit pivot died 2026-10-30: vfs cannot unpack foreign
layers, runs 439/442). The
`Containerfile` stays the local-build contract — see the CI/local split below.

## Normative rules

- **MUST:** one ImageRepository/Policy/Automation trio per app in
  `apps/<app>/base/` (precedent: `image-automation.yaml`, portfolio), wired
  into the app `kustomization.yaml` resources.
- **MUST:** Repository polls every 5m with the app's ESO `secretRef`
  (dockerconfigjson for `registry.athanor.local`, same namespace) — no new
  credentials per app.
- **MUST:** Policy watches ONLY `latest` (`filterTags` pattern `^latest$`,
  alphabetical, single candidate) with `digestReflectionPolicy: Always`
  **AND `interval`** — the interval is REQUIRED with `Always` (flux rejects
  the object without it; kubeconform and flux-schema do NOT enforce this —
  layer-05 went red for exactly this omission, fixed in PR #215).
- **MUST:** Automation points straight to `main` (no PR branch), Setters
  strategy, `update.path: ./apps/<app>/base`, reusing the flux-system
  GitRepository credentials. Markers `{"$imagepolicy": "<app>:<app>:tag"}` and
  `:digest` go on the existing tag/digest fields; values stay untouched until
  the first push creates `:latest` (automation no-ops before that — landing
  the trio changes zero live behavior).
- **MUST:** tags are short Git SHA + `latest`, pushed with
  `podman push --format oci`. NEVER floating-only tags. Rebuilding the same
  commit re-pushes identical content over both tags (overwrite, idempotent —
  the digest does not change); there is no fail-on-rebuild.
- **MUST:** CI owns `:latest` (and `:SHA` tags) under `athanor/<app>` — the
  merge-push job is the SOLE writer. Humans NEVER `podman push` to an app
  path: the Policy tracks `^latest$`, so any manual write hijacks the next
  deploy (incident 2026-10-31: a manual `:0.1.0` rebuild moved `:latest` →
  flux rolled the hand-built image to prod). Manual/experimental builds go to
  scratch paths (e.g. `athanor/<app>-dev:<user>-*`, never watched by
  automation) or ride CI (merge to main). Version releases, when needed, are
  tags cut BY CI from git tags — never hand-pushed.
- **MUST:** CI assembly (never `podman build` in jobs): app-native static
  build + `oras manifest/blob fetch` of the PINNED upstream runtime image
  (== `Containerfile` stage digest, single source of truth — fetch copies
  blobs WITHOUT unpacking, so foreign ownership never touches the sandbox)
  + extract + `chown -R 0:0` on the job fs + site overlay + `podman import`
  with `--change` flags (`USER`, `ENTRYPOINT`, `ENV`, `EXPOSE`) → tag
  SHA+`latest` → push. WHY no pull/unpack: vfs cannot lchown foreign layers
  and no knob covers it (runs 439/442); WHY no bare pull+tag: upstream runs
  root:80, the deployment contract (USER 65532 + `SERVER_PORT`) MUST be
  baked. Import of root-owned files is the proven primitive (410/419). Build secrets: none — the reference app
  (portfolio/zola) needs no secrets at build time, so nothing is passed and
  nothing leaks into layers. An app that DOES need build secrets MUST use
  `--secret` mounts (never ENV) and say so in its onboarding step.
  The merge-push job is login-first fail-closed:
  missing `REGISTRY_USER`/`TOKEN` (org-scope Actions secrets) fails the job
  before any push, so a broken build provably leaves the registry untouched.
- **MUST:** the app `Containerfile` keeps digest-pinned stages for LOCAL
  builds, plus a CI PARITY comment binding the workflow UPSTREAM to the
  stage digest — bump both sides together (precedent: portfolio-site
  `Containerfile`). Touching that comment fires merge-push: the proving run.
- **MUST:** workflow split by event — verify job runs on PRs only
  (`if: github.event_name != 'push'`), merge-push job runs on `push: main`
  only (`if: == push`), both path-filtered to `src/<app>/**`. NEVER let the
  verify job run on main or the push job on PRs.
- **MUST:** SIGNAL-first for every new app (`continue-on-error: true`);
  promote to GATE only after a stable trial (house rule — no GATE without trial).
- **NEVER:** `--tls-verify=false`, creds in git, `podman build` in a CI job
  on this node, floating-only tags, or digest-less consumer pins.

## Per-app onboarding checklist

1. `Containerfile` + app source under `src/<app>/` (Containerfile stages
   digest-pinned; add the CI PARITY comment for the server binary).
2. Copy the trio, renaming `portfolio-site` → `<app>` (3 names, secretRef,
   `update.path`); add markers on the consumer's tag+digest; register the
   file in the app `kustomization.yaml`. The consumer MUST declare
   `imagePullSecrets` (precedent: `helm-release.yaml:94-95`
   `defaultPodOptions.imagePullSecrets: [portfolio-site-secrets]`) — without
   it the pod cannot pull from the private registry. Trust (no CA handling):
   label the app namespace `trust.athanor.io/root-ca: "true"` and keep the
   trio's `certSecretRef: athanor-homelab-root-ca-bundle` line — trust-manager
   (ADR-070) delivers and rotates the CA secret; never hand-copy CA material
   into an app namespace.
3. Extend the workflow: `src/<app>/**` in both path filters; mirror the
   assembly steps with the app's native build.
4. Confirm `REGISTRY_USER`/`TOKEN` resolve (job fails closed at login if not).
5. Merge → first merge-push run publishes `:latest` → Repository elects (≤5m)
   → Automation pins tag+digest in git → Flux syncs. Observe the pin before
   calling the app done (T2 acceptance per app).

## Audit checklist (cluster-specific answers to the S1 set)

The generic audit set assumes buildah/podman-build in CI, `latest` banned,
plain-HTTP registries, and one build path. None of that holds here
(measured 2026-10-30, see WHY). This checklist is the rationalized set —
each answer is the response the auditor must be able to give from this doc.

- **Build command:** CI runs NO container build — native static build +
  oras-fetch/extract/chown/import of the pinned upstream image (WHY: four
  verified walls for build, one for import, two for unpack).
  Local/reproducible builds use `podman build` on the app `Containerfile`.
  Choice reason: `podman build` is impossible in job sandboxes on this node;
  assembly is the proven-green primitive (runs 381-385).
- **Digest pinning / reproducibility:** `Containerfile` stages are
digest-pinned; the CI PARITY comment binds the workflow UPSTREAM to the
stage digest — bump both sides together. Same commit +
  same pins = same digest (overwrite, idempotent).
- **Multi-stage / minimal final:** yes — build stage (zola) discarded, final
  stage is the static server on a minimal base, `USER 65532:65532`.
- **Build secrets:** none for the reference app; rule in Normative rules
  (`--secret` mounts, never ENV) governs apps that need them.
- **Root / rootless:** jobs run as root; the import unpacks root-owned files
  only (single-UID map suffices, run-394/396). The IMAGE runs non-root
  (`USER 65532:65532`, `runAsNonRoot` in the HelmRelease).
- **Tag scheme:** short Git SHA + `latest`. `latest` is MANDATORY as the
  tracking tag (Policy `filterTags: ^latest$`) — what is banned is
  floating-ONLY tags. No SemVer (single-user lane, per-push deploys).
- **Version source:** `git rev-parse --short HEAD` of the merge commit,
  computed in the job. Rebuild of the same commit overwrites both tags with
  identical content.
- **Registry URL:** `registry.athanor.local/athanor/<app>` (canonical;
  `oci-artifact-standard` for host doctrine, `forgejo-registry` skill for
  the gateway-down alternates).
- **Push auth:** `REGISTRY_USER`/`REGISTRY_TOKEN` org-scope Actions secrets
  via `podman login --password-stdin`, login-first fail-closed. Values never
  in git; existence proven by listing names, never reading values
  (`forgejo-registry` skill §Auth; `tea`/`fj-ex` cannot list org scope —
  verified tool gap).
- **Signing:** cosign 2.4.1 pre-push SIGNAL trial (T2): merge-push signs
  `:SHA` + `:latest` with `COSIGN_PRIVATE_KEY`/`COSIGN_PASSWORD` org-scope
  secrets (names only here, fail-closed login pattern); `continue-on-error`
  until the trial proves stable. Keyless OIDC is a T4 follow-up, not this step.
- **Scan:** trivy 0.76.1 fs-scan SIGNAL trial (T3) sobre el rootfs ensamblado
  (`/tmp/imgroot`, `continue-on-error`, post-push durante el trial para no tocar
  el step proven-green; la promoción a GATE pre-push reordena — decisión separada).
- **Pull / imagePullSecret:** required — ESO dockerconfigjson secret in the
  app namespace, referenced from `defaultPodOptions.imagePullSecrets`
  (precedent `helm-release.yaml:94-95`) and from the ImageRepository
  `secretRef`.
- **HTTP vs HTTPS:** HTTPS with the private Athanor Homelab Root CA — NO
  `insecure-registry` on cluster paths. Trust: nodes carry the root CA in
  the host store (ADR-070 records the host trusts it, so kubelet pulls
  verify); the runner image bakes it (`ci-runner-images.md`); workstations
  use the system bundle. `--tls-verify=false` stays NEVER (this doc).
- **oras + crane (procedural ladder, T6):** `crane` ships in the
  `aqua:google/go-containerregistry` pin (no separate pin; `crane ls/digest/copy`
  for discovery) — `migration-runbook` already uses it. `oras` 1.3.4 is the
  manifest-level tool (`manifest fetch`, `discover`) and, post-T2/T3, the way to
  attach SBOMs/signatures. `regctl` 0.11.2 is the tie-break third opinion.
  Agent recipes: `forgejo-registry` skill (§Registry-inspection ladder +
  `.agents/skills/forgejo-registry/references/push-pull.md`). Verify commands (`cosign verify`, `trivy image`)
  stay trial-gated until T2/T3 go green.
- **nerdctl (explicitly NOT adopted, T6):** no job for it — CI has no container
  runtime (assembly, not builds), local builds are `podman build`, k3d runs on
  the podman provider, and inspection is covered by crane/oras/regctl. A third
  runtime CLI would violate the one-CLI-per-job rule for zero new capability.
  Revisit only with a demonstrated containerd-native gap none of the above fills.
- **Flux wiring:** Image Automation watches `latest`, pins tag+digest via
  Setters into `apps/<app>/base`; Flux syncs the pin. No manual manifest
  edits after onboarding.
- **Failed push / garbage:** fail-closed login means a broken build never
  touches the registry; a mid-push failure can leave a partial tag pair —
  the next green push overwrites both tags (idempotent), no GC step
  (retention parked, see Out of scope).

## Known conflicts and gaps (named, not fixed here)

- **container-build-standard mandates `podman build`** as the CI check and
  engine. T1 measured it impossible in job sandboxes (runs above). This
  standard does NOT amend that document — its owning lane does, with the
  evidence pointers in the WHY section. Until then: CI follows THIS standard
  (assembly), local follows that one (build).
- **Push-event drop (single, unexplained, 2026-10-30):** merge push
  `023b68b4..90191488` produced zero workflow runs in 15+ min while the
  scheduler was otherwise alive; the next push dispatched normally (run 419).
  If a main push ever produces no runs again, suspect the platform event path
  first (re-list runs before assuming the workflow broke).
- **`tea`/`fj-ex` cannot list org-level action secrets** (verified tool gap):
  an empty repo-level `actions secrets list` means check the UI scope, not
  that secrets are missing (doctrine now in `forgejo-registry` + `gt-core`
  skills — the 2026-10-30 lesson).

## Push-failure residue + retention proposal (T5)

Read from the merge-push job (code evidence, no live registry writes):

- Fail BEFORE login → registry untouched (fail-closed; login is first).
- Fail BETWEEN the two pushes (`:SHA` ok, `:latest` not) → `:latest` lags
  one push behind; the next green push overwrites both tags with identical
  content (idempotent), self-repairing. No manual fix.
- Fail MID-BLOB → unreferenced blobs remain in registry storage with no
  manifest pointing at them. No auto-GC is wired anywhere in this repo;
  retention is parked (see Out of scope).

Proposal (not implemented — needs explicit order): owner = platform lane
(registry operator, NOT app lanes). Sketch: document the Forgejo registry
GC/retention knob, set a keep-N-SHAs or prune-untagged-older-than-X rule,
run it on a schedule. Deletion is high-risk (item 1) — explicit consent
plus a dry-run listing unreferenced blobs first.

## Explicitly out of scope

- Amending container-build-standard (owning lane).
- OCI consumption/gitless (separate track).
- Multi-arch, SBOM/signing as gate, registry GC (parked; retention note in
  container-build-standard stands).

## References

- Tracker: `odd/tasks/src-image-pipeline.md` (T0–T4 evidence, per-run verdicts)
- Trio precedent: `apps/portfolio-site/base/image-automation.yaml`
- Workflow: `.forgejo/workflows/src-build-verify.yaml`
- Registry/tags/auth: [oci-artifact-standard](oci-artifact-standard.md)
- Local build rules: [container-build-standard](container-build-standard.md)
- Auth doctrine: `forgejo-registry` skill (§Auth, secrets-list rule)
- Runs: T0 (321/324), T1 RED/GREEN (407/410), dispatch probe (416),
  push-proof (419), trigger PR (#214), interval fix (#215)
