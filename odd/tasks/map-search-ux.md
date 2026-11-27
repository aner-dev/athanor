# feat/map-search-ux — import `full`, storage a 40Gi y autosuggest

Status: Active
Lane: ~/workspaces/homelab.feat-map-search-ux — branch feat/map-search-ux off forgejo/main

## Specs

S1 — "Hagamos el wave del PvC si es necesario sin problema y extendámoslo. Es un storage relevante tener toda Argentina en disco para el maps." → wipe del PVC autorizado y ampliación de capacidad.
S2 — "Pon ciudad e y ya me está saliendo recomendado ciudad evita y demás… Limitar eso a tres o cinco para no hacer un scroll infinito que me mate o spikee la CPU." → autosuggest limitado, con debounce y cache.
S3 — Medido contra las fuentes de estilos: el topic `address` **sí** trae `place=suburb/neighbourhood` y relaciones admin; los POIs (`amenity`, `shop`, `tourism`, `craft`) existen **solo** en `full`. Búsqueda de un restaurante por nombre con `address` devuelve nada, no un rank bajo.
S4 — Medido: el import `address` de Argentina asentó en **11 GiB**. `full` suma tablas de POIs ⇒ PVC 25Gi→**40Gi** (`allowVolumeExpansion: true`, y la lane recrea el claim).
S5 — Presupuesto del startupProbe a 120 min (`30s × 240`): `full` escribe más tablas que `address`, y agotar el presupuesto a mitad de import deja un Postgres roto que el entrypoint no recupera.

## Tasks

- T1 [x] `IMPORT_STYLE: full` con la razón medida
- T2 [x] PVC 25Gi→40Gi y probe 90→120 min
- T3 [x] Autosuggest: mínimo 3 caracteres, debounce 250 ms, `AbortController`, cache de 60 queries, máximo 5 filas
- T4 [x] Verificado con harness sobre el `app.js` renderizado: 2 chars → 0 fetch; 3+ → 1 fetch con `limit=5` y 5 filas; repetir → cache, 0 fetch extra; submit → `limit=6`
- T5 [x] `node --check`, kustomize build, L2+L3 PASS
- T6 [ ] Push + PR + merge + wipe del PVC + verificar import `full` y «Ciudad E» sugiriendo

## Log

L1 — 2026-11-19: el operador pidió autosuggest acotado (3-5 filas) por costo de CPU, y autorizó el wipe y la ampliación de storage.
