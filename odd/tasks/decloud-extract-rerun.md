# fix/decloud-extract-rerun — rerun limpio + PVC dimensionado

Status: Active
Lane: ~/workspaces/homelab.fix-decloud-extract-rerun — branch fix/decloud-extract-rerun off forgejo/main

## Specs

S1 — Run 2 (con `--download`) murió `IOException: Input/output error` en `pread` de `natural_earth_vector.sqlite.zip`. El `.pmtiles` quedó en 16 KB (artefacto vacío de un intento anterior).
S2 — Run 3 (sources ya presentes, serving escalado a 0) murió en `IllegalArgumentException: file:///.../argentina.pmtiles already exists, use the --force argument`. Es decir: el rerun no es idempotente contra su propio output parcial.
S3 — Fix: el init container borra un output **parcial** (bajo un piso de 1 MiB) antes del build; NO se usa `--force` porque también apaga los chequeos de disco/RAM que valen justamente cuando el PVC está justo. Artefacto completo previo ≠ parcial: se preserva.
S4 — Capacidad: sources descomprimidos 1.3 Gi + `tmp` de planetiler + output; el PVC de 5 Gi es el margen más fino de la cadena. Sube a 15 Gi (la clase `longhorn-distributed` tiene `allowVolumeExpansion: true`).
S5 — Hallazgo de plataforma (para documentar, no fix en este slice): con el playing serving activo, el PVC RWO mostró vistas divergentes entre pods y EIO bajo escritura concurrente; el build corre con el serving en 0 y el serving vuelve después con pod nuevo.

## Tasks

- T1 [x] Init borra parcial <1 MiB; PVC 15Gi
- T2 [ ] Gates + push + PR + borrar Job + merge + correr y verificar

## Log

L1 — 2026-11-18: tres corridas, tres fallos distintos, todos del propio pipeline (no de planetiler): falta `--download`, output parcial bloquea rerun, y capacidad justa.
