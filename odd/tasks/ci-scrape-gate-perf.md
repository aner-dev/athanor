# ODD: ci-scrape-gate-perf — bajar el GATE scrape-contract de ~7m a ~75s

Objetivo: recortar el job `scrape-contract` de ~7m14s a ~75s sin perder la garantía del guard, con rediseño de gates autorizado (split, SIGNAL, re-crear pipelines si rinde).
Problema: `Gate toolchain policy` domina el job (5m47s blindspots + 53s image-tools + 17s parity); `mise` (2.2s), checkout (2.4s) e imagen (warm) son ruido.
Por qué ahora: baseline medido en log real task 1739 (PR #160); el resto de la CI corre en 1-2 min y este job retrasa todo ~5 min por corrida.

## Specs

- S1: "el 'gate toolchain policy' siempre tarda 7 minutos en promedio."
- S2: "TODA la CI se ejecuta en menos de 1 minuto o 2, rapido. Y ese job es el que siempre tarda y me retrasa 5 minutos."
- S3: "podemos reducir ese tiempo? es debido a la debian image y deberiamos usar wolfy o alpine? improve CI!"
- S4: "si, medilo, hace el analisis correspodneinte para el mejor refactor/improvement posible, no estamos apurados."
- S5: "si el worktre ODD va a mejorar la CI, su perfromance, y su logica de verificaion en SI, la main functionality de CI, crealo y hagamoslo! cualquier refactor y añadiduras son ROI."
- S6: "no tengo miedo en cambiar de diseño, borrar y crear unas gates y CI pipelines, etc."
- S7 (evidencia medida, task 1739 `cb/1739.log.zst`, 2026-10-27): total ~7m14s = queue+create ~1.1s + checkout ~2.4s + `mise install --locked` 2.2s (7 already installed, yamllint venv 385ms) + scrape-label <1s + `test-gates-image-tools` ~53s (12:55:08→12:56:01) + `test-gate-tool-parity` ~17s (12:56:01→12:56:18) + `test-gates-image-tools-blindspots` ~5m47s 7 probes (12:56:18→13:02:05) + wiring ~5s (54 entries, 245 files). Imagen `debian-runner@sha256:db03dace…` warm, `docker create→run` 0.25s. `mise.lock` diff solo checksums, versiones matchean bake (`Containerfile:81-90`).
- S8 (no-imagen): "`debian-slim` by default. `alpine`/`wolfi` only for sh-only + static-binary jobs." (`docs/guides/ci-runner-images.md:14-40`). Alpine musl rompe checkout Node; wolfi ash-only sin bash/python/mise. No cambiar de imagen para estos gates.

## Scope

En alcance: `.forgejo/workflows/pr-gate.yaml` (job `scrape-contract`), `tests/scripts/test-gates-image-tools*.sh`, `tests/scripts/test-gate-tool-parity.sh`, `scripts/check-scrape-labels.sh`, timeouts/logging por step, path-filters si el split lo pide.
Fuera de alcance: cambiar imagen base (`debian-slim` queda), cachear `installs/`, subir `capacity`, tocar `mise.lock` versiones, publicar/merger (decisión del humano, PR vía `tea` contra `forgejo`).

## Constraints

- Forgejo es canónico; `github`/`origin` son mirrors. PRs contra `forgejo` solamente.
- `main` local es mirror de `forgejo/main`; rama nace del worktree, nada se commitea a `main`.
- Base integrity: `scripts/check-base-integrity.sh --base forgejo/main --all` (+ `scripts/check-adr.sh --base forgejo/main` si toca `docs/adr/`) en verde antes de cada push.
- Secretos: nunca leer `*secret*/*credential*/*key*`, `.sops.yaml`, `.teller.yaml`; nunca imprimir valores; ExternalSecret se verifica por efecto, no por lectura.
- Sin `git reset --hard`; índice sucio se limpia con `git read-tree --reset -u HEAD`.
- TDD: off para este feature (no hay runner TDD para gates bash; verificación = asserts de los propios scripts + timing del log real). Fuente: sin config TDD en repo para CI gates. Runner de verificación: `bash` + `kubectl exec` lectura de `/data/actions_log/forgejo_admin/athanor/*/*.log.zst` + `zstd -d`.
- Delivery: forecast ~150-250 líneas authored (YAML + bash + docs) → estrategia `single-pr` (bajo `ask-on-risk` default; si el split supera ~400 líneas, avisar y encadenar).

## Tasks

- T1 (S1,S2,S5,S7; route: inline — un solo job YAML + 3 scripts ya medidos, sin scouts nuevos): GATE flaco — mover `test-gates-image-tools-blindspots.sh` fuera del step bloqueante `Gate toolchain policy` a job `toolchain-falsification` SIGNAL (`continue-on-error: true`, nunca bloquea) con path-filter (solo corre cuando cambian `scripts/check-*` o `tests/scripts/test-gates*`) + nightly; GATE queda con image-tools + parity + scrape-label + wiring (~75s). Añadir `timeout-minutes: 10` por job y `time -p` por script. Commit: conv `refactor(ci): split blindspots to SIGNAL, slim GATE`.
- T2 (S4,S5,S7; route: inline — un solo `snapshot()` en un archivo, 110 líneas): abaratar `snapshot()` — un tar-base reutilizado para los 7 probes (o `git worktree`/`cp -al`) en vez de 7× (full-tree tar + `git init/add/commit` + guard entero). Meta: ~50s/probe → ~10-15s si vuelve a correrse por PR. Commit: conv `perf(ci): reuse snapshot base across blindspot probes`.
- T3 (S2,S4; route: inline — logging/timeouts, mecánico): observabilidad del job — `timeout-minutes` en todos los jobs de `pr-gate.yaml` que no lo tengan, `time -p` + grouped logging por step para que el próximo 7m venga ya partido. Commit: conv `chore(ci): timeouts and per-step timing for pr-gate`.
- T4 (S5,S6; route: inline — cierre, sin código): validación final — correr rama en PR draft, leer log real nuevo, comparar contra baseline T-1739 (blindspots 5m47s / resto 75s), `check-base-integrity --all`, y dejar tabla antes/después en este doc. Commit: doc `docs(ci): record gate timing before/after` (o parte de T3 si es solo doc).

## Delegation mandate (para la sesión de ejecución)

Coordinator + worker directo, sin scouts: la exploración ya está cerrada y la evidencia vive en S7/S8 de este doc. El worker lee este doc hasta `## Log`, implementa T1→T4 en orden sobre este worktree, y verifica contra el log real (`cb/1739.log.zst` como baseline RED). Si un task tocase 3+ áreas desconocidas o necesitara web, el coordinator delega un scout read-only primero y lo registra en Route. Prohibido commitear a `main`, prohibido `wt merge/remove`, prohibido cambiar de rama dentro del worktree.

## Progress

- 2026-10-27: worktree `refine/ci-scrape-gate-perf` creado desde `forgejo/main@663a546f`. Medición 1739 cerrada. Este doc es el primer commit pendiente. Next: T1.
- T1 done: GATE flaco en `pr-gate.yaml` (blindspots fuera de `Gate toolchain policy`, nuevo job `toolchain-falsification` SIGNAL con path-gate + nightly `schedule`, `timeout-minutes` en ambos, `time -p` por step). Commit: `2a1d3a36`.
- T2 done: `snapshot()` construye la base una vez (`$W/__base`) y cada probe hace `cp -r` + mutación propia. Medido local: blindspots 263s vs 347s baseline CI (ahorro ~24% = 6 builds redundantes; cada probe sigue corriendo el guard entero, ~37s c/u — la meta 10-15s/probe no es alcanzable solo con reuso, el guard domina; ver tabla T4). Commit: `1cb8395d`.
- T3 done: `timeout-minutes` en los 11 jobs (5 branch-name, 10 resto GATE/SIGNAL, 20 falsification), `time -p` en cada invocación de script y `::group::` por bloque. Commit: `298eece3`.
- T4 done: validación local + tabla abajo. `check-base-integrity.sh --base forgejo/main --all` en verde (ancestry PASS, tree-drift PASS, stale: sin overlap). Commit: `d73fc45e` (amended → `b76d1ca7`, solo fill del propio hash).

## Timing antes/después (S1,S2,S7)

Baseline CI real (sin cambios de este feature): task 1739/PR #160 (S7: total ~7m14s) **confirmado estable** en task 1749/PR #161 (2026-10-27, `dc`/`cb` logs vía kubectl): checkout 13:16:21 → image-tools PASS 13:17:26 (~53s + mise/checkout previos) → parity PASS 13:17:43 (~17s) → blindspots 13:17:43→13:23:30 (~5m47s, 7 probes ~50s c/u) → done 13:23:36 (total ~7m15s). La rama de este feature nunca se pusheó (prohibido pushear/crear PR), así que **no existe log CI del GATE flaco**: el "después" CI queda pendiente del push + PR draft del humano.

| Step (job scrape-contract) | Antes CI (1739/1749) | Después local (workstation) | Proyección CI |
|---|---|---|---|
| Checkout + queue/create | ~3.5s (2.4s + 1.1s) | n/a | ~3.5s |
| `mise install --locked` | 2.2s (7 already installed) | n/a (warm) | ~2.2s |
| scrape-label contract | <1s (en ruido) | 1.6s | ~2s |
| Gate toolchain policy: image-tools | ~53s | 45.7s | ~50s |
| Gate toolchain policy: parity | ~17s | 15.3s | ~17s |
| Gate toolchain policy: blindspots | ~5m47s (347s) | 263s con T2 (-24%; 7 probes × ~37s: snapshot 1× + guard 7×) | **0s en GATE** (movido a SIGNAL T1) |
| Scrape coverage wiring | ~5s (54 entries, 245 files) | 0.1s (2× python) | ~1-5s |
| **Total GATE scrape-contract** | **~7m14s** | **~62.7s scripts** | **~75s** |
| Job toolchain-falsification (SIGNAL) | n/a (no existía) | 263s, PASS 7/7 probes | ~4-6min, solo cuando cambia el guard o nightly; nunca bloquea |

Lectura: el ahorro del GATE (~6min) viene de T1 (evicción del SIGNAL), no de T2. T2 abarata el SIGNAL de 347s→263s locales (-24% = 6 builds redundantes eliminados); la meta "~10-15s/probe" del task no es alcanzable solo con reuso de snapshot porque cada probe corre el guard entero (~37s c/u, domina el costo). No se persigue: fuera del GATE ya no retrasa merges. Verificación T4: image-tools PASS (6 assertions), parity PASS (4 probes), scrape-label PASS (14 UNKNOWN), wiring PASS (54 entries), blindspots PASS (7/7) — todo local post-cambio; yamllint verde en `pr-gate.yaml`; `git status` confirma solo 3 archivos tocados (ningún `mise.lock`, ningún secreto).

## Log

- L1 (request original, verbatim): "Scrape contract (GATE) Success Set up job 1s Checkout 2s Setup mise toolchain 2s Scrape-label contract (GATE — fail blocks merge) 2s Gate toolchain policy (GATE — fail blocks merge) 7m2s Scrape coverage wiring (GATE — fail blocks merge) 0s Complete job el 'gate toolchain policy' siempre tarda 7 minutos en promedio. no se si es un problema, por eso vengo a averigaurlo. TODA la CI se ejecuta en menos de 1 minuto o 2, rapido. Y ese job es el que siempre tarda y me retrasa 5 minutos. lanza sub-agent de explore para fetching la CI infra de forgejo-runner y demas data. otro para forgejo-runner docs & internet best practices. otro para analizar la current implementation del cluster. y analizá si requerimos mas 'topicos' o 'areas' de informacion. Pero, principalmente, podemos reducir ese tiempo? es debido a la debian image y deberiamos usar wolfy o alpine? improve CI!"
- L2: "si, medilo, hace el analisis correspodneinte para el mejor refactor/improvement posible, no estamos apurados. Asi despues creamos el worktree y ejecutamos el ODD para mejorar la perfromance de CI y quiza incluso expandirla"
- L3: "si el worktre ODD va a mejorar la CI, su perfromance, y su logica de verificaion en SI, la main functionality de CI, crealo y hagamoslo! cualquier refactor y añadiduras son ROI. Pero asegurate bien eso, no tengo miedo en cambiar de diseño, borrar y crear unas gates y CI pipelines, etc. hace ese analisis, y si crees que tenes todo listo en esta request, hace directamente al final 'wt switch --create <refine/ci> --base forgejo/main' con el nombre que creas correspondiente. writeá y commiteá el ODD ahí, al final pasame el execution prompt para el ODD worker de ese worktree que YO lo copy-pasteo y ejecuto en sesion fresca de ese worktree"
- Evidencia scouts (síntesis): scout-infra (act/runner, `mise install --locked` 8 tools, digest pins, `capacity: 2`, sin caché cross-job), scout-docs (bake matchea lock = no-op; `downloads-cas` si hay drift; debian-slim doctrina; sh-only para alpine/wolfi), scout-implementación (3 suites, blindspots 6-7× snapshot+commit+guard). Spot-checks propios: `pr-gate.yaml:350-400`, `Containerfile:29-90`, log 1739 completo (174 líneas), `mise.lock` diff (solo checksums).
