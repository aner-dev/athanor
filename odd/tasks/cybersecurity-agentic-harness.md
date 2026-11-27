# feat/cybersecurity-agentic-harness — ODD feature document (Step 0)

Objective: wire the first repo-only slice of the cybersecurity agentic harness: version-check SIGNAL for the host-kernel CVE class (pilot: CVE-2026-98432), SARIF as artifact, no host touch, no cluster access in CI.

Why: image scanners (trivy/kubescape/kube-linter) are blind to host-kernel CVEs; the only real detector is a version-check. Research in `docs/research/cve-2026-98432-audit.md` (§2, §5, §8) + PENDING host ops in `docs/research/cybersecurity-host-operations.md`.

Scope: `docs/testing/security-cadence.md` (§Wire), `docs/conventions/verifier-registry.md`, `scripts/check-kernel-range.sh`, `tests/security/kernel-range.yaml`, `tests/scripts/test-check-kernel-range.sh`, `.forgejo/workflows/pr-gate.yaml` (new SIGNAL job only). Out of scope: host update/reboot (PENDING), prowler Job (S4 later), MCP wiring (S5, host-touch, ADR-076).

Constraints:
- forgejo canonical; no pushes to github/origin mirrors; no PRs against them.
- No secret values; no cluster access from CI (`pr-gate.yaml:41`); single-node outage risk stays untouched.
- SIGNAL only (`continue-on-error: true`); no GATE without baseline (repo doctrine).
- Signed commits `git commit -S -s`, no AI trailers.

Acceptance criteria:
- `scripts/check-kernel-range.sh --baseline tests/security/kernel-range.yaml` exits 1 on in-range (vulnerable) kernel, 0 when fixed; `--sarif` emits one-rule SARIF artifact.
- Fixtures-only test passes; `validate-yaml.sh` passes on touched workflows.
- CI job `kernel-range-signal` runs path-scoped, never blocks, declares itself proxy (measures runner kernel, not node).

Applicable checks: `bash tests/scripts/test-check-kernel-range.sh`, `bash scripts/validate-yaml.sh`, `git status --short`. No L6, no cluster.

TDD: on for the checker (RED: in-range fixture fails, fixed-range passes).

Delivery strategy: direct inline (≤2 areas: scripts/tests + one CI job). Forecast ~200 authored lines, single PR, no slicing.

Route declaration: direct inline for all tasks. No scouts (evidence pre-gathered in research + scout handoff). No independent verifier (no high-risk item: docs + SIGNAL script, reversible).

## Specs

- S1 (docs): wire section in `security-cadence.md` + verifier-registry row naming `kernel-range-signal` as SIGNAL proxy with promotion condition (node-kernel measurement).
- S2 (checker): `scripts/check-kernel-range.sh` with `--baseline <file>` (grandfathered in-range entry, exact-match; NEW = in-range minus baseline) and `--sarif <file>` (rule `kernel-cve-range`); exit 0 clean, 1 NEW in-range, 2 usage error; grep tooling only (no rg, per `check-vocabulary.sh` CI-image rule).
- S3 (CI): `kernel-range-signal` job in `pr-gate.yaml`, path-gated like `toolchain-falsification`, `continue-on-error: true`, writes SARIF to `/tmp/kernel-range.sarif` (no upload — only `checkout` is vendored under `.forgejo/actions/`; /tmp artifact only).

## Tasks

- [x] T1 (S1) — Docs contract: cadence wire section + verifier-registry row + schema pointer to audit §6.
  - Done 2026-11-16 in worktree: `security-cadence.md` §Wire kernel-range SIGNAL (proxy) + registry row (Signal, proxy caveat, promotion condition). Checks: validate-yaml pass. Commit: (this work-unit).
- [x] T2 (S2, S3) — Checker + baseline + fixtures test + CI SIGNAL job with SARIF artifact. Covers S2+S3 (one behavior: version-check as SIGNAL).
  - Done 2026-11-16 in worktree: `scripts/check-kernel-range.sh` (grep/sed/awk/sort only; exit 0 clean/accepted, 1 NEW/STALE, 2 usage; `--sarif` one-rule SARIF), `tests/security/kernel-range.yaml` (CVE-2026-98432 range + accepted 7.1.9-artix1-2, red-by-design PENDING), `tests/scripts/test-check-kernel-range.sh` 8/8 (RED probe: unaccepted vulnerable kernel exits 1), `pr-gate.yaml` `kernel-range-signal` job (path-gated, continue-on-error, no toolchain install). Checks: fixtures test 8/8, shellcheck clean, validate-yaml pass. Commit: (this work-unit).

## Log

- L1 (2026-11-16, user verbatim): "si, abri y ejecuta de punta a punta" (feat authorization; prior: "dejalo como 'cybersecurity host operations.md' como PENDING, no quiero tocar el host." + "feat/cybersecurity-agentic-harness ?" + "o no tenes suficiente info todavia? Scoutea si es asi").
