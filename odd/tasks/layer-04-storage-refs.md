# ODD Fix: layer-04-configs dangling storage refs (unblock layer-05)

**Route:** user-executed in a FRESH worktree cut from current `main` HEAD (NOT from `feat/headscale` — this breakage lives on main; verify with `git log --oneline -1 main` at start).
**Authorized by:** user 2026-10-10 (L6 headscale found `layer-04-configs` False blocking `layer-05-apps`, hence blocking headscale app adoption post-merge).
**Launch gate:** Step 0 reproduced (exact local build failure matches live KS status). Proceed only then.
**TDD:** disabled (manifests). Verification = commands below; no L6 needed (no new workload — green build + Flux going Ready IS the proof).
**Delivery strategy:** 1 work-unit commit. Conventional commit only, no attribution, no push (publishing stays human-owned).
**Delegation mandate (user executes, scouts optional):** if subagents are used, coordinator writes ZERO edits before parallel scouts return file:line evidence; scouts return evidence only. If executed directly, work inline and record the fallback here.
**Scope constraint:** retire the dangling refs in `infrastructure/configs/storage/kustomization.yaml` (and parent wiring ONLY if the dir ends up empty — verify with `rg` first) so layer-04 builds green. Explicitly OUT: dissolving layer-04 / repointing layer-05 `dependsOn` (that is an ADR-010 decision touching every app — separate proposal, not this fix), openwrt (README-only future), grafana placement (`feat/grafana` already moves it to `apps/`), secret values, AGENTS.md + opencode.json.
**Reference:** moves `170da51` (storageclasses → layer-01) and `b3c145e` (priority-classes → layer-01) left the refs behind; content verified alive at `infrastructure/crds/system/storage-classes/` + `priority-classes.yaml`. Live symptom: `layer-04-configs` False (`storage-classes/: no such file or directory`) cascading `layer-05-apps` False via `dependsOn`.

## Step 0 — reproduce first (do NOT skip)

1. Fresh worktree from main HEAD; record the base hash here. Tree clean, no other track owns `infrastructure/configs/`.
2. Run `kustomize build infrastructure/configs` locally and capture the EXACT failure. Open puzzle, do not assume: main has NO root `kustomization.yaml` under `infrastructure/configs/` (verified via `git ls-tree`), yet the live error shows accumulation from `./storage` — read the real error before deciding the fix shape (missing root kust vs stale refs vs both).
3. Check the grafana-merge state: if `feat/grafana` already merged, `infrastructure/configs/observability/grafana/` is gone and layer-04 is even thinner — the fix stays the same, record it.
4. `rg -rn "configs/storage" --glob '!*.md'` repo-wide: if anything besides Flux `path: ./infrastructure/configs` references the storage dir, STOP and report instead of deleting.
5. If Step 0 contradicts any assumption above (different error, extra owners, content actually needed), STOP and report — do not invent the fix.

## U1 — retire dangling refs, green the layer

1. Minimal fix per Step-0 evidence: remove the stale `./storage-classes/` + `priority-classes.yaml` entries (content lives in layer-01 since `170da51`/`b3c145e`); if `storage/` ends up with no resources, remove the dir AND any parent reference to it (only if Step-04 found none besides Flux path). Keep the change to dangling refs — do not "improve" READMEs, openwrt, or anything else in the tree.
2. Verify: `kustomize build infrastructure/configs` succeeds; `kubeconform -strict` 0 invalid on the rendered bundle (Flux/CRD kinds skipped offline per doctrine); `scripts/check-adr.sh` PASS (no ADR touched, confirm clean).
3. L6-lite (needs kubeconfig, never blind): after merge, `flux get kustomization layer-04-configs layer-05-apps` both True at the new revision. If layer-05 stays False for a DIFFERENT reason, report it as a new finding — do not expand scope to fix it here.
4. Commit: `fix(layer-04): retire dangling storage refs blocking layer-05`.

## Acceptance criteria

- `kustomize build infrastructure/configs` green locally; kubeconform 0 invalid.
- No file outside `infrastructure/configs/storage/` touched (plus parent wiring ONLY if Step-04 allowed it — the diff must show it).
- 1 work-unit commit with the message above, no attribution, unpushed.
- Follow-ups (NOT this task): dissolving layer-04 entirely (ADR-010 amendment), openwrt deployment, grafana placement remainder.
