---
name: documentation-audit
description: >
  Trigger: documentation audit, audit docs, documentation gap, question
  set, AUDIT_YYYY-MM-DD, definition of done docs. Documentation-first audit
  for any ODD work: two-pass claim extraction (extract claims from docs,
  verify against repo reality) over generic quality dimensions plus one
  domain claim pack (e.g. Pack R for Renovate). Outputs
  docs/audits/<DOMAIN>_AUDIT_YYYY-MM-DD.md with Question | Documented? |
  Evidence | Gap severity. Read-only — never edits the audited config,
  guides, or skills; never mints tokens, never prints secret values.
license: Apache-2.0
---

# Documentation audit (agnostic core + domain packs)

Scope: homelab repo only. This skill audits the **documentation** of any
integration, not its code. If the docs cannot answer a question a future
agent or human needs to operate, extend, or debug the thing, that is a
**gap**. Read-only: no edits to audited configs, no cluster mutation, no
secret MATERIAL anywhere (`gt auth token` forbidden, ESO names-only).

## Method: two-pass claim extraction (agnostic)

Adopted from the aiskillstore `documentation-audit` pattern (extract →
verify → pattern-expand). The domain pack supplies the question list; the
core supplies the method and scoring. Never invent a domain question —
every row traces to one pack ID.

- **Pass 1 — Extract.** For each question in the active pack, quote the
  exact doc passage that answers it (file:line). No paraphrase counts as
  evidence. A question with no quotable passage is `no`, not `partial`.
- **Pass 2 — Verify.** Check each quoted claim against repo reality
  (config files, manifests, gate jobs, branch vocabulary). Tiers:
  `verified` (claim + repo agree), `contradicted` (doc says X, repo does
  Y), `unverifiable` (claim names something that does not exist yet, e.g.
  an unadopted ODD step). A `contradicted` claim is a gap even when the
  docs "answer" the question.
- **Pattern-expand.** When Pass 2 finds one instance of a failure mode,
  sweep the sibling list for the same shape before scoring.

Score each row against the generic dimensions (GitBook 7 + KemingHe 4,
deduped): Accuracy (Pass 2), Completeness (all pack IDs covered),
Consistency (same value in config vs guide vs skill), Freshness
(pre-adoption prose vs current state), Findability (one hop from the
operator guide), Link integrity, Readability.

## Domain packs

A pack is a question table with stable IDs, severities, source-document
list, and known repo reality. To audit a new domain, append a pack section
below (or a sibling file `packs/<domain>.md` referenced here) — never
fork the core method.

Active packs:

- **Pack R — Renovate-bot** (first pack, full table below).
- *(future packs: Pack C Cilium, Pack S Storage, … — same shape.)*

### How to run any pack

1. Read the pack's source documents (listed in the pack header).
2. Run Pass 1 → Pass 2 → pattern-expand over that pack's IDs only.
3. Write `docs/audits/<DOMAIN>_AUDIT_YYYY-MM-DD.md` (create `docs/audits/`
   if absent). One table, one row per question ID: `ID | Question |
   Documented? (yes/no/partial) | Evidence (file:line quote or "none") |
   Verify (verified/contradicted/unverifiable) | Gap severity |
   Remediation`.
4. Close with: (a) counts per severity of open gaps; (b) the
   definition-of-done verdict; (c) top-3 remediations by severity × effort.

## Definition of done (every audit, any pack)

**Documentation answers all Critical and High questions. Medium/Low
questions are either answered or explicitly deferred with a reason.**
A `contradicted` or `unverifiable` verify-tier on any Critical/High row
fails the audit regardless of the Documented? column. Deferred Medium/Low
items carry an owner + revisit trigger (date or ODD task ID), not a bare
TODO.

Severity: **Critical** = supply-chain or safety boundary; **High** = an
operator or agent blocked without the answer; **Medium** = friction or
noise; **Low** = polish. External premises marked `[ext]` are unverified
imported claims, never repo facts — verify before enforcing.

---

## Pack R — Renovate-bot

Source documents (read all before Pass 1):

1. `renovate.json` (repo root) — the config under audit.
2. `docs/guides/ci/renovate-operator-guide.md` (T5) — human guide.
3. `docs/guides/ci/renovate-automerge-policy.md` (T3) — merge rules.
4. `docs/guides/ci/renovate-bot-rationale.md` + ADR-015 — why Renovate.
5. `.agents/skills/renovate/SKILL.md` (T6) — agentic harness.
6. `docs/conventions/forgejo-token-lifecycle.md` (T1) — credential rules.
7. `apps/renovate/` (T2) — runtime (CronJob env = admin config SSOT).
8. `odd/tasks/renovate-bot-integration.md` — ODD acceptance criteria.
9. Output dir `docs/audits/` with stem `RENOVATE_AUDIT`.

### R-S. Standards (config must comply)

| ID | Question | Severity |
|----|----------|----------|
| R-S1 | Which base preset, if any, does `renovate.json` extend (`config:recommended`, `config:best-practices`, custom)? Why that choice? | High |
| R-S2 | Is `rangeStrategy: pin` enforced? If not, where is the deviation documented with reason + remediation? (`[ext]`: pinning non-negotiable for supply-chain, 2026) | Critical |
| R-S3 | Is `pinDigests: true` set for container images? What is the PR-volume strategy for digest updates? (`[ext]`) | Critical |
| R-S4 | Is `minimumReleaseAge` set? Value + which datasources? (`[ext]`: quarantine window) | Critical |
| R-S5 | Is `dependencyDashboard` enabled and who triages it? What does a `rate-limited` entry mean? (`[ext]`) | High |
| R-S6 | Are `prConcurrentLimit` / `prHourlyLimit` tuned to review capacity? Values + rationale? | High |
| R-S7 | Does `branchPrefix` match the `branch-name` gate vocabulary (`chore/renovate-`, never `renovate/`)? Evidence: gate job + policy doc agree. | Critical |
| R-S8 | Is the automerge boundary (`automerge: false` + per-PR arming as the review decision) stated identically in `renovate.json`, policy, and skill? | Critical |

Known repo reality at time of writing (re-verify in Pass 2, do not trust
this table): `dependencyDashboard: true`, `branchPrefix:
"chore/renovate-"`, `automerge: false` on patch+major lanes are present;
`rangeStrategy`, `pinDigests`, `minimumReleaseAge`, `prConcurrentLimit` /
`prHourlyLimit` are **absent** from `renovate.json` — each absence without
a documented reason is a Critical/High gap, not a passive observation.

### R-H. Human guide (operator needs)

| ID | Question | Severity |
|----|----------|----------|
| R-H1 | Where does the config live (`renovate.json` repo-level vs CronJob env admin config)? Is it versioned in Git? | High |
| R-H2 | How does a human manually trigger a run (Forgejo Actions? CronJob job creation? CLI)? Exact command. | High |
| R-H3 | How does a human override a blocked update (major Renovate keeps proposing)? Exact config snippet + where it goes. | High |
| R-H4 | Where is the dependency dashboard and what does `rate-limited` mean for triage? | Medium |
| R-H5 | Escalation path when a Renovate PR breaks CI (revert + reconcile? follow-up PR? who decides)? | High |
| R-H6 | PAT rotation ceremony (90 d): who mints, which scopes, how verified by effect, what proves `bao:audit --live` green? | Critical |

### R-A. Agentic guide (agent needs)

| ID | Question | Severity |
|----|----------|----------|
| R-A1 | New dependency: touch `renovate.json` or auto-picked from the lockfile? Which managers are auto-detected? | High |
| R-A2 | Renovate PR fails CI: documented debug path (changelog? pin different version? disable package via `packageRules`/`ignorePaths`)? | High |
| R-A3 | `do-not-auto-merge` rule the agent must respect: where documented, what counts as arming vs merging? | Critical |
| R-A4 | New manager (new ecosystem): documented procedure (config + grouping + required-checks + CNP egress review)? | Medium |
| R-A5 | Credential boundary: what the agent must never do (mint tokens, print values, `gt auth token`)? Where stated? | Critical |
| R-A6 | Noise guardrails the agent must obey (`RENOVATE_AUTODISCOVER=false` until T7, stale-alert 25 h, no push to merged bot branch, merge order)? | Medium |

### R-G. Gaps & fixes (docs must admit)

| ID | Question | Severity |
|----|----------|----------|
| R-G1 | What is explicitly **out of scope** (e.g. majors needing manual review — Cilium? Forgejo server?)? Named list or gap. | High |
| R-G2 | Known limitations (e.g. managers Renovate cannot cover here, Flux-dedup `ignorePaths` boundaries)? (`[ext]` lockfile-inline-metadata claim: verify, never assume.) | Medium |
| R-G3 | Every unmet standard (R-S2/S3/S4/S6 absence): deviation documented with reason + remediation plan, or gap? | Critical |
| R-G4 | `Known failures` section: updates that broke the homelab before, with cause + fix? Absent section = gap (Medium until first incident, then High). | Medium |
| R-G5 | Stale-doc risks: does any guide describe pre-adoption state as current (T7 not armed, `apps/renovate` inert)? Each = Freshness gap. | High |

## Boundaries (never cross)

- Read-only: this skill never edits audited configs, guides, or skills —
  it reports gaps with remediations.
- Never mint, print, or derive secret values; ESO/contract names only.
- forgejo canonical; no pushes, no PRs from the audit itself.
- External `[ext]` premises stay labeled until verified against primary
  sources; repo reality wins over imported claims.
