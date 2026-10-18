# ODD plan: fix/8000-egress-deny merge-close

## Objective

Close the `fix/8000-egress-deny` branch: merge `main` (84fec6e) into HEAD under rule 4,
resolve the single verified content conflict, pass the M3 gates, and produce the
PR-readiness report with corrected disclosures. Push/PR/merge to main are user decisions.

## Why

2026-10-17 review verdict was NOT READY on this branch. This feature doc REPLACES that
review's fix prompt: its conflict count (more than one) and one disclosure ("zero restore
capability") were wrong. Corrected against live evidence captured 2026-10-17:
- exactly ONE content conflict (git merge-tree verified, below);
- a base backup exists and completed at 13:51:20Z — the real gap is the missing
  ScheduledBackup, not "no restore capability".

## Context (verified evidence)

- Branch: `fix/8000-egress-deny`, HEAD c74de9de. Upstream: NONE (M1 gate).
  `git rev-parse @{u}` → `fatal: no upstream configured` (branch is private → rule 4 long-lived
  clause applies: MERGE, never rebase or squash).
- Long-lived clause evidence: branch >5 commits (24 commits since 610aec2), ~2 days old,
  main moved 48 commits (`git rev-list --count 610aec2..main = 48`.
- Note: no local ref `forgejo/main` exists; "main" here is the LOCAL branch at 84fec6e.
  The remote tip requires a fetch — user's call, not ours.
- Conflict surface (git merge-tree --write-tree --name-only HEAD main):
  1 content conflict only:
  - infrastructure/controllers/extended/observability/blackbox-exporter/base/networking/cnp.yaml
- Two auto-merges that still need semantic re-read from disk after the merge:
  - apps/atuin/base/networking/cnp.yaml — must end EQUAL to main's version
    (branch 0d71c77 was redundant).
  - infrastructure/controllers/core/networking/cilium/production/network-policies/
    ccnp-infra-observability-baseline.yaml — main's selectors must survive.
- Untouched by main ⇒ NOT touched here (land via this PR, self-heal T1/T5 live drift):
  cloudnative-pg-cnp.yaml (forgejo ns pin) and local-path-provisioner CNP (SA selector).

## Scope

M1–M5 as authorized 2026-10-17. Prohibited: push, tea PR creation, merge to main, rebase,
force-push, kubectl apply/edit/delete, policy widening, reading secret values. Conventional
commits only, no attribution. The M2 merge commit is authorized — it IS the task; every
other git mutation stays with the user.

## Resolved TDD mode

OFF — this is a GitOps manifest-repair + merge task on an IaC repo; no test-first loop
applies. Verification = M3 gates + L3 overlay diff. Source: ODD default for IaC-only work.

## Delivery strategy

Forecast: small (-conflict lane ~10 lines + doc edit + task docs; well under ~400 lines).
Chosen: single PR (the already-planned tea PR against forgejo). No chained PRs needed.
---

## Tasks

### M1 — Pre-merge evidence

- [x] T-M1-1: `git rev-parse @{u}` FAILS (no upstream = private) — verified above, exit 128.
- [x] T-M1-2: Long-lived rule 4 clause established: branch has 24 commits (>5), age ~2
      days, main moved 48 commits. All verified. Result: MERGE main in; do NOT rebase.
- [x] T-M1-3: Cite rule 4 (docs/conventions/update-strategy.md) explicitly in the merge
      rationale. merge-base 610aec2a.

### M2 — Merge main (merge commit IS authorized)

- [x] T-M2-1: Started `git merge --no-ff main`. Exactly ONE conflict, in
      infrastructure/controllers/extended/observability/blackbox-exporter/base/networking/cnp.yaml
      — as pre-verified.
- [x] T-M2-2: Resolved per authorized semantics; final file checked against BOTH sides:
      only delta vs main = the :9443 cnpg member lane verbatim (comments included); only
      delta vs branch HEAD = main's endpointSelector kept (HEAD's SSOT comment dropped —
      the same SSOT note survives in ccnp-infra-observability-baseline.yaml comments).
      Note: both conflict sides already carried the identical selector line
      (`app.kubernetes.io/name: "prometheus-blackbox-exporter"`); the conflict was
      HEAD's explanatory comment block, resolved to main's (comment-less) selector.
      The :9443 lane was outside the conflict region and stayed intact through the
      merge (re-read from disk post-merge).
- [x] T-M2-3: No conflict beyond that single file — STOP condition not triggered.
- [x] T-M2-4: Auto-merges re-read from disk post-merge:
      - apps/atuin/base/networking/cnp.yaml — byte-identical to main's version
        (`git diff --no-index <(git show main:...) worktree` → no delta). Confirmed.
      - ccnp-infra-observability-baseline.yaml — main's selector renames
        (alias → prometheus-blackbox-exporter, both sites) survive; worktree additionally
        keeps the branch's POD-LABEL SSOT comments; selectors verified live-relevant.
- [x] T-M2-5: Merge completed and committed: b8eb42b
      `Merge branch 'main' into fix/8000-egress-deny` (conventional-style merge message,
      rule 4 evidence + resolution rationale in body, no attribution).
- [x] T-M2-6: Untouched-by-main files left completely alone here (cloudnative-pg-cnp.yaml
      forgejo pin; local-path-provisioner CNP SA selector) — they land on main when this PR
      merges and self-heal the live T1/T5 drift.

### M3 — Post-merge gates

- [x] T-M3-1: ./scripts/validate-yaml.sh → exit 0 (report-only signal, per script design).
- [x] T-M3-2: ./scripts/validate-kustomize.sh (L2) → 133 PASS, 8 FAIL, 3 SKIP(empty).
      DISCLOSURE CORRECTION vs the replaced prompt: L2 is NOT green on the merged tree —
      but the 8 failing paths are content-identical to main (verified: empty
      `git diff main -- <path>` for all 8), so every failure pre-exists on main and NONE
      is a regression from this merge:
      keda/production, keda/base, infrastructure/controllers/extended/system,
      trust-manager (unknown field "spec"), velero/production + velero/base/storage
      (missing/empty kustomization.yaml), cert-manager (unknown field "spec"),
      infrastructure (missing sources/).
- [x] T-M3-3: ./scripts/validate-kubeconform.sh (L3) → 130 PASS, 3 FAIL, 8 SKIP(build),
      3 SKIP(empty). Exit 1 (gate reports failures).
- [x] T-M3-4: L3 gate: EXACTLY the 3 pre-existing main overlays failed —
      apps/linkding/base (CNPG cluster schema: barmanObjectStore retentionPolicy),
      apps/linkding/production (same), infrastructure/controllers/core/security/
      agent-observer/base (ClusterRole "spec" not allowed). Recorded, not fixed.
      Anything-else-check: none — matches the authorized set.

### M4 — PR-readiness report

- [x] T-M4-1: VERIFIED — merge clean (b8eb42b, one conflict as pre-verified); L3 gate
      matches the authorized failure set exactly (see M3); conflict resolutions re-read
      from disk. Doc fix APPLIED to odd/tasks/fix-8000-egress-deny.md T1 line: ns pin is
      COMMITTED but NOT live (live gen 6 egress = {athanor.io/db-engine: postgresql},
      no namespace pin, lastTransition 2026-10-09T20:41:42Z; "live-applied by user 15:19" marked
      as retracted overclaim); no functional impact because ccnp-cnpg-operator-egress
      (live, True) covers it by UNION.
- [x] T-M4-2: BLOCKED items recorded (require the tea PR merged to main first; do NOT
      hand-apply live state — previous hand-applies were reverted by Flux, which is the
      whole defect this branch names):
      - T4: after merge, confirm probe green (no "Probe failed" in
        kubectl logs -n blackbox-exporter --since=10m, VMProbe green). If still red, check
        BOTH sides: this egress lane AND cnpg-system ingress admitting blackbox identity
        on 9443 (two-sided rule — the T1 lesson).
      - T5: local-path-provisioner Running (today: CrashLoopBackOff, 17h, restart counter climbing; live
        CNP gen 7 selects {app: local-path-provisioner} → realizes empty set; provisioner
        cannot read ConfigMap kube-system/local-path-config).
      - T1: forgejo ns pin live on cloudnative-pg-cnp (gen moves off 6).
- [x] T-M4-3: Disclosures for PR body recorded below and included in the readiness
      report (corrected against live evidence):
      - Backups: base backup EXISTS, PHASE=completed — backup/forgejo-db-20261017105115,
        s3://athanor-backups/forgejo/forgejo-db/base/20261017T135116/data.tar (46.58 MiB);
        firstRecoverabilityPoint=2026-10-17T13:51:18Z. DO NOT write "zero restore
        capability" (true at 13:44Z, false at 13:51Z). Real gap = missing ScheduledBackup
        (no recurring backup, no retention owner) → follow-up.
      - rustfs: RECURRING 500 InternalError "Io error: Object name invalid:
        athanor-backups/forgejo//forgejo-db/" (empty path segment — double slash).
        Two bursts in 2h: 13:51:20–24Z (x5, path .../forgejo-db/base/) and
        14:42:57–58Z (x3, server-root .../forgejo-db/), ~51-min cadence = CNPG
        backup maintenance loop. ROOT CAUSE (db log 13:51:24Z, after "Completed
        barman-cloud-backup backupName=forgejo-db-20261017105115" + "Applying
        backup retention policy"): "Error invoking barman-cloud-backup-delete" —
        ListObjectsV2 on the double-slash path, 4 retries, InternalError,
        exit status 4. It IS a client-side path-join bug (destinationPath
        trailing slash + explicit "/" join), NOT a transient. IMPACT: 30d
        retention pruning is DEAD — old backups are never pruned. Backups
        themselves work: base backup COMPLETED (base/20261017T135116/, restore
        point barman_20261017T135116, firstRecoverabilityPoint 13:51:18Z,
        46.58 MiB), WAL archive green. Latent pre-rotation: masked by the
        AKID-slash parse failure (every request 400'd before object-name
        validation); surfaced by the T3 credential fix. Not caused by this
        branch (barman-cloud-tools). Verification note: listing the malformed
        path itself returns 500, so "0 forgejo// matches" proves nothing about
        objects; the valid-path listing shows base/20261017T135116/ exists.
        Follow-up (NOT this branch): fix the path join (candidate: drop the
        trailing slash in spec.backup.barmanObjectStore.destinationPath — verify
        the WAL archive path is unaffected) or track upstream barman-cloud-tools.
      - Kustomization layer-05-apps False (HR forgejo Failed: chart upgrade timeout waiting
        on Deployment InProgress; HR ntfy Failed too). Check post-merge; else follow-up.

### M5 — Follow-up record (user-shell only, DO NOT run here)

- [x] T-M5-1: Recorded below as accepted follow-up; NOT executed here (user shell only).
---

## Verification evidence

- M1: `git rev-parse @{u}` exit 128 (no upstream) as shown in the verified evidence above.
- M2: conflict count from `git merge-tree --write-tree --name-only HEAD main` = 1 content
  conflict (blackbox-exporter cnp.yaml) + 2 auto-merges; per-file hunks re-read from disk
  before staging.
- M3: validate-yaml exit 0; validate-kustomize 133 PASS / 8 FAIL (all 8 pre-existing on
  main, content-identical; no regression) / 3 SKIP(empty); validate-kubeconform L3 =
  exactly the 3 authorized overlays (apps/linkding/base, apps/linkding/production,
  agent-observer/base), 130 PASS. Both gate scripts exit 1 by design when any overlay
  fails; disproportional failures were attributed before judging regression.
- M4 doc fix: odd/tasks/fix-8000-egress-deny.md T1 section corrected — overclaim
  retracted, committed-but-not-live state + UNION coverage recorded.

## Post-merge gate (informational ONLY; NOT a verification gate)

To be run AFTER the user merges to main (or manually re-run) — these are NOT permitted now:

- The two BLOCKED follow-ups (T1/T4/T5) and layer-05-apps/HYR forgejo/ntfy status check.
- Re-run rustfs InternalError recurrence check before any write-up.
- Post-merge smoke: VMProbe green, local-path-provisioner Running, cloudnative-pg-cnp
  generation ≥ 7.

## Follow-up record (M5, accepted, not run here)

`tests/network/zero-trust-smoke.sh --cycle 1 && tests/network/zero-trust-smoke.sh --cycle 2`
— user-shell only. Not run in this session.

## Commit identity evidence

- Merge commit is the authorized mutation; recorded in git log at merge time.
- Doc fix left uncommitted with this work; commits on this branch beyond the
  M2 merge stay with the user (authorized-scope prohibition).

## Progress / next step

- Done: M1 (pre-merge evidence) ✅, M2 (merge b8eb42b + verified resolutions) ✅,
  M3 gates (L3 matches exactly; L2 has 8 pre-existing main failures, no regression) ✅,
  M4 T1 doc fix ✅, M5 follow-up recorded ✅.
- Remaining: M4 BLOCKED items poll only AFTER the user merges the tea PR to main.
- Next human step: push + tea PR creation + merge to main (user decisions).

## M6 — main drift re-merge + ADR renumber (2026-10-18)

Context: after M1-M5 the branch was pushed but no PR was opened yet; main advanced
`84fec6e → 006b23be` (PRs #47/#48) and, in that window, claimed ADR-083 for
node-local consumption via ClusterIP (`b8668c0`), colliding with our ADR-083.

- Declared **shared** before merging: `git rev-parse @{u}` =
  `7111e24933d559d14cde2ae8cb04943541588140` (pushed to forgejo) → rule 4 of
  `docs/conventions/update-strategy.md` → merge main IN, no rebase, no squash.
- Merge `34e8077` (parents `7111e24` + `006b23b`); one textual conflict:
  `docs/adr/INDEX.md` (both sides added an 083 row).
- Resolution: kept main's ADR-083 (node-local) and renumbered ours to **ADR-084** —
  `git mv` to `docs/adr/084-cnpg-operator-egress-clusterwide-contract.md`, title
  updated, and 4 references updated (INDEX row, `ccnp-cloudnative-pg-operator-infrastructure.yaml`
  `(see ADR-084)`, `cloudnative-pg/base/networking/cnp.yaml` `(ADR-084, …)`, and this
  feature's task file). Main's ADR-083 references left untouched (`fix-gateway-403.md`,
  the gateway-L7 TIL, INDEX chain `050 ↔ 083`).
- Gates re-run after resolution: `check-adr.sh` 6/6 PASS (84 files / 83 INDEX rows;
  NNN uniqueness OK); L2 = 133 PASS / 8 FAIL / 3 SKIP(empty); L3 = 130 PASS / 3 FAIL —
  identical sets to the pre-merge baseline, and no failing path appears in our delta vs
  main (`git diff --name-only forgejo/main...HEAD`) → **zero NEW failures**.
- Delta vs main after the merge: 13 files, all ours (084 replaces 083).
- Next human step: push the updated branch + open the tea PR (needs the `athanor` tea
  login re-added; the HTTPS API route was unreachable from the agent shell).
