# feat/tiles-viewer — mapa navegable, build fuera del docroot

Status: Active
Lane: ~/workspaces/homelab.feat-tiles-viewer — branch feat/tiles-viewer off forgejo/main

## Specs

S1 — "no se supone que deberia tener una UI manual tipo 'openstreetmaps/google maps' selfhosteada? No es esa la idea?" — sí, es la idea. El autoindex de nginx no es el producto.
S2 — Defecto propio: `https://tiles.athanor.local/` exponía `data/`, `tmp/`, `lost+found/` y `argentina-latest.osm.pbf` — el directorio de build estaba dentro del docroot servido por el gateway. Se separa: el PVC se monta con `subPath: tiles` en el serving, y el builder escribe en `/data/tiles/` dejando sus insumos en `/data/build/`.
S3 — Viewer: MapLibre + PMTiles **vendorizados en el PVC** por el init del CronJob (fetch una vez, se saltea si ya están). Cero llamadas a CDN al navegar: el browser solo habla con tiles.athanor.local.
S4 — Fase 1 del viewer: capas de geometría (background, landcover, landuse, water, waterway, boundary, transportation, building). Sin labels: los text layers de MapLibre necesitan un servidor de glyphs, y vendorizar 256 rangos de fuente es un slice propio. Se dice, no se esconde.

## Tasks

- T1 [x] nginx: autoindex off + deny de rutas de build
- T2 [x] PVC con subPath tiles; builder escribe en /data/tiles, insumos en /data/build
- T3 [x] ConfigMap viewer (index.html + app.js) con MapLibre/PMTiles vendorizados
- T4 [x] Migración idempotente de archivos legacy del root del PVC
- T5 [ ] Gates + push + PR + merge + verificar mapa servido

## Log

L1 — 2026-11-18: el operador abrió la URL y vio un `Index of /` con los insumos de build y un popup de descarga por archivo. Ni es UI ni debía ser visible.
