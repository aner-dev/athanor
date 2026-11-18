# Athanor cybersecurity — agentic guide

Briefing for any agent that must explain, operate, or extend the security harness. Read top to bottom before touching anything; the human guide (`human-guide.md`) is the didactic companion.

## 1. Map — file → role → command

| File | Role | Command that proves it |
|------|------|------------------------|
| `docs/testing/security-cadence.md` | Decided cadence: order of operations, OWASP K01–K10 map, what runs when | read-only |
| `docs/security/index.md` | Curated sources: standards, production practices + why, single-node numbers | read-only |
| `docs/security/human-guide.md` | Didactic end-to-end + hirer Q&A + demo script | walk it with the human |
| `docs/conventions/website-exposure.md` | Exposure split (public/private) + per-exposure checklist + cadence | `rg -l "external-gateway" apps/` census |
| `docs/conventions/verifier-registry.md` | Every verifier + its blind spot (the column that matters most) | read-only; extend with any new checker |
| `.forgejo/workflows/pr-gate.yaml` | CI jobs: `lint-signal`, `kernel-range-signal`, `trivy-config-signal` (in review) | `bash scripts/validate-yaml.sh` after edits |
| `scripts/check-kernel-range.sh` | Host-kernel CVE version-check (proxy: measures the machine it runs on) | `mise exec -- bash scripts/check-kernel-range.sh` |
| `scripts/check-trivy-config.sh` | `trivy config` HIGH+CRITICAL over `apps/` vs accepted baseline | `mise exec -- bash scripts/check-trivy-config.sh` |
| `tests/security/kernel-range.yaml` | Vulnerable ranges + accepted node kernel | read-only |
| `tests/security/trivy-config-accepted.yaml` | Accepted misconfigs with reasons (DS-0002, KSV-0053) | NEW = fix-or-accept, STALE = prune |
| `tests/scripts/test-check-*.sh` | Fixtures-only tests incl. RED probes (unaccepted input exits 1) | `bash tests/scripts/test-check-trivy-config.sh` |
| `docs/research/cve-2026-98432-audit.md` | Pilot CVE audit + URL-to-report triage schema (§6) | read-only |
| `docs/research/cybersecurity-host-operations.md` | PENDING host work (kernel, sysctl, retest order) — **do not execute** | read-only, never act |

## 2. Operating commands (exact, copy-paste)

```bash
mise exec -- bash scripts/check-trivy-config.sh --sarif /tmp/tc.sarif   # SIGNAL over apps/
bash tests/scripts/test-check-trivy-config.sh                          # 9/9 incl. RED + STALE probes
mise exec -- bash scripts/check-kernel-range.sh                        # proxy reading (CI runner kernel)
bash scripts/validate-yaml.sh                                          # after any workflow edit (report-only, exit 0)
shellcheck scripts/check-*.sh tests/scripts/test-check-*.sh            # after any script edit
mise exec -- trivy config --severity HIGH,CRITICAL apps/                # raw trial rerun
mise exec -- uv tool install --python 3.13 prowler                     # on RBAC trigger only, then:
prowler kubernetes --output-directory /tmp/prowler-out --output-formats csv
```

## 3. Triggers — when to run what

- **Every PR:** kube-linter SIGNAL runs itself. Path-gated SIGNALs run only if their scope changed; schedule runs them nightly regardless.
- **Pre-exposure change** (new public site, CNP/route/tunnel edit): remind the human to admin-run `trivy config` + `kubescape scan framework nsa` on the slice. Never run these as CI.
- **RBAC incident / workload with own RBAC:** propose prowler with the recipe above, on the affected namespace. Never pin it, never gate on it.
- **Revisit triggers** (2nd public site · 3+ dynamic workloads · 2 admitted-bad-deploys · agents bypassing CI): this is the ONLY condition to re-open gates/operators. Quote it; do not re-litigate without one.

## 4. Prohibitions (hard)

1. **No cluster access from CI** (`pr-gate.yaml:41`). No kubeconfig, no `flux diff`, no apply in workflows. Ever.
2. **PENDING host is read-only.** Never `sysctl`, update, or reboot the node; an empty/refused read is not a measurement. Host work needs explicit per-operation authorization.
3. **No secret values.** Name `Secret` `.data` keys, never print or derive them. ESO contract first, payload never in chat.
4. **No new GATE without baseline + trial.** A checker with no baseline mechanism ships as SIGNAL (`continue-on-error: true`). Promotion is a separate slice with trial evidence — never a flag flip in passing.
5. **No operators without a trigger.** No trivy-operator, kubescape-operator, Tetragon/Falco, Kyverno/Gatekeeper installs. Cite cost + the single-node I/O precedent.
6. **Branch types are load-bearing.** CI changes go in `ci/` branches, docs in `docs/`; docs-only exception to the testing contract is declared by the author with the pasted diff, never self-decided by a runner.
7. **Stale worktrees lie.** If `check-base-integrity.sh --all` says behind, verify tooling/skill currency against `forgejo/main` before executing repo tooling.

## 5. How to explain it to the human (lesson order)

1. Exposure split (public/private, no middle lane) — 2 minutes, one diagram-worth of words.
2. Order of operations (table in human-guide Part 2) — tools serve the order.
3. Cadence table — what runs when, and the blocking column (all No).
4. Red by design — the three findings, each: risk, reason, owner, close-path.
5. Demo — run the 5 read-only commands, narrate outputs.
6. Hirer prep — walk `human-guide.md` Parts 1–6 aloud; use the Checklist as the exam.

## 6. Status at time of writing

- Merged: `kernel-range-signal` (#585 + fix #589) — SIGNAL proxy for CVE-2026-98432.
- Merged (#594, `ef28afdba`): `trivy-config-signal` — 183 targets, 2 accepted HIGHs, fixtures 9/9, shellcheck clean, RED+GREEN proven on real data; post-merge deep test on `forgejo/main` green (fixtures, checker, SARIF, validate-yaml, CI-mirror).
- PENDING (operator decision, never agent-executed): host kernel update + reboot.
- Deferred behind triggers: gates promotion, cosign, runtime operators, policy engines.

## 7. If you change this harness

One contract, one verifier; every registry row states its blind spot; fixtures test asserts the RED case; docs and baseline land with the behavior in one work-unit (~400 lines); leave `Risk: …` on the change and the next step named.
