# SDRL N64 cart adapter — own-media con política de byte-order

Status: Active. Lane: `feat/sdrl-n64-cart-adapter` (base `forgejo/main` @ `92d01033`, post-PR #680). Delivery: `ask-on-risk`. Runner: `python3 -m unittest discover -s tests/scripts -v`.

## Specs

- **S1** — Usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»
- **S2** — Segundo adapter de bytes-source: N64, sin BIOS/firmware y con problema de byte-order.
- **S3** — Reutilizar `sdrl_dats.py` y el contrato `scripts/sdrl.py`; no tocar `rom-acquire.py`.
- **S4** — Aceptar volcados propios `.z64`/`.v64`/`.n64` por `SDRL_N64_SOURCE_DIRS` y DAT No-Intro por `SDRL_N64_DAT`; sin descarga.
- **S5** — Normalizar a `.z64` big-endian antes de verificar; el DAT BigEndian es la identidad. Un byte-order inválido se rechaza.
- **S6** — Registro habilitado `n64-own-cart` con `own_media` y grantor nombrado; los demás placeholders siguen OFF.
- **S7** — Tests sintéticos y docs; el dump real espera un cartucho propio y un dumper.

## Tasks

- **T1** — S2-S6 · `gentle-ai-worker` A · adapter N64 + registry + tests · commit `739e3dd8`.
- **T2** — S2, S4, S5, S7 · `gentle-ai-worker` B · guía y actualización de research/pipeline/índices · commit `642db58b`.
- **T3** — S1-S7 · parent inline · verificación, PR, review, merge, post-merge · commit pendiente.

## Log

**L1** — 2026-11-19, usuario (verbatim): «Ok perfecto, merchea SPR tira post merch y testing si es necesario y si no es necesario seguí ejecutando todo lo que sigue y que acabas de mencionar de punta a punta. Ejecuta todo. Aunque incluya varios PR obviamente.»

**L2** — PR #678 y #680 mergeados; post-merge tests verdes en ambos. Lane abierta desde `forgejo/main@92d01033`.

**L3** — Commit #1 `1c53d824`. T1 terminó `interaction_required` porque habilitar `n64-own-cart` rompía la aserción de unicidad en `tests/scripts/test_sdrl_ps1_disc.py`; se autorizó el edit derivado, se filtró por `platform=psx` y se renombró el test. Suite: 110 tests OK (77 preexistentes + 33 nuevos).

**L4** — Byte-order: detección por magic, normalización a `.z64` en staging, DAT BigEndian como identidad; el dump original nunca se reescribe.

**L5** — Rama privada, sin upstream: rebase permitido. Base `92d01033` → `3fd1d5e9`; 3 commits locales, 0 behind. Verificación: 110 tests OK, `py_compile` OK, `diff --check` limpio, base integrity PASS.
