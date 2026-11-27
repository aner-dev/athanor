# feat/valhalla-routing — fase 2b: rutas e isocronas

Status: Active
Lane: ~/workspaces/homelab.feat-valhalla-routing — branch feat/valhalla-routing off forgejo/main

## Specs

S1 — ADR-132 fase 2b: Valhalla como plano de ruteo (MIT, rutas + isocronas + turn-by-turn en un solo servicio), sobre el mismo extract de Argentina que ya consumen tiles y geocode.
S2 — Hechos medidos del registro: los repos de imagen `gis-ops/docker-valhalla` y `nilsnolde/docker-valhalla` están **archivados**; el camino mantenido es `ghcr.io/valhalla/valhalla-scripted`, pinneado a 3.6.3 con digest de índice `sha256:e688a89f7a86…` (multi-arch amd64+arm64).
S3 — Del image oficial: corre como root, escucha en :8002, datos en `/custom_files`, `Cmd: build_tiles`. Defaults que importan: `use_tiles_ignore_pbf=True`, `build_tar=True`, `build_admins=True`, `build_time_zones=True`, `build_elevation=False`, `force_rebuild=False`, `serve_tiles=True`.
S4 — `use_tiles_ignore_pbf=True` + `build_tar=True` convierten el build del grafo en un costo único cargando `valhalla_tiles.tar` en los reinicios (análogo a `import-finished` de Nominatim).
S5 — El grafo se construye después de que termina la descarga y antes de que `valhalla_service` bindee :8002 ⇒ startupProbe de 120×30s y ninguna liveness sobre :8002 durante el build.
S6 — Sin drops de capabilities: el entrypoint hace `chown` de `/custom_files` y corre el builder como root. Es la lección medida en la fase 2a (`drop: [ALL]` rompió Nominatim). PSS `baseline`.
S7 — Sin elevación (duplica disco y tiempo de build; las bicis/peatón funcionan sin ella) y sin transit (`build_transit=False`).

## Tasks

- T1 [x] Namespace `routing` PSS baseline + HelmRelease app-template con digest, probes, PVC 20Gi, env del build
- T2 [x] CNP con lane Cilium#49297 sobre 8002; egress world:443 solo para el extract
- T3 [x] HTTPRoute `routing.athanor.local` con CORS acotado a tiles.athanor.local (+ POST, porque route/isochrone son POST)
- T4 [x] ReferenceGrant, kustomizations base/production, adopción en `apps/`
- T5 [x] Fila en identity-plane-coverage
- T6 [x] Gates: coverage PASS/NEW 0, kubeconform 20/20, apps build OK, helm template OK con mount `/custom_files`
- T7 [ ] Push + PR + merge + verificar route e isochrone por efecto

## Log

L1 — 2026-11-19: fase 2b pedida por el operador junto con 2a. Mismo extract de Geofabrik que tiles y geocode.
