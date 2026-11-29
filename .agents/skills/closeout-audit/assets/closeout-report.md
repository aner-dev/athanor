# Walk-tree closeout audit — report

Scope: `<tracker or verbatim request>` · Base: `forgejo/main@<sha>` · Mode: read-only · Date: `<date>`

## 1. Promises vs evidence

| `S#` / promise | Expected artifact or effect | Evidence (`path:line`, output, PR) | Verdict | Owner if gap |
| -------------- | --------------------------- | ---------------------------------- | ------- | ------------ |
|                |                             |                                    | VERIFIED / GAP / UNVERIFIED |      |

No tracker: yes/no. If yes, promises reconstructed from: `<verbatim request>` + `<diff scope>`.

## 2. Docs created

| Surface | Required? | Evidence | Verdict | Owner if gap |
| ------- | --------- | -------- | ------- | ------------ |
| TIL / research / postmortem / fixes catalogue | `<trigger from fix-docs>` | `<path or AUSENTE: searched paths>` | OK / PROPOSE / N-A with reason |  |
| INDEX row (`docs/research/INDEX.md`, `docs/til/README.md`) | when doc created | `<path:line>` | OK / GAP |  |
| Engram (incident + reusable rule) | when applicable | `<topic_key>` or "unavailable" | OK / GAP / UNAVAILABLE |  |

## 3. Harness curation

| Target | Signal (repeated gap / stale doctrine / new trigger / drift) | Proposal (extend / delete / create) | Exact path | Owner |
| ------ | ------------------------------------------------------------ | ----------------------------------- | ---------- | ----- |
| AGENTS.md |  |  |  | human |
| skill |  |  | `.agents/skills/<name>/SKILL.md` | human |
| convention / editor |  |  | `docs/conventions/<file>.md` | human |

No change proposed: state why (existing skill covers it / no repeated gap).

## 4. Closing

- Commands run: `<list>`
- Files created/modified by this audit: none.
- Registry refresh: proposed / not needed (never executed here).
- Residual risks: `<list>`
- Unresolved ambiguities: `<list>`
- Next authorized step: `<human decision or specific follow-up lane>`
