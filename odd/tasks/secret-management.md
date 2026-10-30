# ODD — Secret Management Guide + bao Skill Review (PLAN ONLY)

Two-line header: assemble the scattered secret standards into one
comprehensive secret-management document, CREATE the 5 genuinely missing
pieces, review the `bao-operator` skill, and enrich with D2 diagrams.
Execution lives in a `feat/secret-management` worktree (human-born via `wt`);
this document travels there as its first commit. PLAN ONLY: no push/PR/merge
without operator order.

## Specs

- **S1**: Assemble (link, don't rewrite): payload contract standard
  (`external-secrets-contract.md`), ADR-088/095/029/032, guide
  `homelab-secret-management.md` §§1–4/6–9, `bao-operator` skill, github
  credentials runbook, secret TILs, audit tests. Single doc answers: which
  standard a new workload follows for secrets (contract → converge →
  ExternalSecret → `audit --live`, ESO default / SOPS alerting-path only),
  and the unskippable constraints for agents, GitHub, and public exposure.
- **S2**: CREATE the 5 missing pieces: (a) structured SOPS implementation
  manual (multi-recipient setup, first encryption, `updatekeys`, Flux
  decryption wiring, rotation-by-re-encryption, Teller role); (b) new-workload
  worked example end-to-end (contract stanza → converge → ES → audit --live
  → verify-by-effect); (c) publish/redaction rule page (promote the
  portfolio T2 allow/deny rules into `docs/`); (d) failure-mode/rotation
  decision tree (routine vs exposure vs key-compromise; Reloader semantics);
  (e) human-vs-agentic responsibility matrix (who mints/holds/rotates per
  class — generalizing the existing gh-creds split).
- **S3**: Review `bao-operator` skill (read-only gaps first): keep operator
  HOW, move duplicated WHAT into the guide; add pointers to the 5 new pieces;
  no behavior change without operator sign-off per piece.
- **S4**: Visuals: author up to 5 D2 diagrams (sources in `docs/diagrams/` +
  rendered SVG, both committed): (1) secret lifecycle K1→K2→K3 with
  converge/audit gates; (2) ESO K8s-auth login flow (promote existing);
  (3) SOPS-vs-ESO decision tree; (4) rotation state machine per
  rotationClass; (5) redaction boundary (build-time subset → corpus → site).
  Mermaid client-JS rejected for published surfaces; existing PNG/mermaid in
  guides stay untouched (no rework loops).
- **S5**: Guards: TDD off (docs/diagrams/yaml — verify by effect: CI gates,
  audit tests, `d2` render check, link checks); secrets MATERIAL never
  touched, never printed, never committed (contract FORMA only; topology
  publishability per the redaction page itself); `mise` backends only; base
  `forgejo/main` + `check-base-integrity.sh --base forgejo/main --all`
  before any push; ask-on-risk; no push/PR/merge without operator order.
- **S6**: Route: delegated direct (writer trigger: 2+ non-trivial files).
  Guide assembly + each CREATE + skill review + diagrams = separable units;
  scouts return file:line evidence; workers read this doc through `## Log`.

## Tasks

- [x] **T0** — Reconcile: fresh session, `mem_context` + `mem_search` +
  read this doc through Log; verify inventory + 5 CREATEs still true on
  `forgejo/main` tip; record base SHA. Done 2026-10-29: base `253f74d7`,
  integrity PASS, inventory present, 5 CREATEs MISSING, `docs/diagrams/` empty.
- [x] **T1** — Assembly (S1): single comprehensive doc; link, don't rewrite.
  Done: `docs/guides/secret-management.md` (`2cbbf449`). 13 S1 links OK,
  FORMA clean; T2 links red-at-the-time, expected.
- [x] **T2** — CREATEs (S2a–e): SOPS manual, worked example, redaction page,
  rotation tree, human-vs-agentic matrix. Done: 5 files, 110/109/77/93/50
  lines (`783abee9`; 439 total in one unit — marginally over the ~400
  heuristic, kept whole: splitting 5 coherent pieces would add ceremony,
  not review focus). 0 broken links, FORMA clean.
- [x] **T3** — Skill review (S3): gaps, pointer updates, WHAT→guide moves.
  Done: `SKILL.md` +17/−0, commands byte-identical (`dc4c6178`); stale
  T1/T2-pending note refreshed at close. WHAT→guide shrink PROPOSED,
  needs operator sign-off per piece — not applied.
- [x] **T4** — Diagrams (S4): `.d2` + SVG pairs, render-verified. Done:
  5 pairs under `docs/diagrams/secret-*` (`b9a2468a`); all render via
  `mise x aqua:d2lang/d2@0.9.0` (d2 not pinned in `mise.toml` — worker used
  the mise-installed backend binary; pinning left for operator decision).
- [x] **T5** — Close: full applicable checks, L-entries, commit evidence,
  report + next step (review session in fresh context before PR). Done:
  base integrity re-PASS at `b9a2468a` (5 ahead / 0 behind, no overlap);
  link check 0 broken over all 6 files; d2 5/5; FORMA scans clean.
  Live `bao:audit --live` and CI gates not run — need cluster/CI, recorded
  as pending, not as pass. No push/PR/merge (awaiting operator order).

## Log

- **L1 (user verbatim, 2026-10-29)**: "ahora lo mismo, pero con secret
  management. ESO + openbao explanation, estandares, bao SKILL review.
  preguntas: que estandar sigue un workload nuevo que requiere secretos del
  homelab? que unskippable constraints tienen los agentes, github y public
  exposure con respecto a secrets? como manejo privacidad y seguridad? si se
  necesita SOPS, hay un manual estrucutrado de como implemnetarlo y demas? la
  docuemntacion DEBE todas esas preguntas e incluso mas. visuales: debemos
  crear diagrams? creemoslos, enriquezcamos la documentacion. Hay una 'human
  guide vs. agentic guide'? topology?"

- **L2 (T0 reconcile, 2026-10-29)**: base `forgejo/main@253f74d7`;
  `check-base-integrity.sh --base forgejo/main --all` PASS (ancestry +
  tree-drift, 1 ahead / 0 behind at plan commit). Inventory on tip:
  `homelab-secret-management.md`, `external-secrets-contract.md`,
  ADR-029/032/088/095, `bao-operator/SKILL.md` present; 5 CREATEs MISSING;
  `docs/diagrams/` empty. Route: delegated direct, 4 background writers
  (T1/T2/T3/T4) with disjoint surfaces.
- **L3 (T1+T3+T4 verified, 2026-10-29)**: T1 `secret-management.md` — 13 S1
  links resolve, FORMA scan clean (no `tk_`/`PRIVATE KEY`/JWT patterns).
  T3 `SKILL.md` diff +17/−0, every bao/kubectl/mise command byte-identical.
  T4 5×`.d2` re-rendered via `mise x aqua:d2lang/d2@0.9.0` (5/5 success,
  valid SVG `data-d2-version v0.9.0`), FORMA clean. d2 unpinned in
  `mise.toml` — recorded, not changed without order.
- **L4 (T2 verified, 2026-10-29)**: 5 CREATEs 110/109/77/93/50 lines;
  relative-link check over all 6 files `broken=0`; FORMA clean; no existing
  file touched. Commits held until T2 landed to avoid racing its writes.
- **L5 (work-unit commits, 2026-10-29)**: `2cbbf449` T1 assembly;
  `783abee9` T2 CREATEs; `dc4c6178` T3 skill pointers (+ refreshed stale
  note at close); `b9a2468a` T4 diagrams. Each unit docs-only, TDD off per
  S5, verified by effect. No push/PR/merge — awaiting operator order.
- **L6 (T5 close, 2026-10-29)**: base integrity re-PASS at `b9a2468a`
  (5 ahead / 0 behind, no file overlap with base). Applicable checks:
  link check 0 broken, d2 5/5, FORMA clean — all observed. Pending (not
  run, not claimed): live `mise run bao:audit --live` and CI gates need
  cluster/CI. Next step: fresh-context review session, then PR on order.
  Risk: none (docs/diagrams/pointers only; no MATERIAL, no contracts,
  no delivery changes).
- **L7 (post-close, 2026-10-29)**: operator ordered d2 pin + T3 sign-off.
  Pin: `"aqua:d2lang/d2" = "0.9.0"` in `mise.toml` + hand-added lock
  stanza (`527a8287`); `mise lock` run had been reverted first — it churned
  unrelated entries (dropped `tools.age`, re-resolved kubectl range).
  Sign-off: Audit shrunk per approval; Rotate/Adding decided by
  orchestrator per delegation — rule: taxonomy/definitions defer to guide
  pieces, point-of-use safety stays inline (Rotate keeps the additive
  invariant + command preconditions, refusal + rollback untouched; Adding
  keeps 4 steps byte-identical, coverage warning survives as one-liner).
  Skill commit `c5102e07` (+8/−8 prose, zero command lines removed,
  verified via diff). No push/PR/merge — awaiting order.
