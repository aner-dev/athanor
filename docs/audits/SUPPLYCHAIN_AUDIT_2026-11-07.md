# SUPPLYCHAIN_AUDIT 2026-11-07 — Pack SC (first run, vs cosign-graduation)

Method: `.agents/skills/documentation-audit/SKILL.md` + `packs/supplychain.md` — two-pass over SC IDs only.
Branch: `feat/cosign-graduation` @ `025151d2`, merged to `main` via #331 (T0 record + T1 verify job trial-gated); L6 standby posture included (keyless PARKED on negative ROI). Runner was down at audit time (MODO LOCAL): trial logs, red-team full loop, T8 clock PENDING — every live-dependent row is capped at `unverifiable`.
Read-only: no audited config/guide/skill edited; key names only; `gt auth token` never run.

## Pass 1 → Pass 2 table

| ID | Question | Documented? | Evidence (exact quote, file:line) | Verify | Gap severity | Remediation |
|----|----------|-------------|-----------------------------------|--------|--------------|-------------|
| SC-S1 | Signature coverage (every step)? | partial | `odd/tasks/cosign-graduation.md` S4: "T2 SIGNAL trial signs `:SHA` + `:latest` … SBOM attest trial (`:289-318`)" | verified (trial coverage real; publish-step coverage unproven) | High | State exact covered steps + what is NOT covered (promotion/deploy). |
| SC-S2 | Sign-by-tag? | yes (admitted as dup) | `odd/tasks/cosign-graduation.md` L2: "`:latest` sig is duplicate coverage" + T1: "`:latest`-only verify proves nothing extra" | verified (repo signs tag at `src-build-verify.yaml:279`) | Critical | Keep the admission next to the signing job; add red-team rule (tag-moved-under-valid-sig must fail). |
| SC-S3 | Long-lived keys? | yes (debt named) | `odd/tasks/cosign-graduation.md` T2: "Key story closed via the static-key-hygiene branch — org secret only, rotation runbook executed once, old-key sig rejected" | unverifiable (no rotation log observed; runner down) | Critical | Attach rotation evidence (names only) or mark PENDING with owner/trigger. Blocks PASS. |
| SC-S4 | Tlog/TSA posture? | yes | `odd/tasks/cosign-graduation.md` T3: "CLOSED as tlog-off risk-accepted in writing … verifiers carry `--insecure-ignore-tlog`" | verified (flag present in authored verify job) | Critical | None on posture; keep migration debt (cosign v3) in SC-G1. |
| SC-S5 | SLSA level? | partial | `odd/tasks/cosign-graduation.md` T5a: "today only spdxjson is attested … BEHIND T4-keyless … static key = self-attestation, unreachable L2" | verified (claim matches `src-build-verify.yaml:289-318`) | High | Emit + sign provenance (custom buildType URI) then gate via `--policy`; until then state L1-max. |
| SC-S6 | Downstream verify before deploy? | partial | `odd/tasks/cosign-graduation.md` T1: "gate uses `--key <pub>` + `$IMG@$DIGEST` (never tag)" but job is "trial-gated" | unverifiable (no green trial log) | Critical | Green trial logs 2wks + red-team run; until then NO enforcement flip. Blocks PASS. |
| SC-S7 | Admission policy? | no | none — T7: "branch-protection required-check … PENDING"; L3 records `main` protection EMPTY | unverifiable | Blocking | Define enforcement point + required-check config (API output, names only) before any flip. Fails audit alone. |
| SC-S8 | CI-pass binding? | partial | `odd/tasks/cosign-graduation.md` T6: "publish/verify requires the test-job success artifact, not mere job order" (not yet built) | unverifiable | High | Build in-toto-lite binding; evidence: test-skipped run blocked from publish. |
| SC-H1 | Intent + ROI vs NOT deploying? | partial | `odd/tasks/cosign-graduation.md` Objective: "promote signature verification to an enforcing GATE, one criterion at a time" — ROI-vs-absent + learning-curve hours: no passage | verified (objective real; ROI absent) | High | One paragraph: ROI of GATE vs verify-only + hours/month to operate. |
| SC-H2 | Manual verify command? | partial | T1 names flags (`--key <pub>`, `$IMG@$DIGEST`, `--insecure-ignore-tlog`) but no single copy-paste command with expected output | verified (flags real) | High | Add exact command + expected payload-digest-match output. |
| SC-H3 | Override procedure? | no | none — no blocked-update override recipe in plan or pipeline docs | unverifiable | High | Document snippet + file + review rule. |
| SC-H4 | Escalation on broken deploy? | no | none for signing lane | unverifiable | High | Adopt revert-first + diagnose-on-`main` pointer. |
| SC-H5 | Key ceremony? | partial | Constraints: "key material never in git, never printed (`/tmp/cosign.key`, 600, `rm -f`)" — rotation runbook referenced but not quoted | unverifiable | Critical | Quote ceremony (who mints, scopes, rotation, verify-by-effect) names-only. Blocks PASS. |
| SC-H6 | Learning curve + demand? | no | none | unverifiable | Medium | Estimate hours/month for operator + new-dev onboarding. |
| SC-H7 | Human guide usage+arch? | partial | `odd/tasks/cosign-graduation.md` + `docs/conventions/src-image-pipeline.md` explain trial/keyless split functionally; low-level mechanics flagged CORE-only (T0/T3/T5) | verified | High | Promote to a short guide or declare plan+conventions sufficient with reason. |
| SC-A1 | Verify-fail debug path? | no | none — no checklist in plan/skill/guides | unverifiable | High | Add logs→changelog→pin/patch→disable→re-arm checklist. |
| SC-A2 | Arming vs merging? | yes | T1/T7: "trial-gated `continue-on-error: true`" per-T flip "only with its evidence"; "a red trial never blocks the pipeline until its T is accepted" | verified | none | — |
| SC-A3 | New ecosystem procedure? | no | none for new attestation/manager lane | unverifiable | Medium | 4-step checklist ending at CNP egress review. |
| SC-A4 | Credential boundary? | yes | Constraints: "Secrets: names only … key material never in git, never printed, never in agent-accessible files" | verified | none | — |
| SC-A5 | Noise guardrails? | yes | Constraints: "Each T flips only its own `continue-on-error`; a red trial never blocks" + T8 stability gate | verified | none | — |
| SC-A6 | Skills/testing required? | partial | Testing named per-T (trial logs, red-team, L3 flag-compat GREEN on cosign 2.4.1) but no skill requirement statement | verified | High | State skills (none new) + per-T test evidence rule. |
| SC-G1 | Out-of-scope + keyless entry price? | yes | L2/L6: "keyless becomes its own costed project (private Fulcio + CT log, cosign >= 2.6.0, `--trusted-root`, runner egress/CNP, Fulcio ca-cert)" + L6 PARKED with revisit triggers | verified | none | — |
| SC-G2 | Limitations? | yes | T0: "Public Fulcio impossible (no allow-list entry + LAN issuer undiscoverable)"; "hand-push outside pipeline out-of-scope-by-decision" | verified | none | — |
| SC-G3 | Deviation docs per unmet standard? | partial | T3 has written risk-accept; SC-S3/S6/S7 PENDING without dated owner/trigger in one appendix | verified | Critical | Deviation appendix (one entry per PENDING: reason + plan + owner/trigger). Blocks PASS. |
| SC-G4 | Known failures? | no | none recorded (expected pre-enforcement) | unverifiable | Medium | Stub "none recorded pre-enforcement; populate on first incident" + owner. |
| SC-G5 | Stale-doc risks? | partial | L3 records MODO LOCAL + runner-blocked states; trial-vs-enforced wording present in T1/T7 | verified | High | Keep per-T evidence states current; re-stamp on runner recovery. |
| SC-G6 | Over-engineering answer? | partial | Keyless-deferred + no-Kyverno non-goal + digest-pin anchor stated; verify-only alternative (upstream public-good-instance + CI SIGNAL) not compared with numbers | verified | High | One paragraph: self-hosted cost vs verify-only + upstream; why the chosen path. |

## Counts

27 rows: clean 8; open 19 — **Blocking 1** (SC-S7), **Critical 4** (SC-S3, SC-S6, SC-H5, SC-G3), **High 10**, **Medium 3**.

## Verdict: FAIL (expected pre-enforcement)

Per DoD (all Critical+High answered; contradicted/unverifiable on Critical/High = FAIL): the posture is honestly trial-gated (T0/T3 closed, flags deliberate, L3 flag-compat GREEN), but SC-S7 has no admission point, SC-S3/SC-H5 lack observed ceremony evidence, SC-S6 lacks green trial logs, and SC-G3 lacks a dated deviation appendix. Correct next step is NOT enforcement — it is the T1/T2/T4 trial evidence on runner recovery plus the three docs (verify command, override recipe, debug checklist). Keyless stays PARKED per L6 triggers.

## Top-3 remediations (severity × effort)

1. **Deviation appendix** (Critical, small): one section per PENDING (SC-S3/S6/S7/S8): reason + plan + owner + trigger (runner recovery). Unblocks DoD framing.
2. **Operator trio** (High, small): exact verify command (SC-H2), override recipe (SC-H3), debug checklist (SC-A1). All additive, no repo risk.
3. **Key ceremony record** (Critical, human): rotation runbook executed once, old-key sig rejected, verify-by-effect (names only). Closes SC-S3/SC-H5 together.
