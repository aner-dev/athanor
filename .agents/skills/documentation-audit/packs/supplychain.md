# Pack SC — Supply-chain / signing (src lane)

Scope: homelab repo only. Audits the **documentation** of supply-chain/signing (cosign, SLSA provenance, Flux verify posture), not its code. Method: parent `documentation-audit` two-pass claim extraction (extract quotable passage per ID → verify against repo reality). Never invent a row — every row traces to one SC ID below.

Name note: Pack S is reserved for Storage (`SKILL.md`). This pack is **SC** (supply-chain). Do not rename.

Severity: **Critical** = supply-chain or safety boundary; **High** = operator or agent blocked without the answer; **Medium** = friction/noise; **Low** = polish. **Blocking** = fails the audit on its own (stronger than Critical). `[ext]` = unverified imported claim, never a repo fact.

## Source documents (read all before Pass 1)

1. `.forgejo/workflows/src-build-verify.yaml` (T2 trial, verify job, flags).
2. `docs/conventions/src-image-pipeline.md` (T2 trial, T4 keyless follow-up).
3. `docs/conventions/image-cli-standard.md` (verify posture).
4. `odd/tasks/cosign-graduation.md` (T0–T8 criteria + evidence states, L6 standby).
5. `odd/tasks/src-image-pipeline.md` (push-proof, close-out, signing debt).
6. `infrastructure/crds/system/storage-classes/storage-classes.yaml` + `priority-classes.yaml` (envelope SSOT, B-rows reference only).
7. Upstream `[ext]`: CNCF secure-supply-chain assessment; OWASP DevSecOps artifact-signing (SLSA L1–L3, 5 anti-patterns); sigstore cosign verifying docs; in-toto layout/verify docs; Flux `OCIRepository` verify semantics.

## Known repo reality (re-verify in Pass 2, never trust)

- Signs `:SHA` + `:latest` **tag** (`src-build-verify.yaml:279`); `--tlog-upload=false` (`:278`); long-lived `COSIGN_PRIVATE_KEY` (`:174`); verify job trial-gated, carries `--insecure-ignore-tlog` while T3 tlog-off.
- cosign 2.4.1 (`mise.toml`); no OIDC issuer for Fulcio, no Rekor egress, no in-cluster trust root (keyless = PARKED costed follow-up per cosign-graduation L6).
- Flux `verify` unsupported-by-choice; digest pin + Image-Automation is the trust anchor.

### SC-S. Standards (config must comply)

| ID | Question | Severity |
|----|----------|----------|
| SC-S1 | Which steps does the signature cover (build → attest → publish)? Is "sign every pipeline step" answered or is coverage partial? | High |
| SC-S2 | Is sign-by-tag present (e.g. signing `:latest` as independent coverage)? Tag-signed rows are duplicates, not coverage — documented or gap? | Critical |
| SC-S3 | Long-lived keys in use? Key story closed (rotation runbook executed, old-key sig rejected) or documented debt with owner + trigger? | Critical |
| SC-S4 | Transparency log / TSA posture: tlog-on, tlog-off risk-accepted in writing, or silent? Verifiers carry the matching `--insecure-ignore-tlog` flag deliberately? | Critical |
| SC-S5 | SLSA level claimed (L0/L1/L2/L3)? Provenance emitted + signed (buildType URI, builder/`workflow_ref`, externalParameters)? Gate verifies via `--policy` (CUE/Rego)? Static-key self-attestation is NOT L2 — stated? | High |
| SC-S6 | Can a downstream consumer verify what it ingests before deploy (Flux `spec.verify`, `cosign verify --key <pub> $IMG@$DIGEST`, identity regexp + issuer + digest)? No-verify-by-choice is a documented decision, not silence? | Critical |
| SC-S7 | Admission policy exists (no admission = anti-pattern)? What blocks an unverified artifact from promotion? | Blocking |
| SC-S8 | CI-pass binding: does publish/verify require the test-success artifact (job dependency / layout link), not mere job order? Test-skipped run blocked from publish? | High |

### SC-H. Human guide (operator needs)

| ID | Question | Severity |
|----|----------|----------|
| SC-H1 | Where is the Deployment Intent (stateless?/data-source?/canonical?/exposure?/core-intent-one-line) + functional intent + ROI vs NOT deploying? | High |
| SC-H2 | Exact manual verify command (digest, not tag) + expected output? | High |
| SC-H3 | Exact override procedure for a blocked update (snippet + file + review rule)? | High |
| SC-H4 | Escalation when a signed artifact breaks deploy (revert + reconcile? forward-fix? who decides)? | High |
| SC-H5 | Key ceremony (who mints, scopes, rotation, verify-by-effect, what proves green)? Names only, never values. | Critical |
| SC-H6 | Learning curve + workload demand: what must a new dev know to operate this (hours/month estimate)? | Medium |
| SC-H7 | Human guide `.md` for usage + architectural explanation exists (functional/architectural level, low-level mechanical second precedence except CORE fixes)? | High |

### SC-A. Agentic guide (agent needs)

| ID | Question | Severity |
|----|----------|----------|
| SC-A1 | Verify-fail debug path: logs → changelog → pin/patch → disable-package recipe → re-arm rule? | High |
| SC-A2 | Arming vs merging boundary (trial-gated `continue-on-error` vs required check; what counts as arming)? | Critical |
| SC-A3 | New ecosystem / new attestation type procedure (config + grouping + required-checks + CNP egress review)? | Medium |
| SC-A4 | Credential boundary: what the agent must never do (mint/print keys, `gt auth token`, pull pubkey value)? Where stated? | Critical |
| SC-A5 | Noise guardrails (trial-only until adopted, no push to merged bot branch, merge order, trial duration)? | Medium |
| SC-A6 | Which agentic skills are required (or none with reason)? Testing required (what asserts verify/Rekor/root-rotation, RED/GREEN observed)? | High |

### SC-G. Gaps & fixes (docs must admit)

| ID | Question | Severity |
|----|----------|----------|
| SC-G1 | Explicit out-of-scope list (e.g. keyless PARKED as costed project with entry price: private Fulcio + CT log + cosign>=2.6.0 + `--trusted-root` + egress/CNP + ca-cert; revisit triggers)? | High |
| SC-G2 | Known limitations (unsupported managers/attestation types, Flux-verify boundary, LAN-issuer undiscoverability)? | Medium |
| SC-G3 | Every unmet standard (SC-S2/S3/S4/S6 absences): deviation documented with reason + remediation plan + owner/trigger, or gap? | Critical |
| SC-G4 | `Known failures` section (updates that broke before, cause + fix)? Absent = gap (Medium until first incident, then High). | Medium |
| SC-G5 | Stale-doc risks: does any guide describe pre-adoption state as current (trial vs enforced, `:latest` coverage claims)? Each = Freshness gap. | High |
| SC-G6 | Over-engineering answer: why self-hosted vs `cosign verify` + upstream public-good-instance + CI SIGNAL? What simpler alternative was discarded and why? | High |

## Boundaries (never cross)

- Read-only audit: never edits audited configs/guides/skills — reports gaps with remediations.
- Never mint, print, or derive secret values; key/pubkey names only.
- forgejo canonical; no pushes/PRs from the audit itself.
- `[ext]` premises stay labeled until verified against primary sources; repo reality wins.
- No new skill/agent/CI job/validator in this pack (over-engineering guard). Unskippable enforcement belongs to a future extension-layer gate (`pi.on tool_call block:true`), never to this questionnaire.
