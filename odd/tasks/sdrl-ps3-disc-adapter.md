# SDRL PS3 disc adapter — own-media, clave separada y Class B

Status: Active. Lane: `feat/sdrl-ps3-disc-adapter` (base `forgejo/main` @ `19bbffab`, post-PR #685). Delivery: `ask-on-risk`. Runner: `python3 -m unittest discover -s tests/scripts -v`.

## Specs

- **S1** — Usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»
- **S2** — Quinto y último adapter de esta serie: PS3, con clave de descifrado como artefacto separado.
- **S3** — Reutilizar `sdrl_dats.py`, `sdrl.py` y helpers existentes; no tocar `rom-acquire.py`; no implementar descifrado ni circumvention.
- **S4** — Volcados propios por `SDRL_PS3_SOURCE_DIRS`, DAT Redump por `SDRL_PS3_DAT` e identificadores de clave propios por `SDRL_PS3_KEY_IDS` (sólo nombres, nunca bytes).
- **S5** — Aceptar sólo ISO ya descifrada: firma ISO9660 `CD001` en `0x8000`; si falta, rechazar como `UNVERIFIED`/error con motivo de clave separada.
- **S6** — Registro habilitado `ps3-own-media` con `own_media` y grantor nombrado; ningún placeholder queda habilitado.
- **S7** — Scope Class B residual: PS3 con versión PC (57,4 % de notables) sigue siendo Clase A/Proton y no entra acá. Tests sintéticos y docs.

## Tasks

- **T1** — S2-S6 · `gentle-ai-worker` A · adapter PS3 + registry + ajustes de aserciones + tests · commit `dd29357e`.
- **T2** — S2, S4, S5, S7 · `gentle-ai-worker` B · guía y actualización de research/pipeline/índices · commit `9ef479a7`.
- **T3** — S1-S7 · parent inline · verificación, PR, review, merge, post-merge y reporte final · commit pendiente.

## Log

**L1** — 2026-11-19, usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»

**L2** — PR #678, #680, #682, #684 y #685 mergeados con post-merge tests verdes. Lane abierta desde `forgejo/main@19bbffab`.

**L3** — Commit #1 `f7b6adbc`. T1/T2 despachados en paralelo, ambos `completed`. Suite: 202 tests OK (167 preexistentes + 35 nuevos). Interpretación de S6 confirmada por el parent: «ningún placeholder habilitado» = se elimina el placeholder PS3 y los huecos abiertos de PS1/PS2/N64/GC permanecen declarados, nunca habilitados.

**L4** — ISO ya descifrada con `CD001` (ventana `0x8000`/`0x8001`); el identificador de clave se registra como nombre, nunca se abren bytes de clave; sin descifrado ni red.

**L5** — Rama privada, sin upstream: rebase permitido. Base `19bbffab` → `0a98034b`; 3 commits locales, 0 behind. Verificación: 202 tests OK, `py_compile` OK, `diff --check` limpio, base integrity PASS.
