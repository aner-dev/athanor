# renovate-bot-rationale — ODD feature document

Objective: record why renovate-bot was chosen over dependabot and buddy-bot, plus a minimal pilot pin inventory for this Forgejo-canonical homelab.

Problem: DeepSeek suggested a GitHub-centric CI bot ecosystem. Local reality differs: `renovate.json` is 0 bytes, no `.github/workflows`, CI lives in `.forgejo/workflows/` (pr-gate L2/L3 + openbao guardrail), forgejo is canonical remote, github/codeberg are mirrors.

Why: avoid adopting a bot that cannot open PRs against the canonical remote, and keep the rationale recoverable after interruption.

Scope: read-only inventory + one rationale doc under `docs/guides/ci/`. No bot installation, no PAT creation, no workflow edits in this feature.

Constraints:
- Stay inside this repo; read-only except the two new docs.
- Never read secret values or files matching *secret* *credential* *key*, `.sops.yaml`, `.teller.yaml`.
- forgejo canonical; never push feature work to github/origin mirrors, never open PRs against them.
- Work in provided worktree; no branch switch, no worktree commands (repo worktree rule). Task/doc commits are user decision.

Authorized scope: `odd/tasks/renovate-bot-rationale.md`, `docs/guides/ci/renovate-bot-rationale.md`, Engram mirror `odd/renovate-bot-rationale/tasks`.

Acceptance criteria:
- Rationale doc exists, names the 3 alternatives with verifiable sources and dates.
- Pin inventory lists concrete managers for a minimal pilot (actions, helm, mise, tofu).
- buddy-bot marked unverified with reason, not recommended.

Applicable checks: structural readback of both files (EN artifact language), `git status --short` clean except intended files.

TDD: off. Source: no test runner configured for docs-only feature. Ordinary functional checks only (readback, no invented RED/GREEN).

Delivery strategy: ask-on-risk (default). Forecast ~120 authored lines, well under 400 budget. Single doc, no PR slicing needed.

Route declaration:
- T1 pin inventory: direct inline (thin reads, 3 files + rg). Trigger evidence: bounded read rule, ≤3 files per read, no 4-file mapping needed after prior session context.
- T2 rationale doc: direct inline (single mechanical new file, already-understood content). Writer trigger did not fire (1 non-trivial file).

## Tasks

- [x] T1 — Pin inventory for minimal pilot (route: inline). Evidence: 26 HelmRelease files; `actions/checkout@v4` x6 + `fluxcd/flux2/action@main`; longhorn chart `1.12.0`; cilium OCI tag `1.20.2`; forgejo-runner tag `13.2.0`; 30+ mise tools in `mise.lock`; tofu `required_providers` (tls, gitea/forgejo, vault, kubernetes).
- [x] T2 — Rationale doc (route: inline). Artifact: `docs/guides/ci/renovate-bot-rationale.md`. Status: written, read back.

## Progress

- 2026-10-14: T1 complete (rg evidence above). T2 complete (doc written + read back).
- Engram mirrors: `ci/bot-state`, `ci/bot-comparison` (prior turns) + `odd/renovate-bot-rationale/tasks` (this feature).
- No commits made in this worktree per repo worktree rule (branch switch prohibited in provided worktree). Files left in working tree for user review; commit/PR is user decision under ordinary policy.

## Next step

User reviews `docs/guides/ci/renovate-bot-rationale.md` and decides whether to commit and/or open a `tea` PR against forgejo.
