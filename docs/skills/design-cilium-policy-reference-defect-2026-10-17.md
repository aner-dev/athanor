# Evidence log — design-cilium-policy dead references (T0)

Date: 2026-10-17 · Worktree: `homelab.refine-cilium-agentic-skills` (`refine/cilium-agentic-skills` @ `95a606a`, base `84fec6e`)

## 1. Defect confirmed independently

Every `references/` path declared in `.opencode/skills/design-cilium-policy/SKILL.md`
enumerated, then proven absent with `fd -H -t f`:

| Declared path    | Declared at | On disk                                   |
| ---------------- | ----------- | ----------------------------------------- |
| `ccnp-cached.yaml`        | SKILL.md:27 | **absent** (`fd -H -t f ccnp-cached.yaml .opencode/` → no match) |
| `analysis-checklist.md`   | SKILL.md:35 | **absent** |
| `cnp-schema.md`           | SKILL.md:49 | **absent** |
| `validation.md`           | SKILL.md:55 | **absent** |

`fd -H -t d references .opencode/skills/design-cilium-policy/` → no match: the skill
ships **no** payload directory at all, only `SKILL.md`.

## 2. Blast radius

| Phase | Role            | Declares a `references/` load? | Effect when load fails |
| ----- | --------------- | ------------------------------ | ---------------------- |
| 0     | CCNP baseline   | no — live `kubectl` only       | **self-contained**     |
| 0.5   | offline fallback| `ccnp-cached.yaml` (line 27)   | **inert**              |
| 1     | analysis        | `analysis-checklist.md` (35)   | **inert** (MANDATORY phase, substance = the missing file) |
| 2     | authoring       | `cnp-schema.md` (49)           | **inert**              |
| 3     | validation      | `validation.md` (55)           | commands still inline at SKILL.md:57-59 |
| 4     | review mode     | none (re-enters 0 and 1)       | self-contained apart from Phase 1 dependence |

A run of this skill fails at Phase 1 on its first mandatory `Load` instruction. Every
"Load references/X" step is a dead end the agent either hallucinates or aborts on.

## 3. Convention split proven

Payload-carrying skills in this repo use `assets/` and their files exist:

- `.opencode/skills/app-template-workload/assets/app-template-baseline.json` ✔
- `.opencode/skills/helmrelease-baseline/assets/helmrelease-envelope.json` ✔
- `.opencode/skills/helmrelease-baseline/assets/values-fragment-notes.md` ✔

`fd -H -t d references .opencode/skills/` matches **zero** directories repo-wide:
no skill, anywhere, has ever resolved a `references/` load via this repo's skill-binary
dispatch. The path is declared in SKILL.md prose but nothing delivers it.

## 4. Why the hybrid shape (decision recorded per T0.4)

- `analysis-checklist.md` — **AUTHOR**: Phase 1 is mandatory; the checklist is the
  phase's substance. A file earns its separation.
- `cnp-schema.md` — **AUTHOR**: Phase 2's authoring surface is the largest block; the
  file keeps SKILL.md readable.
- `validation.md` — **DELETE the reference, keep inline steps**: Phase 3 already lists
  its three commands in SKILL.md:57-59; a separate file is pure indirection.
- `ccnp-cached.yaml` — **DROP the reference**: a committed snapshot of live cluster
  state rots silently and contradicts `net-probe/SKILL.md:26-29` ("A curl timeout alone
  never concludes 'policy denied'" — static evidence never concludes a verdict; see also
  `docs/conventions/netshoot-probe-standard.md`). Phase 0.5 becomes a hard STOP with an
  explicit user decision, no cache, no silent degrade.

Shape chosen matches the user's draft-time selection (hybrid). Proceeding.
