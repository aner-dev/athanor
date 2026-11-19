# SDRL PS1 disc adapter — own-media con verificación DAT

Status: Active. Lane: `feat/sdrl-ps1-disc-adapter` (base `forgejo/main` @ `524ca3de`, post-PR #678). Delivery: `ask-on-risk`. Runner: `python3 -m unittest discover -s tests/scripts -v`.

## Specs

- **S1** — Usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»
- **S2** — Primer adapter de bytes-source: PS1, porque exercisea la cadena completa y destraba el test de FF7.
- **S3** — Reutilizar el contrato ya mergeado en `scripts/sdrl.py`; no modificar `rom-acquire.py` ni duplicar compuerta/manifiesto.
- **S4** — El adapter acepta volcados propios `.cue/.bin` por variables de entorno o payload del candidato; nunca descarga ROMs ni BIOS.
- **S5** — Verificación DAT por tamaño + CRC32 (y MD5/SHA1 cuando el DAT los trae), con fixtures sintéticos. Sin DAT o con mismatch: `UNVERIFIED`, y `promote` debe rechazarlo.
- **S6** — Soporte multi-disco con `.m3u` para FF7, preservando orden de discos.
- **S7** — Registro habilitado con `source_type=own_media` y grantor nombrado; ninguna fuente comercial habilitada.

## Tasks

- **T1** — S2-S7 · `gentle-ai-worker` A · helper DAT + adapter PS1 + registry + tests sintéticos · commit pendiente.
- **T2** — S2, S4, S5, S6 · `gentle-ai-worker` B · docs de uso, límites y frontera legal · commit pendiente.
- **T3** — S1-S7 · parent inline · verificación, PR, review nuevo, merge y post-merge · commit pendiente.

## Log

**L1** — 2026-11-19, usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»

**L2** — PR #678 mergeado; post-merge testing en worktree throwaway: 36 tests OK, `py_compile` OK, `bash -n` OK. Lane abierta desde `forgejo/main@524ca3de`.

**L3** — Sin verificación aún. Próximo: commit #1 del tracker y despacho de T1/T2.
