# ODD Feature — app-template 3.7.3 → 5.3.0 migration (+ ADR-085 identity fold-in)

**Locator:** `odd/tasks/app-template-5x-migration.md` · **Status:** PLANNED, not executed — user: "la necesidad es crear el ODD ahora y yo decidiré cuando ejecutarlo." Must land on `main` and get its own worktree before execution (AGENTS hard gate).
**Authorized by:** user 2026-10-20 (answers 1-5 below). **Route:** delegated (5 workloads + 1 OCIRepository + 1 vendored reference + doctrine); parent synthesizes, scouts return file:line evidence.
**TDD:** disabled — chart values + manifests; verification = kustomize/kubeconform (L1-L4) + L6 live selectors + a green runner job. **Delivery:** `ask-on-risk`, chained per workload; record slice boundaries here.
**Reference:** ADR-085 §"Chart version and upgrade separation" (`docs/adr/085-app-template-workload-identity-standard.md:205-216`).

## Specs

**S1 (user, verbatim):** "la necesidad es crear el ODD ahora y yo decidiré cuando ejecutarlo."

**S2 (user, verbatim):** "es mejor hacerlo junto con el upgrade en el worktree? que recoemndas? analizá y decidí." → **DECISION: together, one worktree/feature, per-workload atomic apply.** The identity override and the 5.x upgrade both change the same immutable Deployment selector, and 5.x recreates every controller anyway; doing them separately recreates each workload twice (10 windows) instead of once (5). Use ADR-085 **branch B** (`global.nameOverride: <app>`) everywhere — it does not decay on 5.3.0 and leaves `ntfy` unchanged; branch A (`extraSelectorLabels`) is optional/cosmetic and is skipped.

**S3 (user, verbatim):** "3: si, acepto" → the blocky (cluster DNS) cut window is accepted; blocky goes LAST, with its own window.

**S4 (user, verbatim):** "4: que es mejor? adoptar o evitar? analiza y decidí." → **DECISION: AVOID chart-rendered CNPs.** The repo's Cilium track (ADR-081, `design-cilium-policy`, `ccnp-*`, per-workload `cnp.yaml` with `security-policy` labels) is the single policy authority; letting app-template render CNPs from values would create a second, competing mechanism. Enforce the values-subset NEVER key (`networkpolicies`) and add a guard so a future bump cannot silently start rendering them.

**S5 (user, verbatim):** "5: si, se aprovecha para pinchar forgejo-runner-sa." → pin `forgejo-runner-sa` in the runner's HelmRelease (app-template 5.x `serviceAccount.identifier` shape).

**S6 (verified facts, 2026-10-20, read-only):**
- Exactly **5** HelmReleases reference `chartRef: app-template`: `apps/atuin`, `apps/forgejo-runner`, `apps/observability/ntfy`, `infrastructure/controllers/extended/networking/blocky`, `.../blocky-ui`.
- `ghcr.io/bjw-s/helm/app-template` publishes NO 4.x/5.x (`:5.3.0` and `:4.6.2` = "not found"); 4.x/5.x live only at `ghcr.io/bjw-s-labs/helm/app-template` (`:5.3.0` = `sha256:0e13b145…`). Even `3.7.3` exists under both orgs with different digests (`bjw-s` = `8c66ed23…` pinned; `bjw-s-labs` = `68059cae…`) → the URL move alone forces a digest update.
- Cluster is `v1.34.5+k3s1`; v4 requires k8s ≥ 1.28 → OK.
- v3→v4 breaking: new resource naming scheme (generated resources renamed → old ones removed); ServiceAccount syntax (`default`/`extraServiceAccounts` → keyed map + `staticToken`); `app.kubernetes.io/component` → `app.kubernetes.io/controller` (pods + Service selectors).
- v4→v5 breaking: `rawResources` restructure under a `manifest` key (unused here); a per-release ServiceAccount is created by default and `serviceAccountName` moves `default`→`<app>`; `automountServiceAccountToken` now defaults `false`; ServiceMonitor/PodMonitor `jobLabel` now defaults `app.kubernetes.io/name`; NetworkPolicy `controller`/`podSelector` mutually exclusive; 5.3.0 begins rendering CNPs from values.
- Selector immutability ⇒ every workload Deployment is recreated by the upgrade.
- Runner live pod: `serviceAccountName=default`, `automount=true`; the RBAC binds `forgejo-runner-sa` (inert today).
- `renovate.json` is 0 bytes → no automatic bump; a manual bump must move the URL.

**S7 (ADR-085 error to correct):** `docs/adr/085-app-template-workload-identity-standard.md:207,210,213` says "six workloads" and blames `keda`; only 5 reference app-template (`keda` uses `keda-oci-chart`, values KEDA-shaped). Fix the ADR (and the INDEX row if it carries the count).

## Tasks

| ID | Spec | Route | Task | Commit |
|---|---|---|---|---|
| M1 | S6 | delegated | `infrastructure/controllers/core/system/app-template/base/repository-oci.yaml`: URL → `ghcr.io/bjw-s-labs/helm/app-template`, tag `5.3.0`, digest re-read from the tag's `Docker-Content-Digest` and validated `^sha256:[0-9a-f]{64}$`. | slice 1 |
| M2 | S6 | delegated | Regenerate the vendored reference `infrastructure/controllers/core/system/app-template/base/values.yaml` from 5.3.0; decide whether to vendor `values.schema.json` (its `$schema` reference is currently dangling). | slice 1 |
| M3 | S2 | delegated | Fold ADR-085 branch B (`global.nameOverride: <app>`) into the 4 pending workloads: forgejo-runner, atuin, blocky, blocky-ui (`ntfy` already has it). | per workload |
| M4 | S6 | delegated | Per-workload values migration for the v4/v5 breaking changes (ServiceAccount shape, `automountServiceAccountToken`, `jobLabel`; confirm no `rawResources`). | per workload |
| M5 | S6 | delegated | ADR-085 selector blast radius: runner CNP `endpointSelector` → `forgejo-runner`; blocky/blocky-ui CNP `{}` → `app.kubernetes.io/name: <app>`; blocky-ui observability selectors `blocky`→`blocky-ui`; `ccnp-coredns.yaml` short-form per ADR-061. | per workload |
| M6 | S5 | delegated | Pin the runner SA: `controllers.main.serviceAccount.identifier: forgejo-runner-sa`. NOTE: this ACTIVATES the pod/job CRUD grants in `apps/forgejo-runner/base/security/rbac.yaml`, which the runner does not currently consume (it uses the podman socket) — keep or trim the Role in this task. | runner slice |
| M7 | S3 | delegated | Recreate each controller object per workload (immutable selector); `blocky` LAST with an accepted cluster-DNS window. | per workload |
| M8 | S4 | delegated | Enforce the values-subset NEVER key (`networkpolicies`) so app-template cannot render CNPs from values; document the guard. | slice 1 |
| M9 | S7 | inline | Correct ADR-085: "six workloads"/`keda` → five, with the verified list. | docs slice |
| M10 | all | delegated | Verification: `kustomize build` + `kubeconform` per touched overlay (zero NEW failures vs baseline), L6 live (`cilium-dbg endpoint get` realized rules; `VMServiceScrape`/`VMProbe` Ready), one green `pr-gate` run. | — |

## Log

**L1 (user, 2026-10-20, verbatim):** "1: la necesidad es crear el ODD ahora y yo decidiré cuando ejecutarlo.
2: es mejor hacerlo junto con el upgrade en el worktree? que recoemndas? analizá y decidí.
3: si, acepto
4: que es mejor? adoptar o evitar? analiza y decidí.
5: si, se aprovecha para pinchar forgejo-runner-sa."

**L2 (exploration evidence, 2026-10-20, read-only):** `oras` against GHCR (bjw-s has no 4.x/5.x; `bjw-s-labs:5.3.0` = `sha256:0e13b145…`); `chartRef: app-template` grep = 5 workloads; cluster `v1.34.5+k3s1`; official upgrade docs 3→4 and 4→5; common library `_annotations.tpl` still computes `checksum/configMaps` (the PR #78 W1 fix wording survives the migration); runner live pod `serviceAccountName=default`.

**L3 (decisions, 2026-10-20):** identity + upgrade together (S2); avoid chart-rendered CNPs (S4); pin `forgejo-runner-sa` (S5).
