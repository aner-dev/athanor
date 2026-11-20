# SDRL ↔ ROMarr staging bridge — T3

Status: Closed — PR #731 merged at d514dcb7. Lane: `feat/sdrl-romarr-bridge` (base `forgejo/main@6989aa926`). SSOT: `odd/tasks/romarr-as-code-plan.md` (en `main`).

## Specs

- **S7** — API medida en sandbox: `/api/health` público con `library_path:"/roms"`; `/api/roms` paginado; `/api/queue`; `/api/search` exige URL http(s); `/api/manual-import`, `/api/plugins`, `/api/settings`, `/api/sources`, `/api/system/status` → 404; sin `openapi.json`. Manual Import es flujo de UI (`/downloads` → scan → revisar plataforma y DAT → import → History/destino), no endpoint medido. `ROMARR_API_KEY` habilita la API con header `X-Api-Key`; `ROMARR_PASSWORD` no.
- **S8** — Fronteras arquitecturales inmutables: ADR-129 (un solo writer de `media/games`), RomM como frontend de biblioteca, DAT/checksum como identidad, procedencia registrada (PR #697: ya no se exige pero sí se registra), firmware/keys fuera del corpus, secretos por OpenBao/ExternalSecret nunca en git.

## Tasks

- **T3** — S7, S8 — route `feat/sdrl-romarr-bridge` — commit: `d514dcb7` (merge de PR #731; rama compartida, absorbió `forgejo/main` con el merge `42c0a493c`).

## Log

**L1** — Usuario (verbatim): «Ok, empezá a ejecutar todo lo pendiente y documentar todos los huecos. T2, T3, T4 y T5 de punta a punta.»

**L2** — Lane abierta con `wt switch --create --base forgejo/main --no-cd feat/sdrl-romarr-bridge`; marker `🔗 ODD ROMarr T3`. Adaptador de staging: archivos admitidos por ROMarr entran a `sdrl_dats.py` + `Engine.promote`; sin cambio de writer de `media/games`.
