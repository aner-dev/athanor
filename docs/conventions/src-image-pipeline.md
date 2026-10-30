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
+ `podman import` of a root-owned rootfs tarball). The `Containerfile` stays
the local-build contract — see the CI/local split below.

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
  `podman push --format oci`. NEVER floating-only tags.
- **MUST:** CI assembly (never `podman build` in jobs): app-native static
  build → rootfs tarball (app files + server binary, root-owned) →
  `podman import` with `--change` flags (`USER`, `ENTRYPOINT`, `ENV`, `EXPOSE`)
  → tag SHA+`latest` → push. The merge-push job is login-first fail-closed:
  missing `REGISTRY_USER`/`TOKEN` (org-scope Actions secrets) fails the job
  before any push, so a broken build provably leaves the registry untouched.
- **MUST:** the app `Containerfile` keeps digest-pinned stages for LOCAL
  builds, plus a CI PARITY comment binding the imported server binary
  (mise pin, e.g. `s-s@2.44.1`) to the stage digest — bump both sides together
  (precedent: portfolio-site `Containerfile`).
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
   file in the app `kustomization.yaml`.
3. Extend the workflow: `src/<app>/**` in both path filters; mirror the
   assembly steps with the app's native build.
4. Confirm `REGISTRY_USER`/`TOKEN` resolve (job fails closed at login if not).
5. Merge → first merge-push run publishes `:latest` → Repository elects (≤5m)
   → Automation pins tag+digest in git → Flux syncs. Observe the pin before
   calling the app done (T2 acceptance per app).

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
  that secrets are missing (doctrine now in `forgejo-registry` + `tea-core`
  skills — the 2026-10-30 lesson).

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
