# Emu config-as-code — DuckStation declarativo + smoke

Status: Active. Lane: `feat/sdrl-emu-as-code` (base `forgejo/main` @ `7a49e55c`, post-PR #697). Delivery: `ask-on-risk`. Runner: `python3 -m unittest discover -s tests/scripts -v`.

## Specs

- **S1** — Usuario (verbatim, parte): «no tenemos... para todos los simuladores y todas las configuraciones que estén involucradas en este Art Games setup... La forma de controlarlo y configurar todo through API GitOps way, es decir, código y files, config files?» — y luego: «Estamos listos para el slice A y Slice B execution. Hacelo.»
- **S2** — Slice A: perfil declarativo de DuckStation en el repo (`config/arr-stack/emu/duckstation.toml`) aplicado por un script idempotente (`scripts/emu-apply.py`) sobre `~/.config/duckstation/settings.ini`; convención `docs/conventions/runtime-settings-as-code.md`: declarado como data, aplicado por script, nunca tildado en la UI.
- **S3** — El applier gestiona **sólo las claves del perfil** (merge quirúrgico, preserva el resto del settings.ini), crea backup one-time antes de la primera escritura gestionada, y verifica por readback. `--check` detecta drift.
- **S4** — BIOS selection declarada: las tres regiones apuntan a `openbios.bin` (el firmware ya es fuente habilitada del registry, MIT). El firmware NO se versiona en el repo.
- **S5** — Slice B: smoke end-to-end por efecto — firmware presente (fetch por `sdrl.py firmware --source openbios-mit` si falta), config aplicada, y DuckStation arrancando sin `No BIOS image found`; verificación por log/timeout con `xvfb-run` si no hay DISPLAY.
- **S6** — El molde es repetible para PCSX2/Dolphin/gopher64/RPCS3; esta slice sólo aterriza DuckStation y deja el patrón documentado.

## Tasks

- **T1** — S2-S4, S6 · `gentle-ai-worker` A · perfil + applier + tests sintéticos · commit en preparación.
- **T2** — S5, S6 · `gentle-ai-worker` B · smoke script + guía as-code + actualización de pipeline/índices · commit en preparación.
- **T3** — S1-S6 · parent inline · fetch real (canoeboot), apply real, smoke 3/3 PASS, PR/review/merge/post-merge · commit en preparación.

## Log

**L1** — 2026-11-19, usuario (peticiones verbatim del plan A/B y de config-as-code registradas en la conversación; S1 es el extracto literal).

**L2** — Host verificado: `~/.config/duckstation/settings.ini` existe (estado real legible), `xvfb-run` disponible, `duckstation-nogui` ausente. El applier aprenderá el schema del settings.ini real.

**L3** — T1/T2 terminaron. T2 arregló el aislamiento XDG tras detectar que un ensayo de boot dejó que DuckStation escriba defaults en la config real (9847→9958 bytes; ninguna clave del perfil). La URL canónica del OpenBIOS daba 404: el parent verificó que la fuente viva es el tarball de Canoeboot (`26.11rev12/roms/…-pcsx-redux-default.tar.xz`, miembro in-memory `elf/pcsx-redux/default/default/noconfig/openbios.bin`), con anomalía declarada: el `.sha256` upstream no matchea el tarball servido (propio `11f6988e…`, declarado `c4b8303f…`); la identidad sigue siendo tamaño+firma del `.bin`.

**L4** — Ejecución real en el host: `sdrl.py firmware --source openbios-mit` → `VERIFIED` con provenance al lado; `emu-apply.py` → 6 updated / 3 unchanged, backup `settings.ini.bak-20261119T175433Z`, `--check` sin drift; `emu-smoke.sh` → **3/3 PASS** (firmware, config, boot bajo xvfb 28s sin `No BIOS image found`). Boot sigue siendo evidencia negativa (sin imagen de disco), hueco ya declarado en la guía.
