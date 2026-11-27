# feat/geocode-nominatim — fase 2a: search bar de direcciones

Status: Active
Lane: ~/workspaces/homelab.feat-geocode-nominatim — branch feat/geocode-nominatim off forgejo/main

## Specs

S1 — "quiero tener una search bar, una barra de búsqueda para Actually poner las direcciones. Y encontrar y ver." — Nominatim sobre el extract de Argentina, con el viewer consultándolo.
S2 — ADR-132: Nominatim es la autoridad de direcciones (consultas estructuradas, `house_number`, interpolación); Photon queda como acelerador opcional, no se despliega.
S3 — Hechos medidos: `mediagis/nominatim:5.3.3` (index digest `sha256:168c30e2…`), import-at-start con marcador `import-finished`, gunicorn en :8080 sin `/metrics`, requiere root (rootless es feature request abierta) ⇒ PSS **baseline**, no restricted.
S4 — `/dev/shm` debe ser emptyDir `medium: Memory` (default 64 MB revienta el import). `POSTGRES_*` del image asumen host grande (shared_buffers 2GB, maintenance 10GB, cache 24GB) y acá se bajan.
S5 — Sin replicación (`UPDATE_MODE=none`, `FREEZE=true`): la data queda congelada a la fecha de import; el refresco es un re-import programado. Deuda registrada en ADR-132.

## Tasks

- T1 [x] Namespace `geocode` (PSS baseline) + HelmRelease app-template con digest, probes startup/liveness/readiness, PVC 25Gi strict-local, shm memory
- T2 [x] CNP: ingress gateway + lane Cilium#49297; egress world:443 solo para el extract
- T3 [x] HTTPRoute `geocode.athanor.local` con CORS (ResponseHeaderModifier) acotado a tiles.athanor.local
- T4 [x] Search bar en el viewer (Nominatim JSONv2, flyTo al resultado, bbox del archivo)
- T5 [x] Fila en identity-plane-coverage (app-login, blocker: sin OIDC y el preflight no lleva sesión)
- T6 [x] Gates: coverage 81 PASS/NEW 0, L2+L3 20/20, apps build OK
- T7 [ ] Push + PR + merge + verificar import y búsqueda por efecto

## Log

L1 — 2026-11-18: fase 2a. Import de Argentina con IMPORT_STYLE=address; import tarda decenas de minutos, gunicorn bindea después.
