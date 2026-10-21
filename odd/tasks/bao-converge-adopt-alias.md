# ODD: bao-converge adopt-alias — adoptar un spelling sin rotar (ronda 2: fix)

**Estado:** ronda 2 abierta el 2026-10-21. La ronda 1 (T2–T6) quedó implementada a medias y **rechazada en revisión** (veredicto REQUEST CHANGES: 4 bloqueantes, 5 contradicciones documentales, 6 huecos de proceso). Este documento es la autoridad de la ronda 2; las tareas de la ronda 1 que no se cerraron se reabren con su razón, y el trabajo de la ronda 1 que sí se conserva (fixture, §6b, borrador de ADR) se recicla explícitamente.
**Route:** feature estrecha en worktree dedicado — branch `feat/bao-converge-adopt-alias`, worktree `~/workspaces/homelab.feat-bao-converge-adopt-alias`, base `forgejo/main @ 400f284b` (fork point `9fb9af0d`), HEAD `80e12383` (commit #1 = este plan). Branch **sin upstream ⇒ privada ⇒ rebase permitido** (`docs/conventions/update-strategy.md` regla 4). Cero overlap con `fix/openbao-transit`. El número **089 está tomado** por `feat/agentic-harness-standard` (7 branches locales con `docs/adr/089-*`) ⇒ esta feature usa **ADR-090**.
**Authorized by:** usuario 2026-10-21 (Q1 "Ambos: contrato declara, flag override"; Q2 "preservemos OLD como info, autorizo esa."; Q4 "Enmienda a ADR-088 + convención") + ronda 2 (L4 ciclo de vida, L5 alcance, L6 estrategia de entrega). **Ningún privilegio nuevo**: sólo el writer path ya existente de `mise run bao:converge`.
**TDD:** enabled para la lógica de converge/audit (fixture-driven, sin cluster ni valores de secretos): fixtures en `tests/secrets/fixtures/`, runner `bash tests/secrets/run.sh` (RED observado antes de cada GREEN). Disabled para ADR/docs/contrato (checks ordinarios: `check-adr.sh`, `validate-secrets-contract.sh`, `kustomize build secrets`).
**Delivery strategy:** forecast ~640 authored lines > 400 ⇒ **2 PRs encadenados (stacked-to-main)** contra `forgejo/main`: **PR-A** = T3+T4 (comportamiento, ~260 líneas), **PR-B** = T2+T5+T6+T7+T8 (auditoría + docs + contrato, ~380 líneas). Push, apertura de PR y merge son decisiones del usuario bajo política ordinaria del repo.
**Delegation mandate:** la ronda toca 4 áreas (converge, audit ×2, contrato, docs) ⇒ **coordinator + scouts paralelos** (evidencia `file:line`; **hard gate: el coordinator no escribe una línea de código antes de que los scouts devuelvan evidencia**). Luego writers acotados con superficies de edición disjuntas: **W1** `mise/tasks/cluster/bao-converge` + `tests/secrets/**`; **W2** `mise/tasks/cluster/bao-audit` + `infrastructure/controllers/core/security/external-secrets/base/audit/payload-audit.sh`; **W3** `docs/adr/090-*` + `docs/adr/INDEX.md` + `docs/conventions/external-secrets-contract.md` + `docs/guides/homelab-secret-management.md` + `secrets/contract.yaml` (W3 va **después** de W1/W2: describe comportamiento ya probado). Fallback declarado: si los subagentes no están disponibles, el coordinator hace la exploración dirigida y lo registra como P-08 en el Log.
**Parallel-safe:** sólo las superficies de arriba. `feat/desec-io` toca `desec-webhook/external-secret.yaml`: debe reconciliar con `adopt:` en `api_token` antes de mergear (no bloquea esta ronda). `feat/agentic-harness-standard` reclama el 089 (no bloquea; esta feature va a 090).
**Non-goals:** no leer, imprimir ni derivar valores de secretos (nombres y longitudes solamente); no borrar OLD jamás; no tocar topología OpenBao/Raft/unseal; no `wt switch/merge/remove` ni `git worktree`; no push a mirrors (forgejo es canónico); **no ejecutar la ceremonia en vivo** (muta el cluster y necesita credenciales bao: la corre el operador después del merge); no diseñar todavía la rotación posterior a la adopción (otra ronda, con el operador).

## Objective

Que una propiedad de OpenBao pueda pasar de un spelling legacy a su spelling canónico **sin rotación y sin ceremonia de proveedor**: el contrato declara la intención (`generator: adopt:<OLD>`), el operador activa el override puntual (`--adopt-alias OLD=NEW`), y converge copia el valor **vivo** de OLD al nombre NEW. OLD queda congelado como INFO; nunca se borra, nunca se rota, nunca se declara.

## Problem (auditado en revisión 2026-10-21, read-only)

La ronda 1 entregó un mecanismo que no se puede ejecutar y una semántica contraria al objetivo:

- **B1 — el path `adopt:` aborta siempre.** `mise/tasks/cluster/bao-converge:159` referencia `CONVERGE_PATH`, que no existe en el script (el loop usa `path`): `line 159: CONVERGE_PATH: unbound variable` (`set -u`). Reproducido.
- **B2 — `ADOPT_ALIAS` nunca se declara** (`bao-converge:155`: `ADOPT_ALIAS: unbound variable` sin el flag, en vez del `die` previsto) **y el valor `OLD=NEW` del flag nunca se lee**: `--adopt-alias other=zzz` se comporta idéntico a `--adopt-alias api-token=api_token` (reproducido) ⇒ es un interruptor global, no el override puntual de S1.
- **B3 — `adopt:` re-ejecuta el generator de OLD** (`bao-converge:162-164`) en vez de copiar su valor vivo: para OLD `random:*` eso **es una rotación** (contra el "explicitly not a rotation" del propio ADR-089); para OLD `external:` exige la variable de entorno (contra el test de S6, "adopt copia OLD→NEW sin env var"). El valor correcto —`existing_b64[OLD]` del registro que converge ya lee— no se usa.
- **B4 — el caso motivador es irrepresentable.** `adopt:` busca OLD en `gen_of` (⇒ hay que declararlo), pero los spellings legacy no son declarables: `bao-audit` responde `ERROR property-case: k8s/demo/app.api-token: contract properties must be snake_case` (reproducido con el fixture entregado) y la convención §5 prohíbe aliases. O se declara OLD y el audit queda RED (lo que S2 prohíbe), o no se declara y converge muere.
- **C1 — el audit nunca se tocó** (`mise/tasks/cluster/bao-audit` intacto): no existen `INFO adopt-alias: OLD→NEW` ni `declared but not activated`, aunque el ADR-089 y la convención §6b los prometen. T5 no está implementado y tampoco existe el runbook.
- **C2 — el ADR-089 contradice su propio código** (§4.2 dice "no write occurs; adoption is pending"; el código hace `die`).
- **C3 — falta la fila en `docs/adr/INDEX.md`** (ADR-053 exige update atómico; `check-adr.sh` no detecta filas faltantes ⇒ verde falso).
- **C4 — el número 089 está tomado** por 7 branches locales de `feat/agentic-harness-standard` (`check-adr.sh --base forgejo/main` pasa porque sólo mira la base).
- **C5 — la convención quedó con una sección "6b"** fuera de su numeración 1..11 y con `adopt:<OLD>` fuera de la tabla de generators de §6.
- **D1 — cero tests nuevos**: el fixture `contract-adopt-alias.yaml` es huérfano (`rg` → 0 referencias) y muere antes en `preserve: k8s/demo/app.gamma` ⇒ **el path adopt nunca se ejecutó**. Los "38 passed" son la suite preexistente sin tocar.
- **D2 — sin work-unit commits**: la rama tiene 1 commit (el plan); todo el trabajo quedó sin commitear.
- **D3 — este documento no se actualizó** en la ronda 1 (checkboxes en `[ ]`, Log sin entradas de T2–T6).
- **D4 — `mise/tasks/cluster/bao-converge.backup`** untracked (artefacto, sin regla de `.gitignore`).
- **D5 — `usage()` no documenta `--adopt-alias`**.
- **D6 — el plan citaba `scripts/validate-changed.sh`**, que no existe en el repo (el gate real es `scripts/validate-secrets-contract.sh`).

## Specs

- **S1 (Q1, verbatim usuario):** "Ambos: contrato declara, flag override" — el contrato declara `generator: adopt:<OLD>` en NEW como default auditable en git; `--adopt-alias OLD=NEW` es el override puntual. **Restricción de esta ronda:** el flag se parsea a un mapa `OLD=NEW`, se valida su forma, y debe corresponder a una declaración real del contrato (existe una propiedad NEW con `generator: adopt:OLD`); un flag sin correspondencia ⇒ error explícito, cero escrituras. Sin flag, una propiedad con `adopt:` no se crea (estado pendiente, S8).
- **S2 (Q2, verbatim usuario):** "preservemos OLD como info, autorizo esa." — reforzado por L4: OLD queda **sólo como INFO**. Nunca se declara en el contrato, nunca converge lo escribe, nunca se borra, nunca rota. No es la fuente de verdad de NEW ni una ruta de rotación; queda congelado como live-extra.
- **S3 (mecánica delegada, red de seguridad):** si NEW **ya existe**, converge no hace nada: conserva el valor existente, no copia, no rota, no escribe ese registro por ese motivo (NEW gana). La copia sólo ocurre cuando NEW falta y OLD está vivo en el mismo registro.
- **S4 (Q4, verbatim usuario):** "Enmienda a ADR-088 + convención" — un ADR nuevo y corto que enmienda el vocabulario `generator` de ADR-088 **sin tocar su Decision** (ADR-053 §3), más la sección correspondiente en `docs/conventions/external-secrets-contract.md` y la fila atómica en `docs/adr/INDEX.md`. Número **090** (C4).
- **S5 (pares que motivan, verificados en vivo por nombre/longitud):** `api-token` → `api_token` (`k8s/cert-manager/desec`), `RUNNER_UUID` → `runner_uuid` y `RUNNER_TOKEN` → `runner_token` (`k8s/forgejo-runner/forgejo-runner`). Los OLD son spellings legacy **no declarables** (B4): por eso se copian desde el registro vivo y jamás se declaran.
- **S6 (checks):** `bash -n` en los scripts tocados; `sh -n` en el script in-cluster; `bash tests/secrets/run.sh` en verde con los casos nuevos (**RED observado por regla antes de implementar**); `bash scripts/validate-secrets-contract.sh`; `bash scripts/check-adr.sh --base forgejo/main`; `bash scripts/check-base-integrity.sh --base forgejo/main --all`.
- **S7 (semántica de la adopción — núcleo de la ronda):** `adopt:<OLD>` significa: cuando NEW falta y el par está activado por el flag, converge **copia el valor vivo de OLD** (el base64 que ya leyó del registro, `existing_b64`) al nombre NEW. No re-ejecuta el generator de OLD, no lee variables de entorno, no genera material nuevo, no rota. El valor viaja en memoria (base64 en el plan) y **nunca se imprime** (mismo criterio que el resto de converge: log con path, propiedad y longitud). Si OLD no está vivo en el registro ⇒ error explícito ("nada que adoptar"), cero escrituras.
- **S8 (estado pendiente):** sin `--adopt-alias`, una propiedad con `generator: adopt:<OLD>` **no se crea**: converge falla con un mensaje accionable y **no escribe nada** (todo se planifica antes de escribir). El audit refleja el estado pendiente como **no-drift** (WARN), nunca RED.
- **S9 (audit):** `INFO adopt-alias: OLD→NEW` cuando NEW y OLD están vivos (migración hecha); `WARN adopt-alias: declared but not activated` cuando NEW falta y OLD está vivo (pendiente: no es drift, es una migración declarada en git); NEW presente y OLD ausente ⇒ WARN (OLD se fue fuera de converge: violaría la doctrina); NEW ausente y OLD ausente ⇒ `ERROR live-missing-property` (no hay nada que adoptar y la app queda rota). **Ningún caso de adopt es RED mientras OLD esté vivo.** Espejo POSIX sh en el script in-cluster (mismas etiquetas, adopt nunca es drift).
- **S10 (rotación explícita):** `--rotate` sobre una propiedad con `generator: adopt:<OLD>` ⇒ error explícito (no es una rotación: su fuente es OLD, congelado). La rotación real es la del proveedor + restaurar el generator real + converge con la variable de entorno (fuera de esta ronda).
- **S11 (contrato real y ceremonia):** `secrets/contract.yaml` declara `adopt:<OLD>` en `api_token`, `runner_uuid` y `runner_token` ⇒ el repo queda en **estado pendiente declarado** (auditable en git, sin material). La ceremonia en vivo la corre el operador después del merge: `mise run bao:converge -- --adopt-alias OLD=NEW` por par, y verificación con `mise run bao:audit --live`.
- **S12 (entrega):** 2 PRs encadenados contra `forgejo/main` (stacked-to-main): PR-A = T3+T4, PR-B = T2+T5+T6+T7+T8, cada uno con su base declarada y su contexto de cadena; ningún push ni merge sin autorización del usuario.

## Tasks

- [ ] **T1** censo de impacto read-only (S5) — **done en ronda 1** — inline — sin commit (evidencia en el Log).
- [ ] **T2** ADR-090 + fila en `docs/adr/INDEX.md` (S4, S7, S8, S9, S10) — **reabierta**: el ADR-089 documenta la semántica equivocada (B3) y el 089 está tomado (C4) — inline (2 archivos, una fila) — `docs(adr): record the adopt-alias adoption mechanism`
- [ ] **T3** converge: `adopt:<OLD>` copia el valor vivo de OLD + estado pendiente + `usage()` (S1, S3, S5, S7, S8) — **reabierta**: B1, B3, B4 — W1 (delegated) + TDD RED→GREEN — `feat(converge): adopt a live property value without rotation`
- [ ] **T4** flag `--adopt-alias OLD=NEW` validado contra el contrato (S1, S8) — **reabierta**: B2 (el valor del flag nunca se leía) — W1 (delegated) + TDD — `feat(converge): validate the adopt-alias override against the contract`
- [ ] **T5** audit: estado adopt-alias sin rojo — mise `bao-audit` + espejo in-cluster POSIX sh (S2, S9) — **reabierta**: C1 (el audit nunca se tocó) — W2 (delegated) — `feat(audit): report the adopt-alias state without red drift`
- [ ] **T6** convención: `adopt:<OLD>` en la tabla de generators de §6 + sección de ciclo de vida numerada + referencias cruzadas (S4, S7, S8, S10) — inline (1 archivo) — `docs(conventions): document the adopt-alias lifecycle`
- [ ] **T7** contrato real: `adopt:<OLD>` en `api_token`, `runner_uuid`, `runner_token` (S5, S11) — inline (1 archivo, 3 líneas) — `feat(secrets): declare the pending property adoptions`
- [ ] **T8** runbook de la ceremonia en `docs/guides/homelab-secret-management.md` §9 (S10, S11) — W3 (delegated) — `docs(secrets): add the adopt-alias ceremony runbook`
- [ ] **T9** verificación final + higiene + cadena de PRs (S6, S12) — inline (coordinator) — sin commit propio (evidencia en el Log)

Cada commit de work-unit incluye el tick de su tarea y su línea de Log en este archivo (ODD: el tracker y el espejo se actualizan en cada transición).

## Acceptance criteria

- [ ] Un contrato con `generator: adopt:<OLD>` y OLD vivo en el registro, con `--adopt-alias OLD=NEW`, produce NEW con **el mismo valor** que OLD, sin variable de entorno, sin material nuevo y sin que OLD se toque.
- [ ] El mismo contrato **sin** el flag falla con mensaje accionable, exit ≠ 0 y **cero escrituras**.
- [ ] Un flag que no corresponde a ninguna declaración adopt del contrato falla con mensaje accionable y cero escrituras.
- [ ] Con NEW ya presente, converge no copia, no rota y no escribe ese registro por ese motivo.
- [ ] OLD no aparece nunca como propiedad declarada del contrato ni es escrito por converge; el audit lo reporta sólo como INFO/WARN, nunca RED.
- [ ] `bao-audit --live` con un adopt pendiente reporta WARN (no ERROR); con adopt hecho reporta `INFO adopt-alias: OLD→NEW`; el script in-cluster se comporta igual.
- [ ] `--rotate` sobre una propiedad adopt falla con mensaje explícito.
- [ ] Los valores nunca aparecen en stdout/stderr, en los logs ni en los fixtures.
- [ ] `bash tests/secrets/run.sh` en verde con los casos nuevos; `validate-secrets-contract.sh`, `check-adr.sh --base forgejo/main` y `check-base-integrity.sh --base forgejo/main --all` en verde.

## Applicable checks

`bash -n mise/tasks/cluster/bao-converge` · `sh -n infrastructure/controllers/core/security/external-secrets/base/audit/payload-audit.sh` · `bash tests/secrets/run.sh` (converge + audit + live) · `bash scripts/validate-secrets-contract.sh` · `bash scripts/check-adr.sh --base forgejo/main` · `bash scripts/check-base-integrity.sh --base forgejo/main --all` · `kustomize build secrets` · `git diff --check` (whitespace) · grep de residual: `rg -n "adopt:" --glob '!odd/**'` para confirmar que sólo viven donde corresponde.

## Constraints

- Nunca leer, imprimir ni derivar valores de secretos; en fixtures, sólo material sintético.
- Converge sigue siendo **additive-only**: no borra, no renombra, no rota en silencio.
- No editar la Decision de un ADR aceptado (ADR-053 §3): ADR-088 queda intacto.
- No tocar `docs/adr/088-*`, ni los ADRs de `feat/agentic-harness-standard`.
- No ejecutar la ceremonia en vivo ni mutar el cluster.
- No `wt`/`git worktree`; no cambiar de branch en este worktree; push sólo a `forgejo`.

## Log

- **L1 (pedido original, verbatim):** "si, de acuerdo, creemos ese feat/. PERO, supongo que primero YO tendría que responder las decisiones de estandar, analizar como afectan globalmente a todos los worktrees (quiza un worktree en ejecucion va a violar el nuevo ADR y estandares provocando un fallo futuro) y recien ahí crear el ODD."
- **L2 (decisiones estándar, verbatim donde son del usuario):** Q1 "Ambos: contrato declara, flag override" (usuario); Q2 "preservemos OLD como info, autorizo esa." (usuario); Q3 NEW-gana/no-op (orquestador por delegación: "decidilo vos, las mecanicas granulares son tu responsabilidad"); Q4 "Enmienda a ADR-088 + convención" (usuario). Secuencia acordada: decisiones + impacto read-only primero, ODD después.
- **L3 (impacto, 2026-10-21):** `feat/bao-converge-adopt-alias @ 9fb9af0d` limpio en base; `tests/secrets/{run,converge,audit,live}.sh` + `lib.sh` + `fixtures/` presentes; censo de worktrees en Scope.
- **L4 (revisión de la ronda 1, 2026-10-21):** veredicto REQUEST CHANGES. B1 `CONVERGE_PATH` unbound (`bao-converge:159`); B2 `ADOPT_ALIAS` unbound (`:155`) + valor del flag nunca leído; B3 re-ejecución del generator (= rotación); B4 `property-case` RED sobre el propio fixture. C1 audit intacto; C2 ADR-089 contradice el código; C3 falta la fila INDEX; C4 el 089 está tomado por 7 branches de `feat/agentic-harness-standard`; C5 §6b fuera de numeración. D1 cero tests nuevos y fixture huérfano; D2 sin commits; D3 doc ODD sin actualizar; D4 `.backup` untracked; D5 `usage()` sin el flag; D6 `validate-changed.sh` inexistente. Checks de la revisión: `tests/secrets/run.sh` PASS (38/38/18), `validate-secrets-contract.sh` PASS, `check-adr.sh --base forgejo/main` PASS 7/7 (89 files/87 rows), `check-base-integrity.sh --base forgejo/main --all` PASS con HEAD 1 commit behind (rebase pendiente antes del PR).
- **L5 (decisión de ciclo de vida, verbatim usuario):** "tenia entendido que OLD solo quedaba como 'INFO'". Interpretación ratificada por la decisión de alcance: OLD queda congelado como INFO; no es fuente de verdad de NEW ni ruta de rotación; `adopt:<OLD>` es la declaración *transitoria* de la migración, no un alias permanente.
- **L6 (decisión de alcance, verbatim usuario):** "Todo, incluido el contrato real" — esta ronda incluye `secrets/contract.yaml` con `adopt:<OLD>` en `api_token`, `runner_uuid` y `runner_token`; el repo queda en estado pendiente declarado y la ceremonia la corre el operador después del merge.
- **L7 (decisión de entrega, verbatim usuario):** "2 PRs encadenados (stacked-to-main)" — PR-A = T3+T4; PR-B = T2+T5+T6+T7+T8. Push, PR y merge siguen siendo del usuario.
- **L8 (apertura de la ronda 2):** este documento reamplía el plan de la feature (misma identidad, un solo documento). Se reabren T2–T6 con su razón y se agregan T7–T9. Se corrigen tres premisas del plan original: la numeración del ADR (089 → 090), el script de checks (`validate-changed.sh` no existe) y el destino de la ronda 1 (fixture y §6b se reciclan, no se descartan).
- **L9 (boundary de slice, 2026-10-21):** el harness marcó que la rama ya pasó el presupuesto de slice (~400 líneas compiladas). Boundary registrado: `f6bcb8bc` (este plan) cierra el slice 0; **PR-A = T3+T4** (comportamiento, ~260 líneas) arranca de ese boundary; **PR-B = T2+T5+T6+T7+T8** (auditoría + docs + contrato, ~380 líneas) se apila sobre PR-A. Forecast total de la ronda: ~640 authored lines. Push, apertura de PR y merge siguen siendo decisiones del usuario.

## Progress

- **Ronda 1:** cerrada en revisión con veredicto **REQUEST CHANGES** (ver L4). Sus artefactos (ADR-089, §6b, fixture, código del flag) quedan sin commitear en el worktree y se **reemplazan** en esta ronda: ADR-089 → ADR-090 (T2), §6b → sección numerada (T6), fixture → fixture utilizable (T3).
- **Ronda 2:** plan commiteado en `f6bcb8bc`; espejo Engram actualizado (`odd/bao-converge-adopt-alias/tasks`). Tres scouts lanzados en paralelo (converge+tests, audit×2, docs+contrato) como gate duro: **el coordinator no escribe código antes de su evidencia `file:line`**.
- **Pendiente de arranque:** T3 (W1) → T4 (W1) → T5 (W2) → T6/T7/T8 (W3) → T9 (verificación + cadena de PRs).
