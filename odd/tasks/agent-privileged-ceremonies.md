# Agent privileged ceremonies lane

Objective: make agent-executed privileged ceremonies (not human-relay loops)
the documented default. One convention, one reusable verify task, one
keepassxc-cli skill, one bao-operator extension, three one-line pointers.
Origin: PR #402 incident — 40 min of manual command relay, mixed recovery set,
quorum lost, root-mints-root recovery (all verified live 2026-11-12).

## Specs

- S1 — user: "hagamos todo" (execute the whole lane after the proposal).
- S2 — user: "analiza thoroughly y propone implementacion" (analysis first,
  proposal of D→A→B→C units plus E upstream note; accepted).
- S3 — user: "creo que te esta faltando un update en la main .md reference
  file del secret-management standard, o no es necesario? AGENTS.md tampoco?"
  (verdict: YES, both need reference-only one-line pointers; plus
  host-credential-standard §4. No duplication.)
- S4 — user: "ejecuta de punta a punta. Crea worktree, commit, etc"
  (worktree + work-unit commits + push + PR; merge stays human).
- S5 — scope guard: secret-management.md, AGENTS.md, host-credential-standard.md
  get pointers only. Upstream safety-policy allowlist is a written note only,
  implemented nowhere in this repo.
- S6 — evidence constraints from the incident: never print/derive secret values;
  shape-only outputs (counts, accessors, truncated digests); verify-before-shred;
  file-based handoffs (0600) + scrollback/clipboard cleanup.

## Tasks

- T1 — worktree `docs/agent-privileged-ceremonies` off `forgejo/main` + this
  doc + Engram mirror. Route: direct inline (plumbing, authorized session).
- T2 — `mise run bao:verify` task (shape-only: machine-DB value sanity +
  accessor lookup, exit 0/1, no values). Route: direct inline (1 file).
  Checks: `bash -n`, `shellcheck -S style`, live healthy-path run.
- T3 — `docs/conventions/agent-privileged-ceremonies.md` (new) + pointers:
  secret-management.md `### Agents`, host-credential-standard.md §4,
  AGENTS.md Non-Negotiable Constraints (one line each, reference-only).
  Route: direct inline (docs).
- T4 — new `.agents/skills/keepassxc-cli/SKILL.md` (flag matrix verified
  against the installed binary) + bao-operator extension (quorum triage +
  stale-machine-DB diagnosis). Route: direct inline (docs).
- T5 — work-unit commits per task (signed `-S -s`), push to `forgejo`
  (non-force, additive), PR with template `--body-file`. Merge stays human.
  Route: plumbing under the authorized session.

## Acceptance

- `mise run bao:verify` exits 0 with new-root accessor and no pop-up on a
  healthy machine DB; exits non-zero naming the failure class on a stale one,
  printing no values either way.
- A new reader can run a privileged ceremony end-to-end following only the
  convention + skills, without inventing steps.
- `gt label list`-style vocabulary respected; no invented labels/scopes.
- CI green on the PR; conflicts (if any) resolved merge-only on the shared branch.

## Checks

- `bash -n` + `shellcheck -S style` on the new task; `tomllib` parse if
  `mise.toml` is touched (it is: one task stanza).
- Skill flag claims re-verified against `*-help` of the pinned binaries.
- Live `bao:verify` healthy-path run by effect (accessor only, never a value).

## Log

- L1 — user (verbatim): "pero para, todo este workaround manual, fueron 40
  minutos de vos pasandome comandos, yo ejecutnado y pasandote el output, en
  loop. Y se resolvio cuando te dije que hagas todos los comandos vos y te
  autoricé. incluso el keepassxc-cli. Asi que, no es contenido suficiente para
  un lane del harness de bao agentic skills, conventions, CLI y keepassxc-cli
  agentic skill y conventions/standards? o ya hiciste eso? analiza thoroughly
  y propone implementacion"
- L2 — decision: proposal accepted as D→A→B→C units + E upstream note as text;
  verdict on S3: secret-management.md, AGENTS.md and host-credential-standard.md
  all get reference-only pointers (confirmed necessary, no duplication).
- L3 — evidence carried in: fix `c9136c43` (-a Password), root rotation without
  quorum (root-mints-root verified, old revoked), mixed-set diagnosis protocol,
  byte-exact pipe method, verify-before-shred, PR #402 label fix + merge.
