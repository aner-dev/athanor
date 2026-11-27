# fix/decloud-extract-sources — datasets auxiliares del perfil OMT

Status: Active
Lane: ~/workspaces/homelab.fix-decloud-extract-sources — branch fix/decloud-extract-sources off forgejo/main

## Specs

S1 — Post-merge #630: el Job bajó el pbf (415 MB, sin tocar el fetch) y el build murió con `java.lang.IllegalArgumentException: data/sources/lake_centerline.shp.zip does not exist. Run with --download to fetch it`. El perfil OpenMapTiles necesita tres datasets globales (lake_centerline, water_polygons, natural_earth), no solo el extract país.
S2 — Fix: `--download` (los descarga; con `--osm-path` presente NO re-baja el pbf) + `workingDir: /data` para que `data/sources/**` caiga en el PVC y sobreviva a un reintento.
S3 — Egress: ya cubierto por el CNP del builder (`world:443`, selecciona el pod entero). Los datasets son globales y genéricos: no agregan señal de interés al threat model.
S4 — Job spec es inmutable en el template ⇒ el Job fallido se borra antes del merge para que Flux cree el nuevo; el log ya quedó registrado.

## Tasks

- T1 [x] `--download` + workingDir /data
- T2 [ ] Gates + push + PR + borrar Job fallido + merge + verificar build

## Log

L1 — 2026-11-18: fetch OK (pbf persistido en el PVC), falla solo en los sources del perfil. Lección: un extract país necesita pbf + 3 datasets globales; `--download` es obligatorio en air-gapped-pero-con-egress.
