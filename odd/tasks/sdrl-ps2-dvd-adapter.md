# SDRL PS2 DVD adapter — own-media con verificación antes de CHD

Status: Active. Lane: `feat/sdrl-ps2-dvd-adapter` (base `forgejo/main` @ `1febf46c`, post-PR #682). Delivery: `ask-on-risk`. Runner: `python3 -m unittest discover -s tests/scripts -v`.

## Specs

- **S1** — Usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»
- **S2** — Tercer adapter de bytes-source: PS2, DVD iso → CHD con conversión después de verificar.
- **S3** — Reutilizar `sdrl_dats.py` y `scripts/sdrl.py`; no tocar `rom-acquire.py`.
- **S4** — Volcados propios por `SDRL_PS2_SOURCE_DIRS` e ISOs por `SDRL_PS2_DAT`; sin descarga.
- **S5** — Sólo `.iso` 2048; rechazar `.bin` 2352 o cualquier re-sectored que no pueda matchear el DAT. Verificar antes de `createdvd`.
- **S6** — Registro habilitado `ps2-own-media` con `own_media` y grantor nombrado; los demás placeholders siguen OFF salvo los ya implementados.
- **S7** — Tests sintéticos y docs; BIOS de PS2 queda fuera del corpus y no la produce el adapter.

## Tasks

- **T1** — S2-S6 · `gentle-ai-worker` A · adapter PS2 + registry + ajustes de aserciones + tests · commit `7ab163b2`.
- **T2** — S2, S4, S5, S7 · `gentle-ai-worker` B · guía y actualización de research/pipeline/índices · commit `d867581a`.
- **T3** — S1-S7 · parent inline · verificación, PR, review, merge, post-merge · commit pendiente.

## Log

**L1** — 2026-11-19, usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»

**L2** — PR #678, #680 y #682 mergeados con post-merge tests verdes. Lane abierta desde `forgejo/main@1febf46c`.

**L3** — Commit #1 `47d778b9`. T1/T2 despachados en paralelo, ambos `completed` sin `interaction_required`. Suite: 136 tests OK (110 preexistentes + 26 nuevos).

**L4** — ISO 2048 solamente; `.bin`/`.cue` y cualquier imagen diagnosticada como 2352 se rechazan antes de copiar. Verificación DAT previa a `createdvd`; la BIOS de PS2 no la produce ni la toca este adapter.

**L5** — Verificación: 136 tests OK, `py_compile` OK, `diff --check` limpio, base integrity PASS con base `1febf46c` (3 ahead, 0 behind).
