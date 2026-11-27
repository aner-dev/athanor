# longhorn-chaos-testing — romperlo a propósito, con red

Branch `test/longhorn-chaos` desde `forgejo/main`. Probes live descartables (prefijo `chaos-`, 1 GiB), cero restos verificados al final de cada probe. Nada toca volúmenes reales. Patrón precedente: probe 2026-11-13 (1 GiB, 2 min, verificado `0` leftovers).

## Specs

- **S1** Loop de rotura. Usuario verbatim: "no, ahora tira testing deeply. Crea un testing pod y volume corruption o alguno o varios mecanismos para testear si esto anda y es resiliente. Intenta romperlo, anota y documentá el fix si se rompe, y fixea de nuevo, loop".
- **S2** Gate de seguridad: solo probes descartables en live; si `faulted>0` o `unschedulable>0` o headroom < 10 GiB, no se empieza. Reboot físico de la máquina fuera de scope (requiere ventana + auth separada).
- **S3** Cero restos: cada probe termina con namespace + job + PVC + PV + volume CR + snapshots verificados en `0`. Un leftover es un FAIL del probe, no un detalle.

## Tasks

- P1 [x] S1+S2+S3 — Cadena backup en vivo (done 2026-11-18: job chaos-test-snap */2 → 2 firings, 2 snapshots readyToUse True; VolumeSnapshot manual ready 30s; restore a volumen nuevo con sha idéntico 74ea9d…).
- P2 [x] S1+S3 — Corrupción (done 2026-11-18: overwrite → 7a4339… mismatch detectado; reparación desde snapshot pre-corrupción → 74ea9d… verificado).
- P3 [x] S1+S3 — Reattach + control negativo (done 2026-11-18: delete pod → reattach con datos corruptos intactos; delete job → conteo congelado en 3 tras ciclo perdido).
- P4 [x] S1+S3 — Cleanup total verificado + TIL retain-no-autogc + fix-docs triage.

## Log

- L1 (user, verbatim, 2026-11-18): "no, ahora tira testing deeply. Crea un testing pod y volume corruption o alguno o varios mecanismos para testear si esto anda y es resiliente. Intenta romperlo, anota y documentá el fix si se rompe, y fixea de nuevo, loop"
- L2 (gate 2026-11-18, parent): health SNAPSHOT-STALE (faulted=0, unschedulable=0, headroom 208 GB) — STALE ≠ inseguro para probes nuevos; se procede. strict-local es WaitForFirstConsumer (el pod dispara el bind). Snapshots vivos: 4 en 4 vols (qbittorrent 2h11m = mechanism proof de jobs con miembros).
- L3 (P1 done 2026-11-18): seed sha 74ea9d…; job creado + volumen pvc-dc06fb60 etiquetado; 2 executions → snapshots chaos-te-09fd…/d861… True. Restore: chaos-snap-1 ready 30s → chaos-restored Bound → chaos-reader sha idéntico. busybox:1.36 puleó sin problema (egress OK); doas no disponible en sesión (password) — irrelevante para el loop.
- L4 (P2+P3 done 2026-11-18): corrupt → 7a4339… (mismatch = detección); repair desde chaos-snap-1 → chaos-repaired sha 74ea9d… OK. Reattach: writer2 sobre mismo PVC ve 7a4339… (la corrupción vive en el volumen). Job eliminado → 3 snapshots congelados tras ciclo perdido (causalidad ambas direcciones).
- L5 (P4 done 2026-11-18): teardown Retain no auto-GC: ns → 3 PV Released → delete PV → snapshots colgados → volúmenes colgados. `kubectl delete` default se cuelga en finalizers → reintentar con --wait=false. FINAL ZERO en ns/pvc/pv/volumes/snapshots/recurringjobs/vsnapshotcontents (0 en las 6).
- L6 (postmortem + PR 2026-11-18, parent): `docs/research/postmortem-2026-11-18-longhorn-plane.md` + INDEX chain + task doc; PR del lane con CI + fresh-review + merge; post-merge testing; veredicto reboot al cierre.
