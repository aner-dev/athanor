# ODD Feature — app-template 3.7.3 → 5.3.0 migration (+ ADR-085 identity fold-in)

**Locator:** `odd/tasks/app-template-5x-migration.md` · **Status:** STAGE A (git-side) DELIVERED 2026-10-20; **Stage B (M7 live applies) BLOCKED by a pre-existing external-secrets/OpenBao incident** — see L4. Route deviation: executed INLINE by the coordinator (user-authorized 2026-10-20: "reejecuta todo vos inline sin sub-agents") because runtime sub-agents failed (`Insufficient account funds` ×2 upstream); the delegation-mandate hard gate was offset by the coordinator producing the same file:line evidence inline before editing, recorded in L2/L3.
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

**L4 (execution receipts, 2026-10-20, inline route):**

⚠ **Live fact correction vs S6 (recon at HEAD d023d8d6):** atuin is a **not-adopted stub** (`apps/kustomization.yaml:23` commented out, namespace not found live) and **blocky-ui is not deployed** (ns blocky has only the blocky Deployment; no blocky-ui HR in `kubectl get helmreleases -A`). Live set = ntfy, forgejo-runner, blocky → **M7 live recreations: three** (ntfy includes none — already migrated; runner + blocky; ntfy only inherits the chart bump).

⚠ **M1 correction:** the S6 digest is confirmed (`sha256:0e13b145…` oracle read via oras + `helm pull` agrees) but the pinned-digest 3.7.3 `8c66ed23` belongs to **both orgs**; the URL move forces the digest update even for version reuse (rendered the mirrored 3.7.3: digest `68059cae` under bjw-s-labs).

⚠ **M2 correction:** both 3.7.3-mirror and 5.x charts ship an **empty `values.yaml`** (0 bytes) and a full `values.schema.json` (5.3.0: 418 KB, valid JSON). The vendored 2505-line annotated `values.yaml` was never upstream. Decision: vendor `values.schema.json` **verbatim** (authoritative reference; fixes the dangling `$schema` link) and replace the stale 3.7.3-annotated file with a curated surface summary documenting v4/v5 breaking surfaces + the NEVER key. No reference file references the old path (`rg app-template/base/values` = zero consumers).

⚠ **M6 correction (rendered proof):** `controllers.<k>.serviceAccount.identifier` only resolves **chart-managed** serviceAccounts (`helm template` otherwise fails: "No enabled ServiceAccount found with identifier"). The external pre-existing SA is pinned via `serviceAccount.name: forgejo-runner-sa`; `global.createDefaultServiceAccount: false` removes the chart-generated unused release SA. Rendered: pod `serviceAccountName: forgejo-runner-sa`, identity label `forgejo-runner`, automount false, zero chart SAs. The SA pin **activates** the pod/job CRUD Role grants (inert on 3.7.3); Role kept pending a deliberate least-privilege trim (follow-up).

⚠ **M4 outcome (render-verified per workload against the pulled 5.3.0 chart):** all five render clean; breaking surfaces confirmed real and handled — component→controller label rename lands automatically in pod labels + Service selectors; auto per-release SA named by fullnameOverride; automount defaults false (ntfy/blocky/blocky-ui explicit `false` kept as documentation); no `rawResources`/legacy SA shapes anywhere; schema validation does NOT reject unknown top-level keys (negative control `totallyUnknownKey` renders!) — the honest check stayed surface-based, not render-only.

⚠ **M5 additions beyond plan:** blocky-ui observability artifacts were raw copies of blocky's (same `metadata.name` in the same namespace, `blocky` selectors) AND are **not wired** into either base kustomization (orphan files — no live VMProbe in ns blocky). Fixed in place per plan (blocky-ui-probe/-scrape with blocky-ui selectors), still dormant; wiring them is a separate decision. live census: `kubectl -n blocky get vmprobe,vmservicescrape` = none.

⚠ **M9 delivered:** ADR-085 count/keda corrections (six→five, keda uses `keda-oci-chart`, recreation count = three live).

⚠ **M8:** `scripts/check-values-subset.sh` (stdlib regex scan; roots apps/clusters/infrastructure; fails closed if the denominator is empty) wired as a GATE job in `.forgejo/workflows/pr-gate.yaml`; doctrine `docs/conventions/app-template-values-subset.md`. Guard: baseline OK 5/0; negative test (injected `networkpolicies:`) FAILs as designed; chart's `networkpolicies` schema (real, `type: cilium|ciliumClusterwide`) confirmed in the vendored schema.

**Verification evidence (M1-M6, M9):** kustomize full gate **PASS 133 / FAIL 8 / SKIP 3** — failure set byte-identical to recorded baseline; kubeconform full gate **18 FAIL** — failure list set-identical to main (temp archive diff, zero NEW); check-adr PASS (6/6 over 87 files); yamllint no NEW warnings on touched files (baseline counts match); scrape-labels check has 1 pre-existing SIGNAL failure (same on main).

**Delivery strategy recorded:** `ask-on-risk`, chained per workload. Authored changed lines vs base d023d8d6 (excluding the 418 KB vendored schema and task docs): 276 additions + 2512 deletions (deletions dominated by the stale 3.7.3 values.yaml replacement) → under the ~400 authored-line budget with the deletion caveat noted explicitly here. **Slice boundaries:** commits `b95a85d6` (task doc), `911abda6` (slice 1: M1+M2+M8), `802a4072` (atuin M3), `562685da` (runner M3+M6), `e226fd58` (blocky+blocky-ui M3+M5 — one atomic unit: the `{}` catch-alls are only safe to tighten together), `542dc4b4` (M9 docs).

**BLOCKED (next):** M7 live applies + M10 L6. Cause: pre-existing live incident (not caused by this branch) — `ExternalSecret/cert-manager/cert-manager-secrets` `SecretSyncedError: could not get secret data from provider` (key `k8s/cert-manager/desec`, created today 21:05Z by the payload-contract reland) → layer-02 health-check loops (3m timeouts, retries every 1m since ≥21:32Z) → layers 03/04/05 gated → no Helm-release reconciliation for the branch once pushed. Also observed: `external-secrets` operator 60 restarts /9h, webhook 3942 restarts (last 2m14s ago).
