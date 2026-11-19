# SDRL GameCube adapter — own-media con verificación antes de RVZ

Status: Active. Lane: `feat/sdrl-gc-disc-adapter` (base `forgejo/main` @ `a2b7ac1b`, post-PR #684). Delivery: `ask-on-risk`. Runner: `python3 -m unittest discover -s tests/scripts -v`.

## Specs

- **S1** — Usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»
- **S2** — Cuarto adapter de bytes-source: GameCube, ISO 1:1 de CleanRip verificada antes de RVZ.
- **S3** — Reutilizar `sdrl_dats.py`, `sdrl.py` y helpers existentes; no tocar `rom-acquire.py`.
- **S4** — Volcados propios por `SDRL_GC_SOURCE_DIRS` y DAT Redump por `SDRL_GC_DAT`; sin descarga.
- **S5** — Verificar ISO contra DAT antes de cualquier conversión; `.bca` sidecar se conserva pero no altera la identidad. RVZ/RVZ verify queda aguas abajo.
- **S6** — Registro habilitado `gc-own-media` con `own_media` y grantor nombrado; PS3 placeholder sigue OFF.
- **S7** — Tests sintéticos y docs; GameCube no pide BIOS y el adapter no la genera.

## Tasks

- **T1** — S2-S6 · `gentle-ai-worker` A · adapter GC + registry + ajustes de aserciones + tests · commit pendiente.
- **T2** — S2, S4, S5, S7 · `gentle-ai-worker` B · guía y actualización de research/pipeline/índices · commit pendiente.
- **T3** — S1-S7 · parent inline · verificación, PR, review, merge, post-merge · commit pendiente.

## Log

**L1** — 2026-11-19, usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»

**L2** — PR #678, #680, #682 y #684 mergeados con post-merge tests verdes. Lane abierta desde `forgejo/main@a2b7ac1b`.

**L3** — Sin verificación aún. Próximo: commit #1 y despacho de T1/T2.
