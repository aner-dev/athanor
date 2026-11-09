# Scorecard replication (local/FOSS equivalents)

Status: near-100% replicable in substance — Code-Review, Contributors, and CII-Best-Practices are N/A-by-design (single operator, private homelab); 3 small gaps remain (SBOM attach path, SECURITY.md, webhook-secret audit).

## WHY

OpenSSF Scorecard runs against platform APIs (GitHub/GitLab/Azure) this Forgejo host does not expose, so it cannot run natively here. Its 20 checks are individually reproducible with pure FOSS/local means (rg scans, CI jobs, repo files, admin-run CLIs), which is what this page records. A GitHub-mirror Scorecard run is rejected: this repo is mirror-only toward GitHub (Forgejo canonical), mirrors sync post-merge only, a mirror score could never gate PRs, and it would score low-by-design for a single operator (Code-Review/Contributors).

Fact checks (2026-11-05, read-only): `LICENSE.md` exists, `SECURITY.md` absent — confirmed; `renovate.json` exists at root — confirmed; every `uses:` in `.forgejo/workflows/` is the vendored in-repo action `forgejo_admin/athanor/.forgejo/actions/checkout@main` — confirmed via `rg -n "uses:"`; `docs/conventions/src-image-pipeline.md` (digest-pin MUSTs, cosign T2 SIGNAL trial, oras 1.3.4 attach path) — confirmed. No corrections needed.

## Per-check mapping

| Check | Risk | Local equivalent | Status | Evidence |
|---|---|---|---|---|
| Binary-Artifacts | High | IaC repo, no binaries; `find` ELF/`.pyc` scan (propose folding into token-hygiene scan) | SATISFIED | `find . -type f \( -name '*.pyc' -o -name '*.o' \)` CLEAN (admin-run) |
| Branch-Protection | High | base-integrity GATE + GPG-signed commits in CI, plus proposed Job B branch-protection-audit as permanent SIGNAL (server-side drift) | SATISFIED+AUDIT | `scripts/check-base-integrity.sh --base forgejo/main --all`; see `odd/tasks/testing.md` L4 |
| CI-Tests | Low | pr-gate runs on every PR; assert it stays a required check via the same branch-rule audit | SATISFIED | `.forgejo/workflows/pr-gate.yaml` |
| CII-Best-Practices | Low | Private homelab, not distributed OSS; badge enrollment possible but valueless | N-A-BY-DESIGN | n/a — private single-operator repo, no downstream consumers |
| Code-Review | High | Single operator; Scorecard's own docs admit infeasibility; human merges every PR | N-A-BY-DESIGN | Accepted like prowler FAILs; every merge is human-approved |
| Contributors | Low | Single operator | N-A-BY-DESIGN | n/a — one human operator by design |
| Dangerous-Workflow | Critical | No `pull_request_target`/`workflow_run`+checkout pattern, all `uses:` vendored; extend Job A with rg for context interpolation in `run:` blocks | SATISFIED (+1 hardening) | `rg -n "uses:" .forgejo/workflows/` all vendored |
| Dependency-Update-Tool | High | `renovate.json` + self-hosted Renovate CronJob `platform=forgejo` (skill renovate) | SATISFIED | `renovate.json` |
| Fuzzing | Medium | No fuzzable first-party attack surface today | N-A WITH TRIGGER | Revisit if a parser/service lands in `src/` |
| License | Low | `LICENSE.md` at root | SATISFIED | `LICENSE.md` |
| Maintained | High | Daily-operated homelab; insight-only check | SATISFIED | Daily ops cadence; commit history |
| Packaging | Medium | OCI images published via image-pipeline to `registry.athanor.local`; Scorecard detection is GitHub-only (detection gap, not substance gap) | SATISFIED-IN-SUBSTANCE | `docs/conventions/src-image-pipeline.md` |
| Pinned-Dependencies | Medium | Containerfile stages digest-pinned (MUST); workflows use only vendored in-repo actions | SATISFIED | `docs/conventions/src-image-pipeline.md`; `rg -n "uses:" .forgejo/workflows/` |
| SAST | Medium | kube-linter SIGNAL every PR + trivy fs-scan trial; CodeQL-for-YAML N/A | SATISFIED-IN-SPIRIT | `.forgejo/workflows/pr-gate.yaml` (kube-linter); trivy trial |
| SBOM | Medium | None emitted today | GAP-WITH-PATH | oras attach post-T2/T3 + SLSA-L1 work, see testing log L3 |
| Security-Policy | Medium | No `SECURITY.md` | GAP-TRIVIAL | One small doc in platform lane; do NOT create it here |
| Signed-Releases | High | cosign T2 SIGNAL trial signs `:SHA`+`:latest`; continuous pinning, no GitHub releases | PARTIAL-VIA-TRIAL | Path: graduate T2; `docs/conventions/src-image-pipeline.md` |
| Token-Permissions | High | Forgejo ignores `permissions:` (WIP forgejo#13079); Job A asserts absence + read-only jobs | VACUOUS+HELD | `.forgejo/workflows/pr-gate.yaml` (no `permissions:` blocks by policy) |
| Vulnerabilities | High | trivy config+image admin-run CLEAN evidence + Renovate on the dep side; direct OSV scan optional | SUBSTANTIALLY-COVERED | trivy admin-run CLEAN; `renovate.json` |
| Webhooks | Critical | Audit webhook secrets via API names-only (notification-controller Providers + Forgejo webhooks inventory) | AUDIT-TODO | `flux get alert-providers -A` (names only); Forgejo webhooks inventory pending |

## Gaps

Exactly three follow-ups, all owning lane: **platform**:

1. SBOM: oras attach post-T2/T3 + SLSA-L1 work (see testing log L3).
2. `SECURITY.md`: one small doc in the platform lane (out of scope for this file).
3. Webhook audit: notification-controller Providers + Forgejo webhooks inventory, secret names only — never print values.

## Discarded option: GitHub-mirror Scorecard run (rejected 2026-11-05)

Benefit: official score + badge with zero implementation effort (all 20 checks in one run). Costs: (1) mirror-only policy — canonical remote is Forgejo, GitHub is a backup mirror; (2) post-merge only — mirrors sync after merge, so it could never gate a PR, only comment ex post; (3) score low-by-design — Code-Review + Contributors fail for a single operator, so the badge would misrepresent a healthy repo; (4) split-brain CI — a second CI home outside the Forgejo gate file. Verdict: rejected. Revisit only as an explicit portfolio/badge decision with eyes open, never as engineering.
