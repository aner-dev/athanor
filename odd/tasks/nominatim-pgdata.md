# fix/nominatim-pgdata — data dir como subdirectorio del volumen

Status: Active
Lane: ~/workspaces/homelab.fix-nominatim-pgdata — branch fix/nominatim-pgdata off forgejo/main

## Specs

S1 — Post-merge #652: la descarga del extract terminó (415 MB) y el import murió en:
`initdb: error: directory "/var/lib/postgresql/16/main" exists but is not empty` /
`it contains a lost+found directory, perhaps due to it being a mount point`.
S2 — Causa: el PVC se montaba directo en el data dir, y un volumen Longhorn nuevo trae `lost+found`.
S3 — Fix: montar el **padre** (`/var/lib/postgresql/16`) e inicializar `main` como subdirectorio desde un initContainer con la misma imagen. `import-finished` sigue viviendo en el volumen, así que el import sigue siendo un costo único.
S4 — Ventaja lateral: la descarga del extract quedó cacheada en el volumen; el reintento no re-baja 415 MB (el image usa `curl -C -`).

## Tasks

- T1 [x] Mount al padre + initContainer `prepare-pgdata`
- T2 [ ] Gates + push + PR + merge + verificar import y búsqueda

## Log

L1 — 2026-11-18: segundo fallo de plataforma en el mismo pod (el primero fue capabilities). Cada uno costó un ciclo de import.
