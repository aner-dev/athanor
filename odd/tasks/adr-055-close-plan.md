# ADR-055 Close Plan — From Audit to Governance Closure

## Goal

Close ADR standardization: mechanical fixes, new supersession ADRs, INDEX v2, audit report, and draft ADR-055 (`Supersedes: ADR-054`). Commit by work unit with Conventional Commits as each unit lands — no apply, no reconcile.

## Context (locked rationale)

- ADR-053 is valid governance (4 statuses, append-only history, bidirectional supersession, filename NNN canonical).
- ADR-054 failed by category error (mutable debt inside immutable standard) plus bootstrap failure (no Status line of its own). It stays as history; ADR-055 supersedes it.
- Separation rule: standard files are immutable norms; debt lives in a dated, versioned audit report.
- Metadata lock: mandatory `Title + Status + Date + Context + Decision + Consequences`; recommended `Deciders + Technical Domain`; conditional `Supersedes + Related ADRs + Last Reviewed`. No YAML frontmatter or tags in ADR files — thematic grouping lives in `Domain + INDEX.md` (skills use frontmatter for machine dispatch; ADRs are read by humans).
- Files are SSOT; `docs/adr/INDEX.md` is a verified cache with atomic updates (file row + status line + chain section together).

## Free-tier execution constraint (verified 2026-10-03)

- `Task` subagent type `explore` fails on `opencode/*-free` with `free tier can only be used from within OpenCode` (routing defect, not model-specific; same model fails on explore, passes on general).
- Fan-out MUST use subagent type `general` (model `opencode/muse-spark-1.3-contributor-free`). `explore` is denied in `opencode.json` for `gentle-orchestrator`.
- 6-domain audit already completed with `general` + Muse Spark; reuse its tables below as input, do not re-audit from zero unless verifying.

## Audited input (do not re-derive, verify only)

### GitOps/Flux — 7 Accepted load-bearing
- Keep Accepted: 003, 014, 030, 031, 032, 038, 043. Keep Proposed (history): 001. Fix to Proposed: 010 (no Status line, notes-only).
- Mechanical: 043 title `ADR 013` → `ADR-043` (filename wins); 003/010 missing `ADR-NNN` prefix; 031 truncated at l81 and 032 at l48 (close blocks, add missing `Consequences` section shell without rewriting Decision); 030 broken slug ref to 029 variant.

### Networking/Cilium/Gateway/DNS — 10 Accepted, 3 supersessions pending
- Keep Accepted: 013-network (fix title 012→013), 026, 027, 037, 040 (canonical), 041, 042 (fix title 041→042), 044 (fix title 042→044), 049 (fix title 040→049, keep slug typos fossilized), 050.
- Delete: 013-ip-pools.md (0 bytes, duplicate NNN, never load-bearing; numbers never reused).
- New supersession ADRs required (never rewrite): one formalizing `011 Superseded by 026 + 050`; one formalizing `022 → 025 → 040 (+041)` and reconciling the direct 025↔040 selector conflict; delimiting note for 037↔044 CoreDNS scope overlap.

### Storage/Longhorn + S3/RustFS — 5 Accepted, 4 flips
- Keep Accepted: 012 (fix title 001→012), 023 (fix title 004→023), 035, 047 (fix heading to `# ADR-047:`), 052.
- To Deprecated: 002 (empty), 004 (notes-only, decision lives in 012/023), 006 (dual `Proposed / Accepted` status plus evaporated Vault context, misfiled under Storage).
- To `Superseded by ADR-047`: 034 (add back-reference line only; 047 L6 already declares `Supersedes: ADR-034`).

### Security/Secrets/PKI — 9 Accepted, 1 Proposed
- Keep Accepted: 017 (fix title 001→017), 019 (fix title 003→019), 021 (add `ADR-` prefix), 028 (fix broken ref claiming ADR-023), 029 (fix wrong ref claiming ADR-024), 033 (scope to lifecycle/backup), 039 (add number to title, scope to topology/storage), 046 (fix title 039→046), 048 (close truncated block). Keep Proposed: 018 (also fix title 003→018; double collision 018/019 resolved by filename-wins).
- New reconciling ADR required for 033↔039 DR divergence (S3 vs Longhorn snapshots); add mutual `Related ADRs`, no `Supersedes` (indeterminate per 053 §2).

### Observability — 1 clean, 2 to fix
- Keep Accepted: 024 (minor `# ADR 024:` → `# ADR-024:`).
- Fix: 016 (add `## Status` section; title to `# ADR-016:`); 051 (title `ADR-036` + typo `Monitorin` → `# ADR-051:`; canonicalize headings toward `Decision`/`Consequences` shell).
- Add `Related ADRs` triangle 016↔051↔024 plus 051→042; document coexisting scrape labels (`metrics.athanor.local/agent` for ingestion vs `athanor.io/scrape-target` for pod discovery).

### Registry/OCI + Conventions/IaC — 6 Accepted, 2 Proposed
- Keep Accepted: 009, 005 (add `# ADR-005:` title), 007 (resolve frontmatter-vs-heading double title), 020 (fix title 004→020), 036, 045.
- Keep Proposed: 008, 015 (fix title 005→015; add `Related: ADR-005` for the mise-vs-HelmRelease layering).
- Resolve 008-vs-009 dependency inversion (Accepted 009 cites Proposed 008): either accept 008 or mark the assumption pending in 009.
- New supersession ADR required for the 020→036→045 label chain (`includeSelectors: true` vs `false` contradiction plus `part-of` pruning); today triple-Accepted is a false positive.

## Execution phases (new session)

### Phase 1 — Mechanical fixes (permitted edits only per 053 §3)
For each file: update Status line, fix title prefix/number, add `Related ADRs` / `Last Reviewed`, close truncated code fences, fix broken internal slugs. Never touch Context/Decision/Consequences of an Accepted ADR. Update the INDEX.md row in the same change (atomic file + row + chain).

### Phase 2 — New supersession ADRs (numbers 055+ in order)
Draft one ADR per pending chain: 011→026+050; 022→025→040; 020→036→045; 033↔039 reconciliation; 016↔051 refinement. Each new ADR adds `- **Supersedes:** ADR-XXX` and each old ADR flips to `**Superseded by:** ADR-NNN`. This is where ADR-055 itself is drafted (`Supersedes: ADR-054`, normative-only content per Context section above).

### Phase 3 — INDEX v2 + audit report
Rewrite `INDEX.md` domain tables with new statuses, full supersession-chain section (no longer single broken pair), and maintenance rule (atomic update + verification command). Move all debt detail out of ADR-054 into a dated report (do not edit ADR-054 decision text).

### Phase 4 — Mechanical verification script
Add a check script (status vocabulary, exactly-one-status, bidirectional links, filename-wins, NNN uniqueness, INDEX-vs-file consistency). Run read-only checks (`kustomize build`, `kubeconform -strict`, `flux build`) only where touched; `kubectl apply --dry-run=server` for Cilium policies only if cluster reachable.

## Boundaries (non-negotiable)

- Commit by work unit: one deliverable purpose per commit (mechanical domain fixes, one supersession ADR, INDEX v2, report, 055 draft, check script). Each commit leaves the repo coherent on its own, carries its docs with the change, and uses a Conventional Commit message with no AI attribution. Verify the story with `git diff --stat` and `git log --oneline -5` before committing. No `kubectl apply`, `flux reconcile`, or `tofu apply`.
- Stay inside this worktree. Never read `.sops.yaml`, `.teller.yaml`, or `*secret*`/`*credential*`/`*key*` values.
- Kustomization is label SSOT (ADR-045); Cilium policies keep namespace-prefixed matchLabels (ADR-040); 4-bucket S3 taxonomy (ADR-047); ADR-007 pathing.
- Fan-out via `general` subagents only. Do not use `explore` (free-tier routing defect).
