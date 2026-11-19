# Host pressure relief: cilium + CI cache + longhorn chatter

Objective: bajar CPU/RAM del 80% con las tres palancas mapeadas (cilium H1, cache CI, chatter longhorn). Branch `perf/host-pressure-relief` from `forgejo/main@ce79e3cbe`. Delivery: `ask-on-risk` (decisión de slices en síntesis T5). Test runner: L1-L4 locales + `check-base-integrity.sh --base forgejo/main --all`; k3d/CI live solo human-gated; sin `k3d create`, sin `prune`, sin cerrar sesiones.

## Specs

- S1: "mergeá, tira post-merge y testing, quiero ver si baja al CPU y RAM, que ahora mismo estan ambas en +80%!"
- S2: "Ok, entonces ya que pareces tener las root costs y mapeado bastante las ejecuciones posteriores para bajar el 80% de verdad, puedes ejecutar todo lo que queda. Es decir, limpiá, crear el OVD, ejecutarlo con subagentes y o vos también para acelerar el workflow y ejecutá de punta a punta. Crea PR Mercha, testing, etc."
- S3 (alcance autorizado): tres unidades independientes — (a) cilium: `monitorAggregation none→medium+`, `debug.verbose datapath→off`, Hubble quitar `flow`, + alerta de CPU del agente; (b) CI: vendorar `actions/cache` y cablearla a `/tmp/mise-cache` con key sobre `mise.lock`, o alternativa evaluada con razón; (c) longhorn: diagnóstico read-only del chatter `instance-manager→host` (~5k/s) + propuesta, sin mutar storage. Fuera de alcance: swap host (privilegiado, lo ejecuta el operador), cerrar sesiones (decisión del operador).
- S4 (evidencia heredada de `host-pressure-k3d-ci`, no re-probar): H1 confirmado (16.2M events lost, Hubble 100% + 15-16k flows/s, agente ~88%, 7 restarts exit 255), H3 muerto (regens congeladas), flood CI-driven (loss congelado con CI verde), guard N=3 + memoria k3d + `concurrency:` ya en `main` (PR #676, `ce79e3cbe`).
- S5 (cierres): merge del PR nuevo con el token ya dado en S2 (`Mercha`) una vez CI verde + base PASS; post-merge testing live (load/free, events-lost delta, top CPU, Hubble flows/s) comparando contra el baseline 2026-11-19 11:24 (load 15.58, RAM 21Gi, swap llena, agente 86%, 15.7k flows/s).

## Tasks

- T1 (S2; route: inline; status: done): crear worktree `perf/host-pressure-relief` off `forgejo/main` + este doc como commit #1 — commit: `362cdb22` (base-integrity PASS vs `forgejo/main@ce79e3cbe`).
- T2 (S3a, S4; route: delegated writer; surfaces: `infrastructure/controllers/core/networking/cilium/`, `apps/observability/`, `docs/til/`; status: done): slice cilium (knobs + alerta CPU + TIL) — verifier independiente PASS 4/4 (advisory: probar `process_cpu_seconds_total` live post-merge) — commit: este slice. `Risk: item 3 (CNP/datapath compartido; verificado, cambio acotado a values+alerta)`.
- T3 (S3b; route: delegated writer; surfaces: `.forgejo/`, `docs/til/`; status: done): slice cache — veredicto honesto: nada cableado (setup 2-4s no-cacheable, transporte no probable, volumen compartido inseguro) + comentario + TIL — commit: este slice.
- T4 (S3c, S4; route: delegated explore read-only; status: done): diagnóstico longhorn — iSCSI data path, sin knob que tocar; TIL escrito por el padre — commit: este slice. Sin riesgo (solo lectura).
- T5 (S3-S5; route: inline; status: done): 2 slices (`8c0ad507` perf(cilium) + `4e20df79` docs(cache+longhorn+tracker); ~250 líneas, single-pr), base-integrity PASS (3 ahead, 11 behind, sin overlap), push + PR #681.
- T6 (S5; route: inline; status: in_progress): CI de #681 verde + merge con token S2 + post-merge testing vs baseline — commit: pendiente.

## Log

- L1 (verbatim, 2026-11-19): "mergeá, tira post-merge y testing, quiero ver si baja al CPU y RAM, que ahora mismo estan ambas en +80%!"
- L2 (verbatim, 2026-11-19): "Ok, entonces ya que pareces tener las root costs y mapeado bastante las ejecuciones posteriores para bajar el 80% de verdad, puedes ejecutar todo lo que queda. Es decir, limpiá, crear el OVD, ejecutarlo con subagentes y o vos también para acelerar el workflow y ejecutá de punta a punta. Crea PR Mercha, testing, etc."
- L4 (evidencia T2-T4, 2026-11-19): W-cilium: 4 archivos, yq OK, `medium` válido (enum none/low/medium/maximum), `flow` sin consumidores, alerta única y ruteada, bpf.events intactos; verifier PASS 4/4 + advisory live-curl + hallazgo preexistente (4 reglas viejas sin `namespace:` → posible blackhole, follow-up). W-cache: nada cableado por evidencia (setup 2-4s no-cacheable, cache.host:"" inalcanzable desde podman host, volumen compartido = poisoning); TIL + comentario con tripwire. Explore-longhorn: H1 iSCSI data path (~11 volúmenes attached), sin cambio de values justificado; discriminadores H2/H3 pendientes live.
