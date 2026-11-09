# bao-auth agent export — make `bao:auth` usable from a non-interactive agent shell

Branch `fix/bao-auth-agent-export`, private, base `forgejo/main`. `mise run bao:auth`
prints `export BAO_TOKEN=…` to stdout, but mise (raw=false by default, plus
`redactions = ["*_TOKEN", …]`) prefixes, captures and redacts task stdout, so in a
non-interactive agent shell `eval "$(mise run bao:auth)"` yields garbage/`[redacted]`
and `BAO_TOKEN` stays unset. An inline `secret-tool` call bypasses mise, which is why
the agent path worked and the `eval` path did not.

## Specs

- **S1** — Verbatim: "eval \"$(mise run bao:auth)\" dos veces: imprime solo el Hint y NO deja BAO_TOKEN seteado"
- **S2** — Verbatim: "BAO_TOKEN=\"$(secret-tool lookup Title 'openbao root token')\" mise run gt:agent -- pr create ... — todo en un comando"
- **S3** — Verbatim: "NO mergear nada — PR y merge quedan en manos humanas"
- **S4** — Constraint carried by the task: the human interactive `eval "$(mise run bao:auth)"` path must keep working unchanged; only the agent/non-interactive path changes.

## Tasks

- **T1** — This document, committed first on the branch. Links S1.
- **T2** — `mise.toml` `bao:auth` stanza: add `raw = true` plus a comment, so mise connects the task stdout directly with no prefix/capture/redact step. Links S1.
- **T3** — `mise/tasks/cluster/bao-auth`: make the stderr Hint conditional on a TTY (`if [[ -t 1 ]]; then … fi`), so the eval/pipe path is silent. Links S1.
- **T4** — `mise/tasks/system/gh-token` (~line 22): replace the nested `eval "$(mise run bao:auth)"` with a direct `token="$(secret-tool lookup Title 'openbao root token')"`, an empty check, and `export BAO_TOKEN/VAULT_TOKEN`, then exec the harness. Same bug class, same fix. Links S1, S2.
- **T5** — Drift fix, minimal line edits: `.agents/skills/gh-core/SKILL.md`, `docs/guides/github-broker-audit.md` (:50, :67) and `docs/guides/github-credentials-runbook.md` (:385) sent agents to `eval`; point them at the inline-substitution agent pattern instead (the human keeps `eval`). Links S2.
- **T6** — `.agents/skills/bao-operator/SKILL.md` agent section: one line stating that a non-interactive shell needs the `raw = true` fix, otherwise the `eval` stays empty. No change to the human path. Links S1, S4.

## Log

- L1 — Operator authorisation, verbatim: "eval \"$(mise run bao:auth)\" dos veces: imprime solo el Hint y NO deja BAO_TOKEN seteado"; "BAO_TOKEN=\"$(secret-tool lookup Title 'openbao root token')\" mise run gt:agent -- pr create ... — todo en un comando"; "NO mergear nada — PR y merge quedan en manos humanas".
- L2 — Incident (metadata only, no value recorded, used or reproduced anywhere): a root-token value was printed into a `feat-testing` session transcript by an unredirected `secret-tool lookup`. Repo doctrine treats a value in a transcript as a rotation event, so rotation is recommended and the human decides; the value is not recorded here or elsewhere.
- L3 — Follow-ups deliberately NOT implemented in this feature: (a) make `bao:auth` refuse to print outside a TTY; (b) a new `bao-exec` task that runs one command with the token injected, removing `eval` for agents entirely. Both are separate capabilities with their own review, recorded here so the omission is visible.
