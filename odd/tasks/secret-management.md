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

- [ ] **T0** — Reconcile: fresh session, `mem_context` + `mem_search` +
  read this doc through Log; verify inventory + 5 CREATEs still true on
  `forgejo/main` tip; record base SHA.
- [ ] **T1** — Assembly (S1): single comprehensive doc; link, don't rewrite.
- [ ] **T2** — CREATEs (S2a–e): SOPS manual, worked example, redaction page,
  rotation tree, human-vs-agentic matrix. One work-unit commit each max ~400
  lines.
- [ ] **T3** — Skill review (S3): gaps, pointer updates, WHAT→guide moves.
- [ ] **T4** — Diagrams (S4): `.d2` + SVG pairs, render-verified.
- [ ] **T5** — Close: full applicable checks, L-entries, commit evidence,
  report + next step (review session in fresh context before PR).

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
