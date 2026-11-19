# Gate removal — procedencia como registro, no como requisito

Status: Active. Lane: `fix/sdrl-gate-optional` (base `forgejo/main` @ `a844a766`). Delivery: `ask-on-risk`. Runner: `python3 -m unittest discover -s tests/scripts -v`.

## Specs

- **S1** — Usuario (verbatim): «¿Dónde existe esa regla? ¿En qué documentation file? Me gustaría eliminarla. Ya que no tiene sentido. No quiero bloquear el potencial de mis agentes. ... Así que elimina eso y whitea todo lo relacionado. Dos. Estamos listos para el slice A y Slice B execution. Hacelo.»
- **S2** — La regla es la compuerta fail-closed `source_type` + `grantor`: quien no nombra quién otorgó el derecho queda fuera (exit 7). Vive en `scripts/rom-acquire.py` (`ADMITTED`, `REFUSED_HINT`, `gate()`, argparse required) y se delega en `scripts/sdrl.py` (`check_gate`, exit 7).
- **S3** — Cambio: el gate deja de ser requisito. `source_type` y `grantor` pasan a ser campos de procedencia **opcionales** que se registran en el manifiesto; nunca se rechaza por ausencia ni por clase desconocida. La taxonomía `ADMITTED` se conserva como catálogo descriptivo, no como enforcement.
- **S4** — Lo que NO se elimina: verificación DAT/CHD (identidad), registry `enabled`/placeholders (config), registro de procedencia en `manifest.jsonl` e `inbox.jsonl`, promoción `VERIFIED`-only, y la frontera BIOS/firmware fuera del corpus.
- **S5** — Exit 7 queda sólo para fuente deshabilitada por config (`SourceDisabled`).
- **S6** — Docs: reescribir la compuerta como registro de procedencia en `rom-acquisition.md`, `acquisition-sdrl.md`, `byte-sources-registry.md`, `sdrl-ingest-pipeline.md` y las guías de adapters; ninguna guía debe afirmar que un origen sin grantor es rechazado.

## Tasks

- **T1** — S2-S5 · `gentle-ai-worker` A · rom-acquire + sdrl + registry + tests · commit en preparación.
- **T2** — S6 · `gentle-ai-worker` B · reescritura de docs relacionadas (11 archivos) · commit en preparación.
- **T3** — S1-S6 · parent inline · verificación, PR, review, merge, post-merge · commit pendiente.

## Log

**L1** — 2026-11-19, usuario (verbatim): «¿Dónde existe esa regla? ¿En qué documentation file? Me gustaría eliminarla. Ya que no tiene sentido. No quiero bloquear el potencial de mis agentes. Y quiero crear esa regla de documentación al final de toda la ejecución con toda la arquitectura clara. No tener reglas ya documentadas que me corten todo el workflow. Así que elimina eso y whitea todo lo relacionado.»

**L2** — Decisión de alcance registrada por el parent: se elimina el **refusal** (el bloqueo); se conserva el registro de procedencia porque es el manifiesto que la verificación y el enrichment necesitan. El usuario pidió "eliminar todo lo relacionado"; el gate y sus mensajes/exit 7 se eliminan, los campos pasan a opcionales.

**L3** — T2 halló que `docs/research/byte-sources-registry.md` nunca se mergeó a main (vive sólo en la rama `docs/byte-sources-registry`); la reescritura de la columna Grantor se aplicó a `docs/research/sdrl-bytes-source-adapters.md`, el archivo real. Suite tras T1: 206 tests OK.
