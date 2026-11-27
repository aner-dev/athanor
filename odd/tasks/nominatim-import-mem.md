# fix/nominatim-import-mem — presupuesto de memoria del import

Status: Active
Lane: ~/workspaces/homelab.fix-nominatim-import-mem — branch fix/nominatim-import-mem off forgejo/main

## Specs

S1 — Post-merge #657 el import arrancó y murió a los ~30 min: `Osmo2pgsql` rank 26 (geometrías), `exitCode 137`, `lastState.reason: Error` ⇒ **OOMKilled**, no un crash del programa.
S2 — Causa: límite `memory: 6Gi` con `THREADS=4`. osm2pgsql forkea un worker por thread y cada uno carga su parte; el pase de geometrías es el pico.
S3 — Fix: `THREADS=3`, `POSTGRES_MAINTENANCE_WORK_MEM` 1GB→768MB, límite 6Gi→10Gi, request 2Gi→3Gi.
S4 — 10Gi y no más: el nodo tiene 27.3 Gi allocatable y ~17.5 Gi en uso; un límite mayor no evita el OOM, lo traslada al nodo y se lleva puestos otros pods.
S5 — El reintento no re-baja el `.pbf` (cacheado en el PVC, `curl -C -`), pero el import **sí** empieza de cero: el marcador `import-finished` no se escribió.

## Tasks

- T1 [x] Presupuesto de memoria corregido con la medición
- T2 [ ] Gates + push + PR + merge + verificar import completo y búsqueda

## Log

L1 — 2026-11-19: tercer fallo de plataforma de la fase 2a. La imagen todo-en-uno trae su propio Postgres y sus propios supuestos de memoria de host grande.
