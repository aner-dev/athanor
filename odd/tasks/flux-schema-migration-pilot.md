# Flux Schema Migration Pilot — Report-Only Tracker

## Objective
Pilot `flux schema` (Flux CLI plugin) as a layer-3 validation candidate ALONGSIDE kubeconform. Prove or disprove its value with evidence. NO cutover in this task.

## Problem
Layer-3 validation relies solely on kubeconform with vendored schemas. Assumed flux-schema capabilities (CEL evaluation, built-in + ecosystem catalogs, kustomize-native builds, .fluxschema.yml config, JSON reports, SOPS-aware) are unverified in this repo. Value vs risk is unknown.

## Why
Decide with evidence whether a future cutover is justified, without destabilizing the current failing gate (kubeconform stays authoritative).

## Scope
- W1: pinned installation via mise (exact pin + lean linux-x64 lock, `mise install --locked` offline).
- W2: report-only harness `scripts/validate-fluxschema.sh` (always exit 0) + `.fluxschema.yml` (pinned catalog, seeded VMProbe/VMSingle skips).
- W3: coverage matrix, 6 parallel read-only explores (flux, gateway, cilium, victoriametrics, cnpg+headscale+misc, cert-manager+ESO).
- W4: findings comparison, both validators over full tree, delta classification with file+line cites.
- W5: GO/NO-GO gate (orchestrator-only verdict).

## Non-Goals (explicitly OUT)
- No cutover (kubeconform stays the failing gate; flux-schema is signal, not gate).
- No deletion of schemas/ (vendored lines stay until a GO gate, separate task).
- No CI pipeline changes (Forgejo Actions untouched).
- No version bumps of existing tools. No secrets handling changes.
- No redesign of the kubeconform single-invocation loop (speed solved).

## Scope expansion (user-authorized 2026-10-03, "fixes plus ecosystem wiring")
- Fix F1 (`infrastructure/.../cloudnative-pg/base/networking/cnp.yaml:17-18`) + F2 (`.../metrics-db-vmsingle.yaml:31`) manifests.
- Wire `ecosystem` as second `schemaLocation` in `.fluxschema.yml`, drop `VMProbe`/`VMSingle` skips, fix stale FluxInstance comment. No gate flip, no deletions, no other manifest changes.
- Re-run both validators over the full tree and classify the residual delta vs the FSP-4 baseline.

## Base (locked)
- Branch: `pilot/flux-schema-migration`
- Base HEAD at rebase: `695403c7f76de54d441e569f0c2ef95d86a71539`
- Prior base `a26d885` lacked `scripts/validate-kubeconform.sh` + `schemas/` (lived on `docs/foundation` as `d835e7f`/`eaa196d`); human rebased to `695403c` on 2026-10-03, W2/W4 unblocked.
- Rule: do not merge/sync branches mid-task. Do not switch/remove worktrees.

## Authorized scope (this task touches nothing else without asking)
- `mise.toml`, `mise.lock` (W1 only, done)
- `scripts/validate-fluxschema.sh`, `.fluxschema.yml` (W2 only, done; plus FSP-7 ecosystem wiring, user-authorized)
- `odd/tasks/` (this tracker)
- FSP-6 (user-authorized 2026-10-03): the two fix manifests ONLY — `infrastructure/controllers/extended/storage/cloudnative-pg/base/networking/cnp.yaml` (F1) and `infrastructure/controllers/extended/observability/victoriametrics/base/observability/databases/metrics-db-vmsingle.yaml` (F2)
- Everything else is READ-ONLY.

## Constraints (from AGENTS.md, mandatory)
- Inspect before mutating. Stay inside this repo.
- Ask before destructive operations. Never print secret values; never read `*secret*`/`*credential*`/`*key*` files (also never `.sops.yaml`, `.teller.yaml`).
- Conventional commits, no AI attribution. Work inside the provided worktree; never run worktree switch/merge/remove commands.
- Labels: Kustomization is SSOT (ADR-045). Cilium namespace-prefixed matchLabels (ADR-040). 4-bucket taxonomy (ADR-047). ADR-007 pathing.
- docs/conventions/tooling-mise.md referenced in task brief but missing in-tree (verified 2026-10-03); mise.toml `[settings] lockfile=true` + `lockfile_platforms=["linux-x64"]` is the operative convention — any new tool MUST be pinnable or STOP.

## TDD mode (resolved)
- Resolved: DISABLED. Source: `sdd-init/homelab` (no-runner fallback, zero supported project markers).
- Runner: none. Verify via manifest/infra-level checks (render/plan/dry-run), not red-green.
- Forward mode + source + runner on every implementation delegation.

## Applicable checks (per task + repo)
- `mise install --locked` green (or pre-existing global-only failure documented).
- Both validators ran full tree; counters recorded (PASS/FAIL/SKIP each).
- `git status --porcelain` shows only intended files.
- Validation per repo table: `apps/<name>/` → `kustomize build apps/<name>/production`; `clusters/athanor/` → `flux build kustomization`; any YAML → `kubeconform -strict`; Cilium policies → `kubectl apply --dry-run=server -f` only if cluster reachable.
- ~400 authored changed lines per ODD task is advisory-only planning heuristic (additions + deletions, generated excluded); never a cap, stop, split trigger, or RDD trigger. Never game lines (no whitespace/comment deletion, no minify, no artificial split, tests+docs stay with behavior).

## Delivery strategy
- Strategy: `ask-on-risk` (default). Forecast: W1 (mise.toml + lock) + W2 (harness + config) + tracker — well under 400 authored lines; single-PR shape expected, no chained-PR planning needed unless W4 evidence expands scope (it must not — cutover is separate task).
- Running count from work-unit commits; record slice boundaries if strategy changes.
- Skills resolved: `work-unit-commits` (`/home/aner/.config/opencode/skills/work-unit-commits/SKILL.md`) for commit splitting. No Cilium-policy skill needed (no CNP design in this pilot). Registry: `.atl/skill-registry.md` (2026-10-03).

## Execution model
- Free-tier routing: `Task` subagent type `explore` fails on `opencode/*-free`; fan-out MUST use `general` with `opencode/muse-spark-1.3-contributor-free`. Recorded from `odd/tasks/adr-055-close-plan.md`.
- Models cached from `opencode.json`: `gentle-orchestrator` = `opencode/muse-spark-1.3-contributor-free` (authoritative); `general` same; `small_model` = `opencode/mimo-v2.6-flash-free`.
- RDD: ON (global on, clone-local unset, verified 2026-10-03). Writer runs parent-authorized Verification in foreground and reports `<command>: <observed result>`; native review is the independent check. Passive candidates need only structural readback. Parent spot-checks one reported command before delivery.
- One writer at a time in this worktree; no parallel writers. Per-action workers (tests/builds/validators) are fresh and do not change route. Direct + delegated work never creates SDD artifacts.

## Checklist
- [x] FSP-1 (W1) — Pinned installation: `github:fluxcd/flux-schema = "0.15.0"` via mise `github:` backend (no aqua coverage, verified `mise ls-remote aqua:fluxcd/flux-schema` miss). Commit `3249832`, lock carries sha256 + github-attestations. `mise install --locked` repo-scoped green; bare run has 68 pre-existing global-only failures identical on base. Binary `flux-schema version 0.15.0`. Route: delegated direct. Evidence: mise.toml:34, mise.lock:567+, install log 6.6s.
- [x] FSP-2 (W2) — Report-only harness: `scripts/validate-fluxschema.sh` (same roots apps/clusters/infrastructure, stdin bundle, ALWAYS exit 0) + `.fluxschema.yml` (mise pin IS catalog pin for 0.15.0, VMProbe/VMSingle seeded, skipMissingSchemas parity). Commit `aa9509e` (188 insertions). Full tree: 107 overlays → 939 docs (429 valid / 0 invalid / 510 schema-skipped). Failure + missing-binary probes both exit 0. Route: delegated direct.
- [x] FSP-3 (W3) — Coverage matrix: 6/6 read-only `general` explores complete, zero writes (tree clean). Synthesis: default covers flux kinds (except HelmRelease v2beta1 linkding) + FluxInstance (comment stale); gateway 4/5 vendored-but-unwired, ReferenceGrant v1beta1 missing everywhere; cilium 5 + GCC — all 6 cilium kinds (incl. GCC v2alpha1) ecosystem-covered, none default; VM all 10 ecosystem-covered, none default (VMProbe×21 + VMSingle×1 live, skips correct-for-default but removable); CNPG/snapshot/headscale all default-miss (Cluster + VSClass vendored-but-unwired; ScheduledBackup, VolumeSnapshot, Headscale/User missing); cert/ESO 4/4 ecosystem-covered, none default (v1beta1 ESO×2 missing). Cross-cutting: Headscale/User missing EVERYWHERE (only kind with no coverage path); GCC ecosystem-covered; VMUser×1 unvendored/ecosystem-untested; helmb typo (velero) latent bug; v1beta1 drifts (linkding HR, 2 ESO). Steady state 510/939 SKIP — per-kind decisions, not global. Route: delegated direct (mapping).
- [x] FSP-4 (W4) — Findings comparison: kubeconform 939 resources (808 valid / 6 invalid / 125 skipped, 9m48s) vs flux-schema 939 docs (429 valid / 0 invalid / 510 skipped, 10.7s, exit 0). Cross-tab: parity 474 (389 valid + 85 skip); D1 40 CRDs flux-valid/kube-skip; D2 419 kube-valid/flux-skip (wiring gap, default-only); D3 1 unique doc kube-invalid/flux-skip. (a) CEL-exclusive true hits: 1 confirmed — F2 VMSingle retentionPeriod "3m"→"3M" (metrics-db-vmsingle.yaml:31, ecosystem RC=1, upstream VM issue #10181). (b) False positives: 0 either side. F1 kube-exclusive true hit flux misses twice: cnp.yaml:17-18 port/protocol split (missing port, API server would reject; ecosystem also passes it — under-constrained). W3 corrections: ReferenceGrant v1beta1 + TCPRoute v1alpha2 default-VALID; VMUser + VSClass + ScheduledBackup + VolumeSnapshot ecosystem-VALID (VMUser/helmb/v1beta1-ESO bundle-external). Both hits verified in-tree by orchestrator. Route: delegated direct per-action worker, zero repo writes (tree clean).
- [x] FSP-5 (W5) — Gate verdict (orchestrator-only, never delegated): GO. Pinned ✓ (0.15.0 + sha256 lock + offline green); zero blocking false positives ✓ (0 FP either side, all flags real); ≥1 confirmed CEL-exclusive hit ✓ (F2 retentionPeriod, file+line + upstream rule). Caveat carried into plan: F1 proves flux (default AND ecosystem) misses a real Cilium defect kubeconform catches — cutover plan phases scope around Cilium strictness and requires F1+F2 fixes + re-run before any gate flip. Cutover is a separate explicitly-authorized task, never implied. STOP after presenting plan.
- [x] FSP-6 — Fix F1+F2 manifests: `2249c23` merged cnp.yaml port/protocol into one entry; `3619827` VMSingle "3m"→"3M" (one line each, nothing else). Route: delegated direct writer with design-cilium-policy + work-unit-commits.
- [x] FSP-7 — Ecosystem wiring: `ac863c2` added `ecosystem` after `default`, omitted `skipKind` (optional), fixed stale FluxInstance comment, kept `skipMissingSchemas: true`. One work-unit commit.
- [x] FSP-8 — Re-run + residual delta: kubeconform 939 docs → **814 valid / 0 invalid / 125 skipped** (36s, +6/-6 vs baseline); flux-schema → **PASS 929 / FAIL 6 / SKIP 4** (16.5s, exit 0; valid +500, schema-skip -506). VMProbe 73 valid, CNP 115 valid, Headscale 4 still SKIP. The 6 flux FAILs share one root cause — **F3 (new, adjudicated below)**: ecosystem VMSingle `retentionPeriod` pattern `^[0-9]+(h|d|w|y)?$` rejects runtime-correct `"3M"` (metrics-db-vmsingle.yaml:31, 6 rendered dupes). Adjudication: runtime truth wins — keep `"3M"`, record as known upstream schema gap (month unit missing); FAILs are accepted report-only signal, NOT a revert trigger. Follow-up resolved: upstream issue filed as VictoriaMetrics/operator#2693, fixed by PR #2713 (merge `c198a49`, 2026-10-09; pattern now `^[0-9]+(h|d|w|y|M)?$` on VMSingle/VMCluster/VLSingle/VLCluster/VTSingle/VTCluster). No published release yet (latest v0.75.0, 2026-09-25): once v0.76.x ships, re-run `scripts/validate-fluxschema.sh` and expect the 6 FAILs to clear. Do NOT remove kubeconform's `-skip VMSingle` then — that skip is unrelated (stale CRDs-catalog rejects `spec.extraEnvs[].valueFrom`). Zero invented findings; tree verified (only tracker dirt was this update itself).

## Verification before reporting
- `mise install --locked` green (or pre-existing global-only failure documented).
- Both validators ran full tree; counters recorded (PASS/FAIL/SKIP each).
- `git status --porcelain` shows only intended files.
- Commits granular per work unit; docs/config/lock never mixed with experimental harness files.

## Rollback
- Harness + config: `git checkout -- scripts/validate-fluxschema.sh .fluxschema.yml`. Mise tools: `git checkout -- mise.toml mise.lock`.

## Progress
- 2026-10-03: base verified at `695403c`, tracker created, TDD disabled recorded, skills + models cached. Next: launch FSP-1 (W1) bounded writer.
- 2026-10-03: FSP-1 DONE — flux-schema 0.15.0 pinned (`3249832`), offline reinstall green, global-only failures proven pre-existing on base. Next: FSP-2 harness writer.
- 2026-10-03: FSP-2 DONE — harness `aa9509e`, 939 docs (429/0/510), exit-0 probes green. Next: FSP-3 six parallel read-only explores.
- 2026-10-03: FSP-3 DONE — 6/6 matrices, zero writes, tree clean. Next: FSP-4 findings comparison worker.
- 2026-10-03: FSP-4 DONE — counters + cross-tab + F1/F2 verified. Next: FSP-5 orchestrator-only gate.
- 2026-10-03: FSP-5 DONE — verdict GO with Cilium-strictness caveat; plan presented, STOP. No cutover authorized in this task.
- 2026-10-03: user authorized "fixes plus ecosystem wiring" (no gate flip). FSP-6/7/8 DONE — 3 commits (2249c23/3619827/ac863c2), kube 814/0/125, flux 929/6/4 with adjudicated F3 (keep runtime-correct 3M; upstream schema gap). No gate flip, no deletions. Task complete.
- 2026-10-19: F3 follow-up closed upstream — VictoriaMetrics/operator#2693 fixed by #2713 (merge `c198a49`, 2026-10-09), merged but not yet released (latest v0.75.0, 2026-09-25). Next when v0.76.x publishes: re-run `scripts/validate-fluxschema.sh` and expect 6 FAILs → 0. Keep `-skip VMSingle` in kubeconform (different root cause).

## Acceptance criteria
- FSP-1 either lands a pinned flux-schema install verified offline or stops with genuine-attempt evidence.
- FSP-2 harness never fails the build (exit 0) and seeds parity skips.
- FSP-3 six matrices synthesized without any explore writes.
- FSP-4 every hit cites file+line; no invented findings.
- FSP-5 GO/NO-GO with evidence; on GO a cutover plan awaits explicit approval as a separate task.
