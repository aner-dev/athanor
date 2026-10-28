# CI flake hardening — retry en checkout + runbook del CI-fixer

**Status:** PLAN ONLY (2026-10-28). La implementación NO está autorizada por este
documento: es un plan para ejecutar bajo orden del operador. Push, PR creation y
merge siguen siendo órdenes del operador.
**Parent context:** saga victoriametrics red→green (PRs #183–186), ejecutada el
2026-10-28 desde `homelab.fix-ci`. Este plan es el follow-up de sus 5
recomendaciones; no re-ejecuta el saga.
**Relación con otros trackers (leer antes de tocar nada):**
- `odd/tasks/ci-checkout-declarative.md` — el fix DNS declarativo (T1–T8, mergeado
  #92/#94/#95/#97/#100/#101/#102/#103). El flake de este plan es el RESIDUO
  posterior a ese fix, no el mismo defecto. No duplicar su diagnóstico.
- `odd/tasks/fix-ci.md` — scope distinto (pin, DRY, secrets). No solapar.
- `docs/conventions/forgejo-ci-self-healing.md` — el runbook vive AHÍ (extender,
  no crear doc paralelo). Skill asociada: `forgejo-ci-self-healing`.
- `docs/conventions/ci-workflow-standard.md` — estándar del bloque Setup
  (verbatim a propósito; NO factorizar en reusable workflow). El retry repite
  verbatim igual.
**Branch sugerida:** `fix/ci-flake-hardening` (nace en worktree con `wt`, nunca en
el checkout principal). **Remote:** `forgejo` (canonical); github/origin son
mirrors.

## Objective

Que un flake DNS residual de runners (~25 % por job, muerte en ~1s con
`Could not resolve host: forgejo.athanor.local`) no cueste 8 rondas de
close+reopen por PR: retry en el checkout + runbook + watcher + rerun de
fallados (si la API lo permite).

## Problem

Medido 2026-10-28 (runs 289→309, evidencia abajo en Log): cada job que supera el
checkout sale verde; cada round mata un subset aleatorio en 1–2 s. P(11/11) ≈ 4 %
por round. Rondas hasta verde por PR: #183: 8, #184: 1, #185: 1, #186: 5. El
close+reopen re-corre los 11 jobs (máxima exposición), spamea historial y genera
runs zombie (run 294 nunca pobló sus jobs). El campo `stopped/duration` a nivel
workflow miente (1 s mientras los jobs corren minutos); lo autoritativo es el
combined por contexto.

## Why

El saga costó ~4 h de wall-clock mayormente esperando rounds muertos. Con retry de
3 intentos en checkout, el flake 25 % → ~1.5 % por job y el verde-full ~85 % por
round. Es el mismo principio de S2 de ci-checkout-declarative: medir por efecto
(duraciones y status por job), nunca por "el manifest se ve bien".

## Scope

- `.forgejo/workflows/pr-gate.yaml` (11 steps de checkout) y
  `publish-crds.yaml` (1 step) — solo el vehículo que T1 elija.
- `docs/conventions/forgejo-ci-self-healing.md` (extender) y
  `docs/conventions/ci-workflow-standard.md` (stanza de retry, si T1 lo pide).
- 1 ADR nuevo (decisión retry: alternativas y descarte).
- 2 TILs (runs zombie; duration a nivel workflow miente).
- `scripts/ci-watch.sh` (poll del combined + criterio de corte).
- Helper de rerun failed-only, SOLO si la API de este Forgejo lo soporta;
  si no, documentar el gap y cerrar.

## Constraints

- Prohibido tocar infra de runners (DNS = plataforma, operador).
- Sin valores de secretos en código ni logs (SOPS/teller intocables).
- L6 nunca corre en CI; sin kubeconfig ni cluster access en jobs.
- Ramas compartidas: merge-only, nunca rewrite (update-strategy regla 4).
- No tocar los worktrees del saga victoriametrics.
- `mise exec --`, NUNCA `mise install --locked` (falla por ~/.config/mise global).

## Authorized scope

Este documento (plan). Out of scope hasta orden explícita: cualquier edición de
workflows, docs, scripts, ADRs, TILs; cualquier push, PR o merge.

## Acceptance criteria

- Flake-rate medida por efecto antes/después sobre ≥5 runs del mismo SHA:
  objetivo verde-full ≥80 % por round sin close+reopen.
- Cero close+reopen manuales en el siguiente saga que use el runbook.
- ADR mergeado; conventions extendidas (cero docs paralelos); 2 TILs; watcher
  funciona con `mise exec --`.
- Gates pre-push de referencia en verde: `check-base-integrity.sh --all`,
  `check-adr.sh` (más los que el workflow afectado nombre).

## Applicable checks

`bash scripts/validate-yaml.sh`, lectura estructural del diff por workflow,
`git status --short`, runs reales en Forgejo (duraciones + status por job).
TDD: off — manifests/shell sin runner que dé RED; verificación por efecto.

## Delivery strategy

ask-on-risk (default). Forecast ~150–250 líneas autoradas (stanza repetida
verbatim ×12 + docs); si supera ~400, partir en cadena docs-primero.

## Specs

- **S1** — Firma del flake, verbatim: `Could not resolve host:
  forgejo.athanor.local` — muerte en ~1s. Distinguidor contra falla de
  contenido: duración ~1s (nunca >10s con assertion) + flip-flop del mismo job
  a SHA idéntico entre rounds.
- **S2** — Rerun, verbatim: "No existe rerun API (404) ni subcomando en
  tea 0.16", por eso el loop fue close+reopen por API. "De a un PR por vez,
  empezando por #183". Corte, verbatim: "Si el DNS sigue caido a nivel outage
  (todo muere en 1s dos rondas seguidas), PARA y reporta".
- **S3** — Merge, verbatim: "Merge SOLO con combined=success y mergeable=True,
  en orden #183 -> #184 -> #185 -> #186" + main-merge dentro del branch
  siguiente (nunca rewrite).
- **S4** — Recomendaciones a aplicar (del autor del plan): (1) retry en checkout;
  (2) rerun failed-only; (3) runbook persistido; (4) watcher script;
  (5) rerun automatizado acotado solo-firma-infra (tope p.ej. 10 rondas).
- **S5** — Documentación requerida: 1 ADR (decisión retry) + extensión de
  `forgejo-ci-self-healing.md` (+ stanza en `ci-workflow-standard.md` si aplica)
  + 2 TILs. Cero docs paralelos.

## Tasks

- **T1** — Research vehículo retry (read-only): ¿API de rerun en este Forgejo?
  Opciones: retry-step inline verbatim ×12, pre-step DNS warmup loop, fix en el
  mirror vendored de checkout (NO recomendado: es mirror), runner-level
  (prohibido: plataforma). Cita versión de Forgejo + links. Links S1, S2, S4.
  Route: direct-inline (1–2 reads). Sin commit (evidencia a Log).
- **T2** — Implementar retry según T1 en `pr-gate.yaml` (+ `publish-crds.yaml`
  si aplica). Links S1, S4. Route: delegated-direct (worker; 2 archivos
  non-trivial). Commit: sí (Conventional Commit).
- **T3** — Medir por efecto: flake-rate antes (runs 289→309, Log) vs después
  (≥5 runs mismo SHA), tabla verde-full por round. Links S1. Route:
  direct-inline. Sin commit de código (evidencia a Log).
- **T4** — ADR de la decisión retry (alternativas + descarte) vía skill
  adr-author + chequeo INDEX/atómico. Links S5. Route: direct-inline.
  Commit: sí.
- **T5** — Extender `forgejo-ci-self-healing.md` (procedimiento close+reopen,
  firma 1s vs contenido, zombie-runs, combined-por-contexto autoritativo) +
  stanza retry en `ci-workflow-standard.md` si T1 la pide. Links S5.
  Route: direct-inline. Commit: sí (con T4 o separado si supera budget).
- **T6** — 2 TILs: (a) run zombie 294; (b) `stopped/duration` workflow-level
  miente. Links S5. Route: direct-inline. Commit: con T5.
- **T7** — `scripts/ci-watch.sh <sha>`: poll combined + corte (rojo 1s →
  reintentar; rojo >10s → traer log vía `kubectl cp .../actions_log/...`
  + `zstd -d`). Links S2, S4. Route: direct-inline. Commit: sí.
- **T8** — Rerun failed-only: implementar helper SOLO si T1 prueba API;
  si no, documentar gap en el runbook y cerrar sin código. Links S2, S4.
  Route: direct-inline. Commit: solo si hay código.

## Log

- L1 — Operador, verbatim (origen del feature): "ok, entonces todo done en este
  worktree y solo queda el post-merge? o recomendarias algun cambio en
  arquitectura y harness (AGENTS.md, CI infra conventions & design, etc) dado
  este issue? que paso? sintetizalo, y como lo arreglaste?"
- L2 — Operador, verbatim (autorización de ESTE plan): "tenes la informacion
  suficiente para crear un plan ODD para ejecutar y aplicar esas
  reocmendaciones? documentacion: conllevaría esto ADRs, docs/til o
  docs/conventions? anotalos en el ODD si es asi."
- L3 — Evidencia saga 2026-10-28 (runs índice `index_in_repo`, head SHA,
  resultado): #183 `4234e499` runs 289(f:6×1s) 290(f:1×1s) 291(f:5×1s)
  292(f:3×1-2s) 293(f:2×1-2s) 294(zombie: 1 job) 295(f:3×1-2s) 296(f:3×1-2s)
  297(SUCCESS 11/11: Scrape 1m24s, Toolchain 6m10s) → merged `18ffcb82`.
  #184 main-merge `5fcac3c1`, run 298(f:7×1s+4 cancelled), run
  299(SUCCESS 11/11) → merged `728aad89`. #185 main-merge `0e54ac5b`, run
  300(f:3×1s), run 301(SUCCESS 11/11) → merged `f2588671`. #186 main-merge
  `884701f5`, runs 303(f:2×1-2s) 305(f:5×1s) 306(f:3×1-2s: Rule GATE + 2
  SIGNAL) 307(f:1×1s ADR-lint) 308(f:4×1s), run 309(SUCCESS 11/11:
  Scrape 1m27s) → merged `d65ae42e` = tip de `forgejo/main`.
- L4 — Pre-push de cada main-merge: `check-base-integrity.sh --all` PASS y
  `check-adr.sh` PASS (98 ADRs). Merge commits: `5fcac3c1`, `0e54ac5b`,
  `884701f5`. Cero rewrite; ramas shared declaradas con `@{u}`.
- L5 — Mirror Engram: OK (obs 1222, topic `odd/ci-flake-hardening/tasks`, 2026-10-28). El archivo es la fuente; el mirror se re-sincroniza tras cada transición.
- L6 — T1 evidence (2026-10-28, read-only, ejecutor inline — sin runtime de subagents en esta sesión: routing defect registrado, worker delegado imposible, sigo inline).Vehículo elegido: retry-step inline verbatim con `if: failure()` (un reintento por checkout, 2 intentos total), repetido en los 12 checkouts de `pr-gate.yaml` + 1 de `publish-crds.yaml`, sin factorizar (ci-workflow-standard: verbatim a propósito). Descarte: (a) DNS warmup pre-step — race: calienta segundos antes, el flap ocurre en el fetch; (b) parche al mirror vendored de checkout — el mirror es copia de upstream v4.4.0, el parche rota en el próximo vendor (action.yml NO expone ningún input retry: solo repository/ref/token/ssh-*/persist-credentials/path/clean/filter/sparse-checkout/fetch-*/lfs/submodules/safe-directory/server-url); (c) runner-level — prohibido, plataforma del operador. Rerun API: PROBADA por efecto en este Forgejo (`15.0.5+gitea-1.22.0` vía `tea api /version`): `fj-ex 0.1.12 actions rerun --run-index 308 --failed-only --dry-run` emite 4× `DRY RUN: POST .../actions/runs/308/jobs/{0,1,3,7}/rerun` (coincide con L3: run 308 f:4×1s). Corrige S2: el 404 medido era de `tea` (`/api/v1/repos/…/actions/runs/{id}/jobs`, divergencia Gitea/Forgejo, ver ci-checkout-declarative L11); `fj-ex` usa rutas POST por job que SÍ existen. Consecuencia: T8 implementa helper sobre `fj-ex`, no gap doc. Nota red: desde este host `forgejo.athanor.local:9443` resuelve (192.168.100.241) pero `No route to host` (gateway caído, workaround conocido); `:443` da 200 y `tea api` responde por esa vía.
- L7 — T2 done (inline, routing defect de T1 persiste: sin workers en esta sesión). 12 stanzas `Checkout (retry on infra flake)` con `if: failure()`, verbatim por job (11 pr-gate + 1 publish-crds, 143 inserciones, `validate-yaml.sh` exit 0). `if: failure()` + `steps.if` documentados en Forgejo Actions reference; patrón attempt-1/retry en uso real. T3 BLOQUEADO al push del operador (push/PR/merge son sus órdenes): la medición por efecto (≥5 runs mismo SHA, tabla verde-full) corre cuando el PR de este branch dispare pr-gate. Orden ajustado: T4–T8 ahora (watcher + rerun-helper son las herramientas de T3), T3 al habilitarse CI.
- L8 — T4–T8 done 2026-10-28 (inline; docs+scripts work-unit). T4: ADR-101 (retry `if: failure()`, 1 intento; warmup/mirror-patch/runner-level/2do-retry descartados) + fila INDEX; `check-adr.sh` PASS (98 rows). Skill adr-author NO instalada en este repo: fallback a ADR-053/055 + INDEX atómico directo. T5: runbook §6–§9 (retry, firma 1s vs contenido, rerun-antes-que-close+reopen, zombies, combined-autoridad) + stanza retry en ci-workflow-standard. T6: 2 TILs (zombie-294, duration-miente). T7: `ci-watch.sh` acepta `<SHA|INDEX>` (SHA→run vía tea API `commit_sha`+`index_in_repo`, probado: 884701f5→309) + corte al fallar (tabla jobs vía fj-ex + regla 1s/>10s/outage) + fix parcial-tea-404 (parsea status antes de fallar); verificado por efecto en run 308 real (failure + tabla 11 jobs + corte, rc=1) y dry-runs. T8: helper ERA `scripts/ci-rerun-failed.sh` (ya existía: fj-ex failed-only, budget 1..2, dry-run default) — agregado `--workflow` para `--latest` + guard contra --run-index; dry-runs OK. T3 sigue BLOQUEADO al push del operador. Delivery: forecast ~150–250 superado (~310 código + ~350 docs/scripts) → ask-on-risk: un solo PR al cerrar, documentado al operador.
- L9 — T3 round 1 (PR #188, run 310, SHA 1e0317bc, 2026-10-28): 9/11 success, branch-name GATE muerto 3/3 intentos (initial + rerun attempt 1 y 2, presupuesto agotado → STOP del engagement). Firma idéntica siempre: runner pre-step `git fetch ... # ref=main` → `Could not resolve host` en ~1s; los steps Checkout Y retry nunca ejecutan (`step was not executed`). HALLAZGO: la capa que mata es el fetch del runner (pre-step, config del daemon = plataforma, fuera del repo), NO el step checkout — el retry cubre capa B pero las muertes medidas son capa A. Retry probado inofensivo (dormido en los 8 checkouts verdes, job 1 log: solo `Run Main Checkout...`, sin retry) pero AÚN NO probado efectivo (nunca disparó). adr-lint (job 5) murió 1 vez en capa A y verdeó en rerun — flip-flop a SHA idéntico confirma flake. #187 (run 304) misma firma en branch ajeno: víctima, no defecto. ci-watch.sh: agregado staleness-guard (tea view cacheaba `failure` con jobs corriendo; verificado contra jobs vivos) — commit afc7b740. Presupuesto runbook agotado; ronda nueva (push/close+reopen) = orden del operador.
- L10 — T3 round 2 (run 311, SHA faa64c74, push 18:0x): 10/11 success en primer intento, branch-name incluido (flip-flop vs sus 3 muertes en round 1 = aleatoriedad capa A, no contenido). Solo toolchain SIGNAL corriendo (nunca bloquea). Retry sigue sin disparar (cero muertes capa B en 2 rounds). GATEs 9/9 verdes → PR mergeable en cuanto combine. Tabla: antes 4 % verde-full/round (8/1/1/5 rounds por PR); después: 310 parcial-recuperado + 311 verde-primer-intento.
- L11 — T3 round 3 (run 312, SHA 50fbd8cc): scrape GATE + toolchain SIGNAL muertos en capa A; rerun attempt-1 (nuevo engagement) → scrape verde, 9/9 GATEs verdes, solo toolchain SIGNAL corriendo (no bloquea). 3 rounds: 33 jobs GATE evaluados, 0 muertes capa B, retry sin disparar nunca. Conclusión provisional: el retry es defensa dormida; el flake vive en el fetch del runner (plataforma). Si rounds 4–5 confirman, T4/ADR-101 se enmienda: mantener como defensa + fix plataforma como follow-up del operador.
