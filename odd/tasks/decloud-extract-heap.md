# fix/decloud-extract-heap — heap real y rerun incondicional

Status: Active
Lane: ~/workspaces/homelab.fix-decloud-extract-heap — branch fix/decloud-extract-heap off forgejo/main

## Specs

S1 — Run 4 murió `java.lang.OutOfMemoryError: Java heap space` en la etapa osm, con `-Xmx1g`. El README de planetiler da "heap ≈ 0.5× el .osm.pbf" como **piso**, no como ajuste: Argentina (436 MB pbf) no entra en 1g.
S2 — Fix: `-Xmx2g`, requests 2Gi, limits 6Gi (heap + off-heap sparsearray/mmap + page cache del tmp store). El nodo tiene presupuesto para eso.
S3 — Rerun: el init borra el output **incondicionalmente**. La corrida OOM dejó un parcial lo bastante grande para escapar del heurístico <1 MiB y bloquear el intento siguiente — costó una corrida entera. Un Job que existe para producir el archivo no preserva su output previo.
S4 — Nota de plataforma: el EIO del run 2 no se repitió con el serving activo y el PVC en 15Gi ⇒ era capacidad, no co-montaje.

## Tasks

- T1 [x] `-Xmx2g` + límites + init incondicional
- T2 [ ] Gates + push + PR + borrar Job + merge + correr y verificar

## Log

L1 — 2026-11-18: cuarto fallo, cuarta causa distinta: heap. Rebasa sobre forgejo/main (la lane había nacido de #630, sin #632/#633).
