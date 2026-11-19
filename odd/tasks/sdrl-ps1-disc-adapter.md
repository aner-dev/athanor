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

- **T1** — S2-S7 · `gentle-ai-worker` A · helper DAT + adapter PS1 + registry + tests sintéticos · commit `351aeacb0`.
- **T2** — S2, S4, S5, S6 · `gentle-ai-worker` B · docs de uso, límites y frontera legal · commit `fadeced70`.
- **T3** — S1-S7 · parent inline · verificación, PR, review nuevo, merge y post-merge · commit de cierre.

## Log

**L1** — 2026-11-19, usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»

**L2** — PR #678 mergeado; post-merge testing en worktree throwaway: 36 tests OK, `py_compile` OK, `bash -n` OK. Lane abierta desde `forgejo/main@524ca3de`.

**L3** — Commit #1 `c7d94b68`. T1/T2 despachados en paralelo. T1 terminó `interaction_required` porque habilitar la fuente PS1 rompía 3 aserciones del registry en `tests/scripts/test_sdrl.py`; se autorizó la edición derivada de ese archivo, se actualizaron las aserciones para exigir exactamente una firmware source habilitada y una game source PS1 habilitada, y las 77 tests pasan.

**L4** — Reconciliación de seam: el id canónico es `ps1-own-media` (registry), no `psx-disc-own-media` (borrador de docs). El adapter escribe el `.m3u` de staging; `ps1-ingest.sh` escribe después el `.m3u` de los `.chd`. Un directorio puede contener varios `.cue` con orden natural; un directorio por disco es la forma explícita.

**L5** — Verificación: 77 tests OK (36 preexistentes + 41 nuevos), `py_compile` OK, `git diff --check` limpio, `check-doc-links` con 5 findings preexistentes fuera del diff. Work-unit `351aeacb0` (1336 líneas) es una sola conducta: helper DAT + adapter + registry + tests; no se parte artificialmente.

**L6** — Rama privada, sin upstream: rebase permitido. `git rebase forgejo/main` llevó la base de `524ca3de` a `16d13826`; quedan 3 commits locales y 0 behind.
