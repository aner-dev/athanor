# ODD Standard: app-template single source + subset enforcement (first Upgrade Protocol run)

**Route:** gentle-orchestrator in a dedicated worktree (branch `feat/app-template-standard`, base = current `main` HEAD at launch).
**Authorized by:** user 2026-10-05 (skill `app-template-workload` written; this lane is its first live run + proof).
**Launch gate:** L1→L4 baseline recorded; proceed when touched overlays build green + zero NEW failures vs baseline (scoped-gate doctrine).
**TDD:** disabled (manifests + skill). Verification = commands below, not tests.
**Delivery strategy:** 3 work-unit commits (A atuin migration, B subset enforcement sweep, C skill + snippet landing with the protocol exercised). Conventional commits only, no attribution.
**Scope constraint:** app-template users + skill files ONLY. No native-chart values redesigns, no CRD policy changes (Gate A lane), no Gateway/CNP edits, no secret reads (names only). AGENTS.md + opencode.json untouched.
**Reference:** skill `.opencode/skills/app-template-workload/SKILL.md` (subset table + Upgrade Protocol); pinned shared OCI repo (`infrastructure/controllers/core/system/app-template/base/repository-oci.yaml`, tag `3.7.3`); ADR-065 (runtime lookup, no vendoring); ADR-009 (OCI-first).

## Step 0 — verify inputs (do NOT skip)

1. Version split still live: `rg -n "version: 3.2.1|tag: .3.7.3." apps/atuin/base/helm-release.yaml infrastructure/controllers/core/system/app-template/base/repository-oci.yaml` (expected: atuin inline 3.2.1 via HelmRepository bjw-s; shared OCI 3.7.3).
2. User list complete: 5 app-template HelmReleases (atuin, ntfy, blocky, blocky-ui, forgejo-runner) — `rg -l "app-template" --glob 'helm-release.yaml' apps/ infrastructure/`.
3. ntfy duplication unresolved: `apps/observability/ntfy/base/` contains BOTH `deployment.yaml`/`server.yaml` AND app-template `helm-release.yaml` — Step 0 must classify (legacy shadow vs intentional split) BEFORE phase B touches ntfy. If ambiguous, SKIP ntfy with a named follow-up instead of deleting live manifests.
4. Schema available: `helm show values` / pulled `values.schema.json` at 3.7.3 for subset verification (network to GHCR required at authoring time — same requirement Flux already has at deploy).

If step 0 shows atuin already migrated upstream, STOP and report instead of re-doing.

## A — migrate atuin to single source + single version (the proof)

1. `apps/atuin/base/helm-release.yaml`: HelmRepository bjw-s inline `3.2.1` → shared `chartRef` OCI at `3.7.3` (follow forgejo-runner/ntfy shape, not atuin's legacy shape).
2. Re-validate atuin values against the 3.7.3 schema (subset keys only; drop anything the schema rejects, report it).
3. `kustomize build` + kubeconform on atuin base; L2 delta zero-new.
4. Commit: `feat(app-template): migrate atuin to shared OCI source and single version`.

## B — subset enforcement sweep (skill applied to all 5 users)

1. For each of the 5 HelmReleases, enforce the skill subset table: required keys present with SSOT classes, NEVER keys absent (ingress/route/networkpolicies/serviceMonitor/rawResources/secrets), probes real (no theater).
2. storageClass audit inside the sweep: every persistence class must exist in `storage-classes.yaml` (the bare-`longhorn` class of rot is the reference failure — none must remain).
3. ntfy duplication ONLY if Step 0 classified it unambiguously; otherwise the named follow-up stands.
4. Commit: `feat(app-template): enforce values subset across all users`.

## C — land skill + snippet (with the protocol exercised, not just written)

1. Commit `.opencode/skills/app-template-workload/` (SKILL.md incl. Upgrade Protocol + `assets/app-template-baseline.json`) — written against 3.7.3, proven by phases A–B in THIS lane (not aspirational).
2. Record the exercised diff (if any) between skill-as-written and skill-as-needed: update the files, never leave known drift.
3. Commit: `feat(skills): land app-template-workload standard with baseline snippet`.

## Acceptance criteria

- Single source + single version: `rg -n "bjw-s$|3.2.1" --glob 'helm-release.yaml' apps/ infrastructure/` zero hits (HelmRepository path gone, no stragglers).
- All 5 users build green (kustomize + kubeconform); zero NEW L2 failures vs baseline.
- kube-linter: no new findings on touched files.
- Skill + snippet committed and consistent with the migrated manifests (spot-check: every snippet default exists in at least one live file).
- 3 work-unit commits with the messages above.
- Follow-ups (NOT this task): ntfy duplication IF skipped; native-chart values redesigns; CRD policy lane (Gate A); Gap C baseline skill reuse of this subset table.
