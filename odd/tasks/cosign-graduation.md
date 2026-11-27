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

- [x] T0 (S1) CLOSED 2026-11-07: keyless viable ONLY vs self-hosted Fulcio — type `ci-provider` + `ci-issuer-metadata` templating `workflow_ref` as SAN; token fetched via `curl` + `--identity-token` (cosign 2.4.1 has no Forgejo ambient provider). Public Fulcio impossible: no allow-list entry for the LAN issuer + LAN issuer undiscoverable. Route was delegated read-only explore (web primary sources + `gt api` version check, names only). Decision record unblocks T2/T3/T5 as below.
- [ ] T1 (S2): Verify pins digest — gate command uses `--key <pub>` + `$IMG@$DIGEST` (never tag), asserts payload digest match, and MUST include `--insecure-ignore-tlog` while T3 is tlog-off. Signing `:latest` is a duplicate sig on one digest, not independent coverage — red-team accordingly (tag moved under a valid sig must fail; `:latest`-only verify proves nothing extra). Verify job authored in `src-build-verify.yaml` (`cosign-verify`, trial-gated per S4). Evidence: trial logs green 2wks + red-team run log — both PENDING (runner down, MODO LOCAL).
- [ ] T2 (S2+S4): Key story closed via the static-key-hygiene branch — org secret only, rotation runbook executed once, old-key sig rejected. (Keyless alternative deferred: it is its own costed project — private Fulcio + CT log, clients must not trust unlogged certs; cosign >= 2.6.0 if private Rekor v2 chosen; `--trusted-root` for verify; runner egress/CNP additions; Fulcio ca-cert for `forgejo.athanor.local`.) Evidence: key file absent from verify job + successful verify log — PENDING (runner down, MODO LOCAL).
- [x] T3 (S2) CLOSED 2026-11-07 as tlog-off risk-accepted in writing: no signing-time proof, no compromise detection, verifiers carry `--insecure-ignore-tlog`, migration debt at cosign v3. Coupling: keyless requires tlog OR RFC3161 TSA — that is the T4-keyless entry price. Evidence: this record + matching verify flags deliberately set (`cosign-verify` carries the flag).
- [ ] T4 (S2): Attestation verified, not just signed — `verify-attestation --type spdxjson` + SBOM predicate hash check alongside sig verify; tampered-SBOM trial rejected. Verify-attestation also carries `--insecure-ignore-tlog` while T3 is tlog-off. Evidence: trial logs — PENDING (runner down, MODO LOCAL).
- [ ] T5a (S2): SLSA provenance emitted + signed — custom buildType URI per image-pipeline refining sub-workflow (new work: today only spdxjson is attested). BEHIND the T4-keyless project: L2 needs the hosted platform (Fulcio SAN = `workflow_ref`@ref) to sign provenance; a shared static key makes L2 self-attestation, unreachable. Evidence: signed provenance attestation on a trial push — PENDING (runner down, MODO LOCAL).
- [ ] T5b (S2): SLSA-L2 gate — verifies provenance fields via `--policy` (CUE/Rego asserting builder/`workflow_ref`, buildType, externalParameters, source ref). BEHIND T5a + T4-keyless. Evidence: one L2 checklist run attached to PR — PENDING. (L1 alone is mistake-catching only — not sufficient to depend on.)
- [ ] T6 (S3): CI-pass binding (in-toto-lite) — publish/verify requires the test-job success artifact (job dependency or layout link), not mere job order. Evidence: test-skipped run blocked from publish.
- [ ] T7 (S2): Enforcement point + failure mode — CI verify job required (not `continue-on-error`) AND trust-anchor doc updated (digest pin remains anchor). Note: `--insecure-ignore-tlog` in a required check is a deliberate documented downgrade (carried from T3 until the Rekor/TSA migration lands). Evidence: branch-protection required-check config (API output, names only) — PENDING (runner down, MODO LOCAL).
- [ ] T8 (S2): Stability — T1–T7 green on consecutive real pushes (10 pushes or 2 weeks) with zero gate-caused rollbacks before any flip. Then flip per criterion with evidence linked. Clock not started — PENDING (runner down, MODO LOCAL).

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

L2: 2026-11-07 — T0 read-only research recorded (EXEC): (1) T0 CLOSED — keyless viable ONLY vs self-hosted Fulcio (`ci-provider` + `ci-issuer-metadata` templating `workflow_ref` as SAN; token via `curl` + `--identity-token`, cosign 2.4.1 has no Forgejo ambient provider); public Fulcio impossible (no allow-list entry + LAN issuer undiscoverable). (2) T3 CLOSED as tlog-off risk-accepted in writing (no signing-time proof, no compromise detection, verifiers carry `--insecure-ignore-tlog`, migration debt at cosign v3); coupling: keyless requires tlog OR RFC3161 TSA = T4-keyless entry price. (3) T2 resolves via static-key-hygiene branch; keyless becomes its own costed project (private Fulcio + CT log, cosign >= 2.6.0 for private Rekor v2, `--trusted-root`, runner egress/CNP, Fulcio ca-cert for `forgejo.athanor.local`). (4) T5 splits into T5a (emit + sign provenance, custom buildType URI) / T5b (gate verifies via `--policy` CUE/Rego), both BEHIND T4-keyless (static key = self-attestation, unreachable L2). (5) T1 gate MUST carry `--insecure-ignore-tlog` while T3 tlog-off; `:latest` sig is duplicate coverage. (6) T7 note: the flag in a required check is a deliberate documented downgrade. T1 verify job authored (`cosign-verify`: separate job, pubkey only via `COSIGN_PUBLIC_KEY` name, `$IMG@$DIGEST`, trial-gated `continue-on-error: true`). Runner-dependent evidence (trial logs, red-team run, T8 stability) explicitly PENDING — runner down, MODO LOCAL; no live cluster probe, no `gt` writes.
Commits: 9bdd908b ci(docs): cosign-graduation T0 record + T1 verify job (trial-gated).

L3: 2026-11-07 — local checks (no CI): (1) flag compat GREEN on pinned cosign 2.4.1: `--insecure-ignore-tlog` exists on `verify` (help:128) and `verify-attestation` (help:107); `--policy` (CUE/Rego) + `--type spdxjson` confirmed — authored gate commands are flag-valid. (2) registry UP for anonymous reads: `crane digest .../portfolio-site:latest` → `sha256:f88bbfc0...` — red-team negative-path verify is runnable from LAN, blocked only on pubkey value (secret store; not pulled — names only). (3) Forgejo API UP (200, Gitea 17.0.1); T7 baseline: `main` protection EMPTY (`you can push: yes`, no required checks) — the T7 flip starts from unprotected. Still strictly runner-blocked: T1/T4/T5a trial logs, red-team full loop, T8 clock.
Commits: ab6c396f docs(odd): cosign-graduation L3 local-check findings (amended 025151d2 with SHA record).

L4: 2026-11-07 — peer session reported CI fixed+merged (#321/#322 LANE-C); verified on `forgejo/main` (970a668c). Human authorized merge+push. Merged main into branch (b8a08a6c, no conflicts); base-integrity PASS (ancestry + tree-drift, 6 ahead / 0 behind). Pushed branch to `forgejo` (explicit refspec, no upstream tracking). Untracked audit artifacts (SUPPLYCHAIN_AUDIT, supplychain-audit-pack) left intact per human decision — not mine, not signed. Note: branch push alone does NOT run the cosign trial — `merge-push`/`cosign-verify` are push-event jobs whose content targets `main`; trial evidence starts at PR merge to main (human decision). Caution: the verify job needs `COSIGN_PUBLIC_KEY` secret to exist before first main-push trial.

L6: 2026-11-09 — posture: keyless project PARKED (ROI negativo como control; triggers de revisit: 2º contribuidor, consumo por terceros, compliance). Lo corrido viaja gratis en SIGNAL; la evidencia de trial se acumula sola en main. Red-team ejecutado read-only desde LAN con pubkey pegada por humano (`~/.cosign/athanor-portfolio.pub` → `/tmp`, borrada tras el run; cero escrituras, cero cluster, ningún tag vigilado movido): R1 control positivo GREEN (`verify --key <real-pub> $IMG@$DIGEST` rc=0, firma `f88bbfc0` válida); R2 control negativo RED esperado (llave efímera local → `no matching signatures: invalid signature`, rc=12 — el check discrimina); R3 flag honesto RED esperado (sin `--insecure-ignore-tlog` → `signature not found in transparency log`, rc=12 — el flag sostiene la verificación, downgrade T3 empírico); R4 tag-independencia (`:latest` y `:3c845f6` resuelven al mismo digest `f88b…`, el gate consume digests); R5 attestation spdxjson firmada EXISTE y verifica GREEN, type-enforcement RED esperado (`--type cyclonedx` → `none matched`, rc=1). Tamper-rejection completo PENDING honesto (re-adjuntar SBOM adulterado exigiría firmar = privada). Postura cajones: (1) SIGNAL gratis se queda; (2) keyless/T5b/T7-flip/T8 PARKED; (3) trial logs llegan solos.
