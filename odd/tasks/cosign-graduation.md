# feat/cosign-graduation — graduate cosign from trial SIGNAL to enforcing GATE

Status: Planned. Branch: `feat/cosign-graduation` (base `forgejo/main@c2445cad`).
Lane: CI/platform — touches `.forgejo/workflows/` + key material. No cluster writes, no k3d lifecycle. Push/PR/merge stay human.

## Objective

Complete the cosign integration (today a SIGNAL-only trial) by promoting signature verification to an enforcing GATE, one graduation criterion at a time, each with its evidence. No criterion flips `continue-on-error` off without its proof.

## Specs

- S1: "racionalizemos esos criterios de graduacion ahora. fetchea CNCF y demas docs y guides y standards en internet para enriquecer el analisis."
- S2: "Parece que 'cosign integration' esta incompleta."
- S3: "cosign NUNCA se relaciona con 'verificar que esto paso CI'? siempre es image-pipeline-based?" (Answered in session: no — cosign is content-agnostic, the pen not the letter; CI-pass semantics come from the verification policy: keyless workload identity + SLSA provenance + in-toto layout + enforcement point. Current key-based, annotation-free, tlog-off use carries minimal semantics.)
- S4 (carried decisions, not re-litigated): T2 SIGNAL trial signs `:SHA` + `:latest` with org-scope key (`src-build-verify.yaml:249-280`, `--tlog-upload=false`); SBOM attest trial (`:289-318`); verify side trial-gated; T4 keyless (Fulcio OIDC + Rekor) is the follow-up; SIGNAL-first house rule (no GATE without stable trial); no-Kyverno/no-Gatekeeper non-goal stands; digest pins + Flux Image-Automation remain the trust anchor; sigstore verification is NOT the pipeline's trust mechanism today (src-image-pipeline L13).

## Constraints

- Secrets: names only in docs/code. Key material never in git, never printed, never in agent-accessible files (established pattern: `/tmp/cosign.key`, 600, `rm -f` after step).
- Each T flips only its own `continue-on-error`; a red trial never blocks the pipeline until its T is accepted with evidence.
- Verifying job and signing job must not share all key material, or separation is theater (in-toto functionary rule).
- Flux automation stays the deploy path; hand-push outside the pipeline is out-of-scope-by-decision (documented, not solved here).
- Commits: `git commit -S -s`, Conventional Commits, no AI trailer.

## Tasks

- [ ] T0 (S1): Resolve the 3 open questions — (a) does Forgejo Actions emit OIDC tokens Fulcio accepts (issuer allow-list + `job_workflow_ref`-style claims), or is T4 blocked on private Fulcio config? (b) private Rekor on a single node (who operates storage/rotation) vs tlog-off risk-accepted in writing — which is cheaper? (c) does the gate verify SLSA provenance itself, or is sig+attestation enough with provenance as a later slice? Route: delegated read-only explore (web primary sources + `gt api` version check, names only). Output: decision record unblocking T2/T3/T5.
- [ ] T1 (S2): Verify pins digest — gate command uses `$IMG@$DIGEST` (never tag), asserts payload digest match; red-team: tag moved under a valid sig must fail. Evidence: trial logs green 2wks + red-team run log.
- [ ] T2 (S2+S4): Key story closed — EITHER static-key hygiene proven (org secret only, rotation runbook executed once, old-key sig rejected) OR T4 keyless landed (Forgejo OIDC→Fulcio; verify via `--certificate-identity-regexp <workflow-ref>` + issuer; no key file in pipeline). Evidence: key file absent from job + successful verify log.
- [ ] T3 (S2): Rekor posture decided — public (metadata accepted), private (deployed, cost named), or tlog-off risk-accepted in writing with replay-acceptance note. Evidence: decision record + matching verify flags deliberately set.
- [ ] T4 (S2): Attestation verified, not just signed — `verify-attestation --type spdxjson` + SBOM predicate hash check alongside sig verify; tampered-SBOM trial rejected. Evidence: trial logs.
- [ ] T5 (S2): SLSA-L2 minimum — provenance present, envelope sig from pinned builder, subject==digest, source+buildType match (custom buildType URI per image-pipeline refining sub-workflow). Evidence: one L2 checklist run attached to PR. (L1 alone is mistake-catching only — not sufficient to depend on.)
- [ ] T6 (S3): CI-pass binding (in-toto-lite) — publish/verify requires the test-job success artifact (job dependency or layout link), not mere job order. Evidence: test-skipped run blocked from publish.
- [ ] T7 (S2): Enforcement point + failure mode — CI verify job required (not `continue-on-error`) AND trust-anchor doc updated (digest pin remains anchor). Evidence: branch-protection required-check config (API output, names only).
- [ ] T8 (S2): Stability — T1–T7 green on consecutive real pushes (10 pushes or 2 weeks) with zero gate-caused rollbacks before any flip. Then flip per criterion with evidence linked.

## Acceptance

- T0 decision record exists and unblocks T2/T3/T5 (no T proceeds on an open question it depends on).
- Each T closes only with its named evidence observed (logs, red-team runs, API outputs — names only).
- `pr-gate.yaml` stays green throughout; every workflow edit passes `scripts/validate-yaml.sh` + branch-name gate.
- Working tree clean except committed slices; SHAs recorded below.

## Checks

- `scripts/validate-yaml.sh` on any workflow edit (Phase 1 + 2).
- `scripts/check-vocabulary.sh` if docs touch canonical terms (green expected).
- `git status` clean except intended; base integrity per `scripts/check-base-integrity.sh --base forgejo/main --all` before any push request.

## Log

L1: 2026-11-05 — operator authorized full flow ("elegi el nombre y crea el worktree, autorizado a todo"); branch `feat/cosign-graduation` created via `wt switch --create feat/cosign-graduation --base forgejo/main` (c2445cad); this plan is commit #1. Curated context: `odd/tasks/testing.md` L3 (SLSA-L1 analysis) + L8 (8-item checklist + scout mw3mnsue sources: sigstore/cosign/SLSA/in-toto docs) + `docs/testing/scorecard-replication.md` (Signed-Releases PARTIAL-VIA-TRIAL) + `docs/conventions/src-image-pipeline.md` (T2 trial, T4 keyless, oras attach path) + `odd/tasks/src-image-pipeline.md` (T2 push-proof GREEN, T4 close-out) + `.forgejo/workflows/src-build-verify.yaml:172-180,249-280,289-318`. Push/PR/merge stay human — "todo" covered creation + commits, not publishing.
Commits: ab9253e4 docs(odd): cosign graduation plan with T0-T8 promotion criteria (plan as commit #1, +53).
