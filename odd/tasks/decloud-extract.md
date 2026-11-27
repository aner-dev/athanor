# feat/decloud-extract — extract país con planetiler + serving correcto

Status: Active
Lane: ~/workspaces/homelab.feat-decloud-extract — branch feat/decloud-extract off forgejo/main

## Specs

S1 — "necesito, obviamente, una Deep Research Multi-Scouting... sobre los tools que más se adhieran a mi threat model de Anonymity" + S4 nómada: los tiles deben servirse desde un extract país propio, no desde un proveedor externo.
S2 — Serving (docs.protomaps.com/pmtiles/cloud-storage): PMTiles necesita Range + CORS (incl. preflight OPTIONS) + MIME `application/octet-stream`. nginx sin config: sirve Range pero sin CORS ni MIME.
S3 — Build (planetiler README): `--osm-path` (initContainer baja Geofabrik, determinista) mejor que `--download`; heap ≈0.5× pbf (`-Xmx1g` para Argentina 415 MB); scratch `--tmpdir` local ~5-10× pbf (~4 GiB); `--output=x.pmtiles` directo, sin MBTiles.
S4 — Egress: el initContainer necesita `world:443` (Geofabrik). Verdict: lane propio en un CNP que selecciona SOLO el pod del Job, no el de serving (que sigue `egress: []`).
S5 — Parent: `odd/tasks/decloud-geo-cal.md` (T5 extract). Argentina como default país, override por env.

## Tasks

- T1 [x] ConfigMap nginx (MIME + CORS + Range) montado en el Deployment tiles
- T2 [x] Job planetiler-extract (curl pinneado + planetiler 0.10.2 digest) sobre el PVC tiles
- T3 [x] CNP propio del Job con egress world:443, sin ingress
- T4 [x] Gates + push + PR
- T5 [ ] Post-merge: correr el Job y verificar .pmtiles servido con Range + CORS

## Log

L1 — 2026-11-18: pines — curlimages/curl `sha256:ed154ad6…` (molde canary), planetiler 0.10.2 `sha256:cf32202d…`, Geofabrik `south-america/argentina-latest.osm.pbf` 415 MB.
