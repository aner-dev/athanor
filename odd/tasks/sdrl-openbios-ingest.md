# SDRL OpenBIOS ingest — engine y pipeline hasta el bytes-source

Status: Active. Lane: `feat/sdrl-openbios-ingest` (base `forgejo/main` @ `1d1e3195f`). Delivery: `ask-on-risk`. Runner: `python3 -m unittest discover -s tests/scripts -v` + `bash -n` + `scripts/check-doc-links.sh`.

## Specs

- **S1** — Usuario (verbatim): «Ok, perfecto, entonces tenemos que generar el adapter para que use OpenBios MIT Y Diseñar toda la pipeline y engine hasta llegar al punto de necesitar la bytes source. A ese punto quiero llegar. Es decir, asegurar el método de ir a Enrichmen. La topología de donde va a ir los bytes, la integración en el R stack y gammar, la config de Duck Station y demás simuladores, etc. Así luego llegamos al punto de decidir las source de los bytes. ¿Qué pensás? ¿Es esa la mejor implementación? Si es así, abrir el link y ejecutarlo. Y decime si podemos seguir planeando y ejecutar también en paralelo la bytes source. O deberíamos esperar a esta infrastructure como una dependencia de eso. Es importante que me digas esto, así no perdemos tiempo y ejecutamos en paralelo. O lo dejamos claro como dependencia y esperamos.»
- **S2** — Decisión arquitectónica: elAdapter OpenBIOS MIT es una **firmware source**, no una game-bytes source. Se implementa primero porque es legal, verificable y permite ejercitar todo el engine sin ROMs con copyright.
- **S3** — Contrato: `SourceDriver.resolve(query) -> Candidate[]`, `SourceDriver.fetch(candidate, destination) -> Artifact`. El engine reutiliza `scripts/rom-acquire.py` para compuerta (`source_type` + `grantor`) y manifiesto; no duplica `ADMITTED`.
- **S4** — Enrichment es una etapa **post-admisión y post-verificación**: el engine emite `~/roms/enrichment/inbox.jsonl` con `sha256`, `platform`, `title`, `source_type`, `grantor`, `verification` y ruta. No se enriquece bytes sin identidad verificada; la metadata es caché, no autoridad.
- **S5** — Topología: `incoming/` (cuarentena) → `verified/` (DAT/CHD verified) → `library/` (writer único, luego `media/games/<platform>/` vía RomM RO). Firmware/firmware provenance vive fuera del corpus, en la config del emulador.
- **S6** — Gamarr queda como referencia de registry/candidates/import-mode, nunca como dependencia ni writer de `media/games`. La integración con el R stack respeta ADR-128 (un solo writer), ADR-045 y el mount contract L0.
- **S7** — Perfiles de emulador: DuckStation con OpenBIOS MIT en `~/.config/duckstation/bios/openbios.bin`; PCSX2, Dolphin, gopher64, RPCS3 y shadPS4 documentados con su requisito de firmware y su ruta, sin proveer archivos propietarios.
- **S8** — Paralelismo: el contrato, los stubs y la research de bytes-source pueden avanzar en paralelo; los adapters reales de bytes-source dependen del contrato que este slice fija. No se espera a la infraestructura completa para planear fuentes.

## Tasks

- **T1** — S2, S3, S4 · `gentle-ai-worker` A · engine SDRL + registry + enrichment handoff + tests sintéticos · commit pendiente.
- **T2** — S2, S7 · `gentle-ai-worker` A · adapter OpenBIOS MIT + firmware provenance + perfil DuckStation · commit pendiente.
- **T3** — S4, S5, S6, S7 · `gentle-ai-worker` B · guías de topología, integración arr-stack/Gamarr, Enrichment y perfiles de emuladores · commit pendiente.
- **T4** — S8 · `gentle-ai-explore` · research read-only de bytes-source adapters (PS1/PS2/N64/GC/PS3), sin implementación · commit pendiente (hallazgos).
- **T5** — S1–S8 · parent inline · verificación integrada, base integrity y cierre honesto · commit pendiente.

## Log

**L1** — 2026-11-19, usuario (verbatim): «Ok, perfecto, entonces tenemos que generar el adapter para que use OpenBios MIT Y Diseñar toda la pipeline y engine hasta llegar al punto de necesitar la bytes source. A ese punto quiero llegar. Es decir, asegurar el método de ir a Enrichmen. La topología de donde va a ir los bytes, la integración en el R stack y gammar, la config de Duck Station y demás simuladores, etc. Así luego llegamos al punto de decidir las source de los bytes. ¿Qué pensás? ¿Es esa la mejor implementación? Si es así, abrir el link y ejecutarlo. Y decime si podemos seguir planeando y ejecutar también en paralelo la bytes source. O deberíamos esperar a esta infrastructure como una dependencia de eso. Es importante que me digas esto, así no perdemos tiempo y ejecutamos en paralelo. O lo dejamos claro como dependencia y esperamos.»

**L2** — Lane abierta: `wt switch --create --base forgejo/main --no-cd feat/sdrl-openbios-ingest`; worktree `/home/aner/workspaces/homelab.feat-sdrl-openbios-ingest`; base verificada `1d1e3195f`. Marker `🚧 ODD SDRL ingest`.

**L3** — Respuesta a la pregunta de paralelismo: **sí, se puede planear y ejecutar research de bytes-source en paralelo**; la implementación de adapters reales de bytes-source queda como dependencia del contrato fijado en T1, no de toda la infraestructura terminada.

**L4** — Sin verificación aún. Próximo: commit #1 del tracker y despacho de T1/T2/T3/T4.
