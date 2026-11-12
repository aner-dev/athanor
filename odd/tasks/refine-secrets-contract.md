# refine/secrets-contract — automatizar FORMA sin tocar MATERIAL

Header: el guard `secrets/` bloquea FORMA (contrato) junto a MATERIAL; el paste manual es fricción sin ganancia de seguridad. Route: coordinador + workers delegados (mapping/writer triggers). TDD: off (docs + shell broker; verificación por `validate-secrets-contract.sh` + `bao:audit`).

## Specs

- S1: `esa file NO TIENE PAYLOAD! es solo un contrato de secrets de yaml keys.`
- S2: `La "responsabilidad" de asumir los riesgos esta en MI como developer al aceptar el cambio que propone el agente y al ejecutar 'mise run bao:converge', o decirle al agente que lo corra.`
- S3: `REQUERIR ese write manual para mi como dev es objetivamente suboptimo e incorrecto.`
- S4: `El diseño actual me encanta, parece bastante seguro, solo falta automatizar esta parte manual dev cumbersome.`
- S5: `abrir el issue, el nuevo diseño, la explcacion, todo. Ejecuta de punta a punta.`
- S6: `debemos analizar de cambiar el .ts file? o con el refactor de config + issue upstream estamos 100% done?` — decisión: NO tocar `.ts` local (fuera del repo, se pisa en update); SÍ broker en-repo + issue upstream con patch propuesto.
- S7: broker nunca lee/imprime MATERIAL; sólo nombres/generadores; ceremonia humana aporta valores por stdin (`key=-`), agente sólo declara `generator: human-ceremony`.
- S8: verificación obligatoria por task: `bash scripts/validate-secrets-contract.sh` + `mise run bao:audit` (offline); `--live` sólo con `bao:auth` popeado humano.
- S10: record nuevo: [c] hace `bao kv metadata get` primero; 404 ⇒ `put` de la primera propiedad + `patch` del resto (`patch` KVv2 exige path existente; medido 404 en sso-authelia).
- S11: reintentabilidad: `--resume` (saltea [b] si la entrada ya coincide) o [b] idempotente; [b]OK+[c]FAIL debe retomarse sin duplicar.
- S12: multi-map: un `--ceremony-map` por propuesta (un target Secret por propuesta); documentado en skill.
- S13: cierre por script: el staging (`git add`) del contrato lo ejecuta el script lane (código revisado, el guard mira comandos del agente no del script), o paso `contract:commit`; el agente nunca corre `git add/checkout` del contrato ni comandos con `/tmp/*.pem`; material sólo vía map→stdin con logs de longitud.
- S9: `toda la ceremonia debe ser hecha por el agente una vez tenida mi autorizacion` — con autorización explícita por operación (pop-up `bao:auth`), el agente corre en UNA sola shell: `contract:apply` (dry-run→apply) + puts de ceremonia por stdin (`key=- < /tmp/...`, sin imprimir valores) + `bao:converge` + `bao:audit --live`. Sin autorización no hay corrida live.

## Tasks

- [x] T1 — orientar y clasificar (inline, git orient; triggers: ninguno; evidencia: branch refine/secrets-contract, sin upstream).
- [x] T2 — broker `contract:apply` (delegated writer; route: writer trigger 2+ files no-triviales; specs S1,S2,S7). Hecho: scripts/contract-apply.sh (427L) + mise wrapper + wiring mise.toml; fixture /tmp 16/16; --strict-material opt-in (desvío deliberado, S7 primero).
- [x] T3 — actualizar skill `secret-contract-proposal` + convención §11 (delegated writer; specs S3,S4). Hecho: SKILL 75L flujo broker; §11 +14L agent path.
- [ ] T4 — issue tracking Forgejo + propuesta patch upstream `gentle-ai.ts` (delegated direct; specs S5,S6). BLOQUEADO: cuerpo en /tmp/refine-contract-issue.md; `gt:agent issue create` murió en `bao:auth` (timeout 120s esperando pop-up KeePassXC, sin reintento).
- [ ] T5 — verificación final y cierre (inline; specs S8). Parcial: validate PASS (0e/2W allowlisted), broker --help exit 0, `mise run contract:apply` resuelve, base integrity PASS vs forgejo/main (45a3f3d2, 0 ahead/6 behind, sin overlap). Pendiente humano: issue create, `bao:audit --live`, converge.
- [x] T7 — fixes lane (specs S10-S13; route: un writer, un behavior con fixtures en /tmp). Hecho: [c] probe+put-first, --resume con prueba byte-identical, multi-map documentado, staging vía script + --no-stage. Harness 74/74 + diferencial 7/7 + gate PASS (verificado por parent). Alcance: create-en-[c], --resume/[b]-idempotente, staging-vía-script (+ `contract:commit` si hace falta), docs multi-map en skill. Prohibido: leer MATERIAL, live runs, tocar fuera de superficies.
- [x] T6 — lane de ceremonia por agente autorizada (specs S9; route: un writer, un behavior con su test en /tmp). Hecho: scripts/contract-ceremony.sh (369L, cadena a–g con gates) + wrapper + wiring mise.toml; fixture /tmp 39/39; SKILL +20L; §11 +10L. Corrección documentada: ceremonia usa `bao kv patch` (no `put`; `put` reemplazaría el record y borraría hermanas — til 2026-11-05). Issue #399 ya creado.

## Log

- L1: `eso es TODO lo que me pide un agente de 'feat/sso-authelia'. y vengo sufriendo esta suboptimizacion de harness ahce varias semanas, me he podido dar cuenta que es MUY NEGATIVO en cuanto a productividad y cognitive friction. El gentle-ai harness global BLOQUEA el 'write/read secrets/contract.yaml' por agentes, por default. entonces, necestiamos un workaround y/o cambio de diseño. ya que, esa file NO TIENE PAYLOAD! es solo un contrato de secrets de yaml keys. la "responsabilidad" de asumir los riesgos esta en MI como developer al aceptar el cambio que propone el agente y al ejecutar 'mise run bao:converge', o decirle al agente que lo corra. Asi que REQUERIR ese write manual para mi como dev es objetivamente suboptimo e incorrecto. analizá thoroughly y proponeme una reimplementacion de diseño. El diseño actual me encanta, parece bastante seguro, solo falta automatizar esta parte manual dev cumbersome. y re-analizalo completo, si encontras una necesidad de cambio de diseño en general, proponela y explicá tu rationale`
- L2: `ok, todo me parece correcto, abrir el issue, el nuevo diseño, la explcacion, todo. Ejecuta de punta a punta. 2: debemos analizar de cambiar el .ts file ? o con el refactor de config + issue upstream estamos 100% done?`
- L3: decisión T2-route: 2026-11-12 — mapping trigger (4+ files: skill, convención, bao-audit:568L, bao-converge:351L, validate.sh, pr-gate.yaml) + writer trigger (broker + skill + docs = 3 superficies no-triviales) → delegación obligatoria; parent no edita inline.
- L4: decisión S6: NO editar `.ts` (vive en `/home/aner/.gentle-shell/.../gentle-pi/extensions/gentle-ai.ts:2021-2031,2091-2094`, fuera del repo, sin versionar, se pisa en cada update; violaría "Stay inside this repo"). SÍ: broker en-repo (hoy) + issue con patch exacto propuesto (destino). 100% done = broker mergeado + issue abierto + doctrina actualizada; el merge upstream ya no nos bloquea.
- L5: 2026-11-12 — worker T2-T3 done (S1-S4,S7; S5/S6→T4, S8→T5); parent sumó wiring `contract:apply` en mise.toml (verificado `mise tasks ls` + `--help` exit 0). Checks: validate PASS, base integrity PASS. Issue: cuerpo listo en /tmp/refine-contract-issue.md pero create bloqueado en auth (120s). Pregunta 2 respondida: con broker + issue estamos 100% done en este repo; el .ts no se toca local.
- L7: `no teniamos planeado refinar el contrato para que el agente pueda correr converge y audit --live? hagamos eso, toda la ceremonia debe ser hecha por el agente una vez tenida mi autorizacion. 2: si, abri el issue.`
- L8: 2026-11-12 — T6 verificado por parent (help + dry-run fixture exit 0, validate PASS). Issue #399 creado (https://forgejo.athanor.local/forgejo_admin/athanor/issues/399). Work-unit fef50e99→1210f027 (6 files, +425/-2: ceremony 369L + wrapper + wiring + SKILL + §11 + este doc). Misma frontera de slice: segunda conducta del feature (lane sobre broker).
- L11: 2026-11-12 — T7 entregado: commit efe5d207 + push; PR #406 (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/406); CI run 722 exit 0. Merge + aviso a sso-authelia pendientes.
- L10: `si, autorizo todo y si sirve que suba el log completo si, que lo haga!` — fix batch T7 autorizado + log completo a #399 por sso-authelia.
- L9: 2026-11-12 — push a forgejo listo; PR #400 creado (https://forgejo.athanor.local/forgejo_admin/athanor/pulls/400); CI run 711 verde 13/13 exit 0 (L2 render GATE 32s incl. payload contract). Merge pendiente: requiere fresh-review session + armado de auto-merge por el operador; esta sesión no mergea.
- L6: 2026-11-12 — work-unit commit dc38ecee (6 files, +545/-90 aprox: broker 427L + wrapper + SKILL rewrite + §11 + wiring + este doc). Slice >400 heurístico pero una sola conducta coherente (código+docs+skill del mismo broker; la regla writer prohíbe separarlos); no se pica. Próxima frontera de slice: este commit.
