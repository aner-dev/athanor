# Fix OpenBao KeePassXC follow-up — cero pop-ups opción 1 + plumbing agente wt/push/PR

Branch `fix/openbao-keepassxc` follow-up. Un solo unlock humano (root token) por operación; cero pop-ups para `gt`/`gh` vía OpenBao; `wt switch -c`, push y `pr create` como plumbing del agente bajo sesión autorizada, merge sigue humano. Opción estratégica elegida: `keepassxc-cli` + DB máquina (`docs/research/keepassxc-zero-prompts.md` Opción 1).

## Specs

- **S1** — Verbatim: "el goal era que una vez 'allow' el primer pop-up de 'openbao root token', ese pop-up sea valido por 6 horas. Eso NO esta pasando."
- **S2** — Verbatim: "tengo que aceptar un pop-up cada vez que un agente necesita un 'eval $(mise auth)' u otro payload de openbao, lo cual es cumbersome y mata tiempo de productividad = menos dinero."
- **S3** — Verbatim: "los agentes parecen tener prohibido hacer el eval \"$(mise run bao:auth)\", lo cual TAMPOCO tiene sentido, tienen que hacerlo directamente sin preguntarme, para ahorrar 1 request."
- **S4** — Verbatim: "no deberia ser un solo eval \"$(mise run bao:auth)\" suficiente para todas las sesiones? ya que me veo en la necesidad de hacerlo per-session, y es un disadvantage en productividad tambien."
- **S5** — Verbatim: "'wt switch --create', push y PR creation NO SON operaciones SOLO mias como dev, DEBEN ser hechas por los agentes. Si hay una restirccion asi, borremosla y refinemos al harness (AGENTS.md + SKILL.md + conventions)"
- **S6** — Verbatim: "elijo la opcion 1, el keepassxc-zero-prompts.md que mencionas."
- **S7** — Constraint carried: "NO mergear nada — PR y merge quedan en manos humanas" (`odd/tasks/bao-auth-agent-export.md` L1/S3). Para este follow-up: push + `pr create` son plumbing del agente; merge sigue humano, `wt merge/remove` siguen prohibidos al agente, principal checkout humano-only.
- **S8** — Constraint: `BAO_TOKEN` es transporte, no estado; nunca ambient, nunca en rc, `~/.vault-token` prohibido (`docs/conventions/host-credential-standard.md` §4).

## Tasks

- **T1** — Este documento, commiteado primero en el branch. Links S1-S6. Route: inline. Commit: `3a104539`.
- **T2** — Limpieza residuo rancio (mecánico, 2 files): marcar superseded las líneas "agents never run wt" en `odd/tasks/victoriametrics-round-fix.md` y "Prohibido `wt switch/merge/remove`" en `odd/tasks/mise-runner-seed-hygiene.md`, sin reescribir historia, apuntando a `AGENTS.md:61-63` como autoridad. Links S5. Route: inline. Commit: `62a9a452` (base-integrity PASS vs `forgejo/main`).
- **T3** — Flex harness (3 files no-triviales): `AGENTS.md` + `.agents/skills/worktree-lifecycle/SKILL.md` + `docs/conventions/branch-worktree-naming.md` dejan explícito que `wt switch --create --base forgejo/main`, push a `forgejo` y `mise run gt:agent -- pr create` son plumbing del agente bajo sesión autorizada; merge humano, fresh-session review, `wt merge/remove` + checkout en principal siguen prohibidos. Links S5,S7. Route: delegated writer (2+ files no-triviales). Commit: `d3610487` (base-integrity PASS vs `forgejo/main`).
- **T4** — `bao:auth` lado homelab Opción 1 (consumer, sin mover secretos): `mise/tasks/cluster/bao-auth` intenta primero `keepassxc-cli show -s --key-file <keyfile> machine.kdbx 'openbao root token'` y cae a `secret-tool lookup` si no hay keyfile/DB; `mise.toml` comentario + `vault-batch`/`bao-operator` notas actualizadas; cero valores impresos, `bash -n` + `shellcheck` clean. Links S1,S2,S6. Route: delegated writer. Commit: _pending_.
- **T5** — Lado `~/sysadmin` Opción 1 (humano, fuera de este repo): crear `machine.kdbx` keyfile-only en `~/.config/keepassxc/machine.keyx` (0600, chezmoi), mover SÓLO entries máquina, prueba cero-diálogos con KeePassXC cerrado desde shell no-interactiva. Links S6 + `docs/research/keepassxc-zero-prompts.md:18-31`. Route: human lane (este repo no lo toca; `odd/tasks/gh-cli-harness.md:260-263` registra que `cli.keyx` no existe). Commit: n/a.

TDD resolved: off — source: sin config TDD en repo/sesión, runner inexistente para este cambio; se usan checks funcionales ordinarios (`bash -n`, `shellcheck -S style`, `scripts/check-base-integrity.sh --base forgejo/main --all`). Forward a writers con ese runner.

Checks aplicables por tarea: T2-T4 `scripts/check-base-integrity.sh --base forgejo/main --all` + `scripts/check-adr.sh --base forgejo/main` si toca `docs/adr/`; T4 además prueba efecto sin imprimir valores (`EXPORT_OK` con `BAO_TOKEN` non-empty, Hint sólo en TTY).

## Log

- L1 — Pedido original verbatim: "ejeucte un worktree hace poco que tenia como objetivo eliminar los keepassxc pop-ups cuando los agentes usan 'gt' cli o 'gh' y PATs ya sea de forgejo o github. pero, el goal era que una vez 'allow' el primer pop-up de 'openbao root token', ese pop-up sea valido por 6 horas. Eso NO esta pasando. tengo que aceptar un pop-up cada vez que un agente necesita un 'eval $(mise auth)' u otro payload de openbao, lo cual es cumbersome y mata tiempo de productividad = menos dinero. 2: los agentes parecen tener prohibido hacer el eval \"$(mise run bao:auth)\", lo cual TAMPOCO tiene sentido, tienen que hacerlo directamente sin preguntarme, para ahorrar 1 request. 3: no deberia ser un solo eval \"$(mise run bao:auth)\" suficiente para todas las sesiones? ya que me veo en la necesidad de hacerlo per-session, y es un disadvantage en productividad tambien. 4: aprovechemos para flexibilizar el harness. 'wt switch --create', push y PR creation NO SON operaciones SOLO mias como dev, DEBEN ser hechas por los agentes. Si hay una restirccion asi, borremosla y refinemos al harness (AGENTS.md + SKILL.md + conventions)"
- L2 — Decisión follow-up verbatim: "dale, hagamos todo eso, crea el ODD. elijo la opcion 1, el keepassxc-zero-prompts.md que mencionas. parece lo mejor"
- L3 — Evidencia previa (explorer): per-connection auth `keepassxc#7464`, `raw = true` en `mise.toml:305-312`, batching 1 lookup por call (`vault-batch`), `ConfirmAccessItem=false` y `machine.kdbx` viven en `~/sysadmin`; autoridad wt/push/PR en `AGENTS.md:61-63,96` + `worktree-lifecycle:74` + `pr-standard:6-9`; residuo en `victoriametrics-round-fix.md` y `mise-runner-seed-hygiene.md`.
- L4 — Alcance autorizado: T2-T4 en este branch; T5 humano en `~/sysadmin`; push/PR del agente con autorización de sesión, merge humano.
