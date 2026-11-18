# feat/tiles-glyphs — labels estáticos, sin nuevo workload

Status: Active
Lane: ~/workspaces/homelab.feat-tiles-glyphs — branch feat/tiles-glyphs off forgejo/main

## Specs

S1 — "decidí y ejecutá la implementación elegida. Completamente": glyphs **estáticos** servidos por el nginx existente, no un engine dinámico.
S2 — Contexto de alcance del operador: navegación local en Argentina y su provincia; el harness de scouting de países es un año o más adelante. Por eso una sola fuente (Noto Sans Regular) y cuatro rangos alcanzan.
S3 — Contrato MapLibre: `glyphs` es una **URL template absoluta** con `{fontstack}` y `{range}`; rangos de 256 code points. El español entero cae en `0-255`.
S4 — Assets medidos y fijados por sha256: `0-255` 76044 B `62c6d49b…`, `256-511` 127726 B `2eca7561…`, `768-1023` 77034 B `537ccbee…`, `8192-8447` 64220 B `8ea977a5…` (protomaps/basemaps-assets, OFL).
S5 — nginx no trae `pbf` en su mime.types: sin la línea explícita sale como `octet-stream` (funciona, pero es incorrecto y esconde errores).
S6 — Envelope: cero recursos nuevos — mismo pod, mismo puerto, mismo CNP, sin PVC nuevo, sin scrape, sin priority class. Eso es lo que hace ganar al estático.

## Tasks

- T1 [x] Init del CronJob baja los 4 rangos con digest fijado a `/data/tiles/fonts/Noto Sans Regular/`
- T2 [x] nginx: `application/x-protobuf pbf` + gzip
- T3 [x] Estilo: `glyphs` + capas de texto (place, transportation_name, water_name)
- T4 [x] Gates locales: kustomize OK, `x-protobuf` presente, L2+L3 PASS 9/9, estilo validado con node (14 capas, 5 symbol, glyphs absoluto)
- T5 [ ] Push + PR + merge + disparar el CronJob una vez + verificar por efecto

## Log

L1 — 2026-11-18: el operador elige estático tras ver el tradeoff (282 MB de tileserver-gl o un Martin a auditar, contra 345 KB de archivos en el nginx que ya existe).
