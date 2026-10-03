# ODD Feature: yayamlls as Extended Layer-1 YAML Validation (pilot, NO enforcement)

## Objective
Pilot `yayamlls` (Go language server, K8s+Flux native) as schema validation over SOURCE YAML files, complementing `yamllint` (syntax-only) in layer 1. Catch schema errors (bad apiVersion, misspelled fields, malformed CRDs) before the render cycle instead of waiting for layer 3.

## Problem
Layer 1 today is syntax-only (yamllint). Schema errors surface only at layer 3 (kubeconform over rendered bundles), late in the cycle.

## Why
If yayamlls' `validate` CLI shares the LSP's apiVersion+kind resolution, real schema errors get caught strictly earlier with zero gate risk (report-only). If not pinnable or not same-resolution, STOP with evidence.

## Scope
- IN: mise pin research + lock (W1), NEW `scripts/validate-yaml.sh` advisory wrapper (W2), full-tree findings + scratch-copy seed matrix (W3), GO/NO-GO synthesis (W4).
- OUT (explicit non-goals): no enforcement (layer 1 stays advisory, exit 0 always); no layers 2/3 script changes; no CI pipeline changes; no version bumps of existing tools; no secrets handling changes.

## Constraints
- Inspect before mutating. Stay inside this repo. No secret values printed; never read *secret*/*credential*/*key* files.
- Conventional commits, no AI attribution. Work inside provided worktree; never run worktree switch/merge/remove.
- Record base HEAD at start; do not merge/sync branches mid-task.
- Seed test in SCRATCH COPY only, never the repo tree. Zero invented findings — every cite needs file+line.

## Authorized scope
- `mise.toml`, `mise.lock` (W1 only)
- `scripts/validate-yaml.sh` NEW (W2 only; no existing layer-1 script to extend — create it, do not alter layer semantics)
- `odd/tasks/` (this tracker)
- Everything else READ-ONLY.

## Base verification (2026-10-03, HEAD df3dee6, branch feat/validation-yayamls, clean tree)
Mapper confirmed (read-only, skill_resolution: none):
- `.yamllint` EXISTS (57 lines; line-length 120/warning; ignores .git/.forgejo/mirrors/infrastructure/crds/tofu vendor/charts/templates).
- `scripts/validate-kubeconform.sh` EXISTS (exec, 106 lines; single-bundle design; `-skip=VMProbe,VMSingle`; `-ignore-missing-schemas` covers FluxInstance, CiliumGatewayClassConfig; headscale mentions only in `scripts/sync_schemas.sh:46-48`).
- `schemas/` EXISTS (31 JSON, 12 group subdirs, datree-like `<group>/<kind>_<version>.json` layout).
- `mise.toml` (170 lines, 28 tools) + `mise.lock` (303 lines, linux-x64 only, lean) + `docs/conventions/tooling-mise.md` (71 lines; exact-pin default, `latest` only leaf CLIs with PR justification) ALL EXIST.
- `flux2 = "2.9.5"` pin EXISTS; `flux plugin` docs/mentions: none in docs//scripts/ (only unrelated Longhorn/cni-plugins hits) — for context only, not this task. Non-blocking gap.
- yamllint absent from `mise.toml` (resolves from GLOBAL config) — confirmed, out of scope.
- Prior session note (HEAD a26d885, baseline absent) is STALE — current HEAD df3dee6 contains the full baseline. Proceeding.

## Route declaration
- Route: delegated direct (mapping trigger fired: base verification needed 6 files → delegated one narrow mapper; writer trigger will fire for W2 harness + W1 pin if both touch ≥2 non-trivial files → one bounded writer).
- Triggers never select SDD; no SDD artifacts created.

## TDD
- Resolved mode: OFF/unknown. Source: no `sdd-init/homelab` record in memory; no test runner configured for shell harness. Ordinary functional checks apply (bash -n, script run exit-0 proof, `mise install --locked`), not RED/GREEN. Never invoke sdd-init to determine ODD TDD.

## Delivery
- Strategy: `ask-on-risk` (default). Forecast: <100 authored lines (mise pin ~2 + lock + ~60-line harness + tracker) — well under 400 budget. Single work-unit commit per unit; harness/config/lock never mixed. No chained PR expected.

## Tasks
- [x] T0 — Base verification (mapper, read-only). Evidence: this doc's Base verification section.
- [x] W1.1 — Research yayamlls mise pinnability. Evidence: pinnable YES via `github:home-operations/yayamlls`; NOT in mise core registry nor aqua registry; owner corrected to `home-operations` (not radiated-impresario guess). Latest stable 0.3.2 (verified `mise ls-remote` tail).
- [x] W1.2 — Exact pin + lock + offline verify. Evidence: commit `22c6786 chore(tools): pin yayamlls 0.3.2 via github backend` (mise.toml:34 + mise.lock linux-x64 entry with checksum/URL); `mise x ... -- yayamlls --version` → `0.3.2 (0b2b0df...)` exit 0; bare `mise install --locked` exit 1 SOLELY on pre-existing global `~/.config/mise/config.toml` @latest tools (documented exception, out of scope).
- [x] W1.3 — `validate` CLI shares LSP apiVersion+kind resolution. Evidence: parent-verified README quotes — "`yayamlls validate` (alias `lint`) validates files for CI or ad-hoc checks, resolving schemas exactly as the editor does" + "resolving schemas the same way the server does (modeline, .yayamlls.yaml globs, catalog, Kubernetes auto-detect)". PREMISE-TRUE, no STOP. Open Q for W3: default schema source is `k8s-schemas.home-operations.com` (404s skipped), not the datree catalog layer 3 uses — harness stays raw `validate` without `--render`.
- [x] W2.1 — Create `scripts/validate-yaml.sh`. Evidence: commit `e302294 feat(scripts): add report-only layer-1 yaml harness` (1 file, 254 lines, 100755); `bash -n` OK; smoke `clusters` exit 0 (16 files, yamllint 13 warnings/yayamlls clean); findings-path `apps/atuin` exit 0 despite validator exit 1 (valid=12 invalid=1 findings=5); `--bogus` exit 2 (only allowed nonzero); JSON envelope kind Report/schema.plugin.fluxcd.io/v1beta1 mirrors flux-schema shape. Parent spot-check: `./scripts/validate-yaml.sh clusters` exit=0, summary valid=16 invalid=0. Early signal noted for W3: full-tree ~190 finding lines (namespaceSelector in CNPs + vendored-chart noise).
- [x] W3.1 — Full-tree run + classification. Evidence: `./scripts/validate-yaml.sh` exit 0, 441 files, yamllint 0 errors/762 warnings (all style), yayamlls valid=421 invalid=20 findings=54 in 10 classes: A namespaceSelector×10 LAYER3-WOULD-CATCH (kubeconform INVALID proven) | B missing-terms×33 MISSED (vendored schema passes — yayamlls-side divergence, likely false positives) | C kustomization resources-null×2 MISSED-structural (gate never feeds kustomization.yaml) | D CNPG retentionPolicy×1 LAYER3-WOULD-CATCH (proven) | E deployment indent×1 LAYER3-WOULD-CATCH (proven; parent confirmed `containers:` at deployment.yaml:16 under pod-spec, not template.spec) | F !reference annotation×1 MISSED (kubeconform Valid) | G ${NAMESPACE} matchLabels×1 MISSED-structural (no kustomization.yaml — build discovery never renders it) | H values.schema.json×1 MISSED-advisory | I VMSingle×2 MISSED (gate -skip list) | J CRD mis-schematized×2 MISSED + harness prune-glob bug (`*/infrastructure/crds/*` never matches relative paths — follow-up, not this pilot).
- [x] W3.2 — Scratch-only seed matrix (/tmp/opencode/yayamls-seeds/, --root at scratch). S1 wrong-apiVersion: yamllint MISS / yayamlls MISS / layer-3 MISS (Skipped, -ignore-missing-schemas) — dead-apiVersion hole in BOTH layers. S2 misspelled `spec.replicass`: yamllint MISS / yayamlls CATCH 6:3 exit 1 (parent reproduced verbatim) / layer-3 CATCH exit 1 — strictly-earlier win. S3 malformed Flux (interval int + bogusField): yamllint MISS / yayamlls PARTIAL (interval caught, bogusField silent) / layer-3 PARTIAL (same split — vendored schema permits unknown root fields). Zero blocked cells, zero invented findings.
- [x] W4.1 — Orchestrator verdict (synthesized inline, never delegated): **GO**. Pinned ✓ (22c6786) + true positives on real files ✓ (A/D/E proven, E parent-confirmed) + strictly-earlier ≥1 class ✓ (S2 seed; structural MISSED classes C/F/G/I strictly stronger). STOP — enforcement is a separate explicitly-authorized task, never implied. Follow-ups for that task: schema-source divergence triage (class B), prune-glob fix, portable yayamlls config, root-additionalProperties audit (S3 bogusField), dead-apiVersion hole (S1).

## Acceptance criteria
- `mise install --locked` green (or pre-existing global-only failure documented).
- Seed matrix recorded with file+line cites. Zero invented findings.
- `git status --porcelain` shows only intended files. Commits granular per work unit.

## Rollback
- Harness: `git checkout -- scripts/validate-yaml.sh`. mise tools: `git checkout -- mise.toml mise.lock`.

## Progress
- 2026-10-03: T0 done. Base HEAD df3dee6 recorded. Next: W1.1 research (delegated direct).
- 2026-10-03: W1 done (pin 22c6786, premise TRUE). Next: W2.1 harness (one bounded writer).
- 2026-10-03: W2 done (harness e302294, exit-0 proven). Next: W3 value proof (one bounded worker, scratch-copy only).
- 2026-10-03: W3 done + W4 verdict GO (all three gate conditions hold; evidence above). Pilot COMPLETE. Next: report; enforcement needs separate authorization.
