# Host pressure relief: cilium + CI cache + longhorn chatter

Objective: bajar CPU/RAM del 80% con las tres palancas mapeadas (cilium H1, cache CI, chatter longhorn). Branch `perf/host-pressure-relief` from `forgejo/main@ce79e3cbe`. Delivery: `ask-on-risk` (decisión de slices en síntesis T5). Test runner: L1-L4 locales + `check-base-integrity.sh --base forgejo/main --all`; k3d/CI live solo human-gated; sin `k3d create`, sin `prune`, sin cerrar sesiones.

## Specs

- S1: "mergeá, tira post-merge y testing, quiero ver si baja al CPU y RAM, que ahora mismo estan ambas en +80%!"
- S2: "Ok, entonces ya que pareces tener las root costs y mapeado bastante las ejecuciones posteriores para bajar el 80% de verdad, puedes ejecutar todo lo que queda. Es decir, limpiá, crear el OVD, ejecutarlo con subagentes y o vos también para acelerar el workflow y ejecutá de punta a punta. Crea PR Mercha, testing, etc."
- S3 (alcance autorizado): tres unidades independientes — (a) cilium: `monitorAggregation none→medium+`, `debug.verbose datapath→off`, Hubble quitar `flow`, + alerta de CPU del agente; (b) CI: vendorar `actions/cache` y cablearla a `/tmp/mise-cache` con key sobre `mise.lock`, o alternativa evaluada con razón; (c) longhorn: diagnóstico read-only del chatter `instance-manager→host` (~5k/s) + propuesta, sin mutar storage. Fuera de alcance: swap host (privilegiado, lo ejecuta el operador), cerrar sesiones (decisión del operador).
- S4 (evidencia heredada de `host-pressure-k3d-ci`, no re-probar): H1 confirmado (16.2M events lost, Hubble 100% + 15-16k flows/s, agente ~88%, 7 restarts exit 255), H3 muerto (regens congeladas), flood CI-driven (loss congelado con CI verde), guard N=3 + memoria k3d + `concurrency:` ya en `main` (PR #676, `ce79e3cbe`).
- S5 (cierres): merge del PR nuevo con el token ya dado en S2 (`Mercha`) una vez CI verde + base PASS; post-merge testing live (load/free, events-lost delta, top CPU, Hubble flows/s) comparando contra el baseline 2026-11-19 11:24 (load 15.58, RAM 21Gi, swap llena, agente 86%, 15.7k flows/s).

## Tasks

- T1 (S2; route: inline; status: in_progress): crear worktree `perf/host-pressure-relief` off `forgejo/main` + este doc como commit #1 — commit: pendiente.
- T2 (S3a, S4; route: delegated writer; surfaces: `infrastructure/controllers/core/networking/cilium/`, `apps/observability/`, `docs/til/`; status: pending): slice cilium (knobs + alerta CPU + TIL) — commit: pendiente. `Risk: item 3 (CNP/datapath compartido que otros consumen; con verificador independiente antes del PR)`.
- T3 (S3b; route: delegated writer; surfaces: `.forgejo/`, `docs/til/`; status: pending): slice cache (vendor + wire + TIL, o alternativa evaluada) — commit: pendiente. `Risk: item 5 (CI: si el cache rompe el gate, el propio PR lo muestra en rojo → revert)`.
- T4 (S3c, S4; route: delegated explore read-only; status: pending): diagnóstico longhorn chatter + propuesta (el padre escribe el TIL) — commit: pendiente. Sin riesgo (solo lectura).
- T5 (S3-S5; route: inline; status: pending): sintetizar slices, checks, slicing-decision, commits por unidad, push + PR — commit: pendiente.
- T6 (S5; route: inline; status: pending): CI verde + merge con token S2 + post-merge testing vs baseline — commit: pendiente.

## Log

- L1 (verbatim, 2026-11-19): "mergeá, tira post-merge y testing, quiero ver si baja al CPU y RAM, que ahora mismo estan ambas en +80%!"
- L2 (verbatim, 2026-11-19): "Ok, entonces ya que pareces tener las root costs y mapeado bastante las ejecuciones posteriores para bajar el 80% de verdad, puedes ejecutar todo lo que queda. Es decir, limpiá, crear el OVD, ejecutarlo con subagentes y o vos también para acelerar el workflow y ejecutá de punta a punta. Crea PR Mercha, testing, etc."
- L3 (evidence heredada, 2026-11-19): PR #676 mergeado (`ce79e3cbe`, CI 16/16); post-merge load 21.31→15.58, RAM/swap sin cambio, events-loss congelado 70s, top agente 20→84% irregular (H2 inconclusa), fuente flows = longhorn instance-manager↔host ~5k/s + relay 7.5k/10s; worktree anterior retirado (`limpia`: worktree fuera, ramas borradas, backup ref `backup/perf-host-pressure-k3d-ci-bb6f28692`, marker clear).
