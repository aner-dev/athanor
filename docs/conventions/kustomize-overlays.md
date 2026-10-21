# Kustomize Overlay Convention: `base/` vs `production/` vs `staging/`

Active — ratified by ADR-072 (Accepted 2026-10-12). Supersedes the overlay layout described in ADR-003 (which documents
`apps/production/<app>` paths that do not exist) for day-to-day authoring.
ADR-003 stays as historical context; this file is the enforceable rule.

Real layout: `apps/<app>/{base,production,staging}/kustomization.yaml`
(and same under `infrastructure/controllers/...`).

## 1. The model: foundational shape vs instantiating values

- **`base/` — foundational, environment-agnostic.** Answers "what exists?":
  Namespace, repository/chart references, HelmRelease chart+version, RBAC,
  default policy structure, CRDs. It must build on its own
  (`kustomize build apps/<app>/base` exits 0) and be deployable to ANY
  environment by adding an overlay. Changes only when the app's
  architecture changes.
- **`production/` / `staging/` — instantiating values.** Answer "which
  instance?": the values that turn the template into THIS deployment.
  Closed list, exactly four categories:
  1. **Network identity** — CIDRs, IP pools, hostnames, DNS names, routes.
  2. **Capacity** — replicas, requests/limits, storage sizes, retention.
  3. **Routing** — which secret store, per-env feature flags, per-env
     receivers/endpoints.
  4. **Instance labels** — `athanor.io/environment`,
     `app.kubernetes.io/instance: *-production`, etc.
  If it is not in these four, it goes in `base/`.

**The laptop test** (from ADR-003's own vacation use-case): *if you would
change it deploying the same app on different hardware/network, it is
instantiating → overlay.* One line, no philosophy, decidable with `rg`.

Reference example: `infrastructure/controllers/core/networking/cilium/` —
base holds shape (charts, release, repository, namespace), production
holds instance (`ipam/`, `network-policies/`, `configmaps/` with this
LAN's identity).

**Sole pinning point.** The layer aggregator (`apps/kustomization.yaml`,
`infrastructure/controllers/*/kustomization.yaml`) is the single declaration
of which overlays compose the live tree. Nothing else — directory existence,
comments elsewhere — deploys anything.

**Label precedence.** Three points inject labels; each owns its own: the
overlay owns env/instance labels (§1.4), `base/` owns identity labels,
and Flux layer `commonMetadata` owns layer labels (`athanor.io/layer`).
No point duplicates another's (ADR-045).

## 2. What goes where

| Content | `base/` | `production/` | `staging/` |
| :--- | :---: | :---: | :---: |
| Full resource manifests (shape) | yes | no (via `../base`) | no (via `../base`) |
| `patches` on scalar values (replicas, hostnames, limits, flags, `spec.values`) | no | yes | yes |
| Whole env-bound documents (policies with LAN CIDRs, IPAM pools, per-env alert routes) | no | yes (§3) | yes (§3) |
| Env identity labels | no | yes | yes |
| Non-env labels (name, part-of, owner, zone) | yes | no | no |
| Secret *values* (literal) | never | never | never |
| `ExternalSecret` refs | yes — single cluster-wide OpenBao, no per-env store to route to (§7) | only if a second store ever appears | only if a staging-only store ever appears |
| `resources: []` stub with "not adopted" comment | never in base | allowed (§4) | not allowed — delete instead |

Grandfathered violations in base (fix opportunistically, §7):
`athanor.io/environment: "production"` in `apps/forgejo/base` and
`apps/atuin/base`; `app.kubernetes.io/instance: "*-production"` in
`apps/observability/ntfy/base` and `apps/forgejo-runner/base`.

Secrets model disambiguation: SOPS + Teller (see AGENTS.md) govern
bootstrap/tofu-time secrets; OpenBao + `ExternalSecret` govern in-cluster
secret delivery. The table row above is only about the in-cluster model.
Trigger with owner: whoever creates a second secret store moves the affected
refs to the overlay in the same change.

## 3. Overlay shape: patches for scalars, whole files for documents

Every overlay `kustomization.yaml` is exactly one of:

1. **Passthrough** — only `resources: [../base]`. Means "prod == base
   today". Preferred over duplicating manifests into the overlay.
2. **Patch overlay** — `resources: [../base]` plus `patches/`, `images`,
   `replicas`, or extra env-only resources LISTED in `resources`.
3. **Adoption stub** — `resources: []` with a `# not adopted` comment.
   Production-only (§4). Keeps `scripts/validate-kustomize.sh` green: the
   walker builds every kustomization that declares resources, and reports a
   file that declares none (0 bytes or comments only) as `SKIP (empty
   placeholder)`. Prefer `resources: []` over an empty file — it is the shape
   this section sanctions and the one that still builds.

**Which mechanism — the value-shape rule.** Decidable without judgment:
*"Can I express this as a scalar field on an object that already exists
in base? → patch in the overlay (e.g. `production/patches/
helm-release-values.yaml` strategic-merge on `spec.values`; base keeps
only chart-agnostic defaults). Does it require a list or a whole
document? → whole file in the overlay."*

Grandfathered content is patchable as-is: a new overlay patch may target
a grandfathered base scalar without pre-migrating it. The contract governs
new or touched values (§7), never demands a pre-split.

Why not fine-grained patches for CIDR lists: strategic merge has no merge
key inside `fromCIDR[]`-style lists, so a "fine" patch restates ~90% of the
policy anyway — duplication plus indirection. JSON 6902 paths
(`/spec/ingress/0/...`) are positional coupling that breaks silently when
base adds a rule. Whole env-bound documents in the overlay (the Cilium
pattern) stay readable, greppable, and directly buildable. Accepted
residual risk: if a second live env ever appears and base policy structure
changes, overlay docs can drift — review overlay docs whenever touching
the corresponding base structure.

Forbidden: a `base/` that references itself (`resources: [../base]`
inside `base/` — case `apps/linkding/base`, fixed 2026-10-12); unreferenced YAML in an
overlay (Flux never sees it — cases `apps/linkding/production/
{backup-pg,configmap}.yaml` while the kustomization only pulled
`../base`); empty directories with no `kustomization.yaml`.

## 4. When is `production/` a stub?

`resources: []` stub is allowed ONLY when the app is genuinely not adopted
into production yet (today: `coder`, `atuin`, `quartz-website`). The stub
MUST carry the standard comment (`# <app> not adopted into production...
fill with resources: [../base] if/when prod adoption is decided`).
Anything deployed in prod gets a passthrough or patch overlay — never a
stub plus live manifests hiding in `base/`.

A stub file may exist while the layer aggregator omits it: the aggregator
decides what is live. Adding the aggregator entry (uncommenting) IS the
adoption decision — treat it as a deploy action (prune-aware, see §6).

## 5. When does `staging/` exist?

Only with a declared consumer. A consumer is an aggregator entry or a Flux
`spec.path` pointing at the overlay. A README note is parking, not a
consumer. Empty placeholder `staging/` dirs were deleted 2026-10-12
(they read as "a staging env exists here" to the next agent, which was
false). If you need to park a future staging idea, write it in the app
README, not as an empty directory.

## 6. How agents decide where a new manifest or value goes

1. Apply the laptop test (§1). Environment-specific → the overlay;
   otherwise → `base/`, listed in `base/kustomization.yaml` `resources`.
2. Apply the value-shape rule (§3): scalar on an existing base object →
   patch file under `<overlay>/patches/`; list/whole document →
   whole file under `<overlay>/`.
3. Then verify: `kustomize build` on `base/` AND on the touched overlay.
   Both must exit 0 (`scripts/validate-kustomize.sh` covers this as L2).
4. Topology edits (aggregator entries, uncommenting) are prune-aware: the
   layers run `prune: true`, so commenting removes from the cluster and
   uncommenting deploys. Never batch topology edits with unrelated changes.

## 7. Migration: grandfather + incremental (decided 2026-10-12)

No big-bang. All 23 `helm-release.yaml` files carrying instance-specific
`values:` in `base/` stay as-is (largest: cilium 575 lines, forgejo 374,
keda 306). The rule governs **new or modified values**: any value in the
four §1 categories that you touch moves to the overlay patch at the same
time. Touch means any edit to a `values:` block or to a manifest carrying
instance values. Ratchet: never ADD a new instance-category value in
`base/` — new values land directly in the overlay patch, even before any
per-app split. Full per-app splits happen opportunistically when the app is
already being worked on — each verified with L2, never risking the live
cluster for a cosmetic split.
Secrets: single OpenBao cluster-wide, so `ExternalSecret` refs stay in
`base/`; they become overlay routing only if a second store appears.

## 8. Known violations at time of writing (fix opportunistically)

- Env labels in base: `apps/forgejo/base`, `apps/atuin/base`,
  `apps/observability/ntfy/base`, `apps/forgejo-runner/base` (§2).
- Unreferenced overlay files: `apps/linkding/production/{backup-pg,
  configmap}.yaml` (kustomization pulls only `../base`).
- Self-referential `apps/linkding/base/kustomization.yaml` — FIXED 2026-10-12 (lists real manifests; base and production build clean).
- Open question (partially narrowed 2026-10-12): layer-05 now has `apps/kustomization.yaml` with only forgejo live, and layer-02's core aggregator already pins `production/` — so the intended live tree is decided in git. Layer-04 (`infrastructure/configs/`) intentionally has NO aggregator yet: `security/` is empty and `networking/` has no kustomization, so one cannot build. Still needs one live-cluster read (`flux get kustomizations`, `flux build kustomization layer-05-apps`) to confirm the layers are actually Ready, before §1 can claim "production is live" as fact rather than intent.
