# ROMarr over Gamarr — re-apuntar la doctrina SDRL a la referencia viva

Status: Active. Lane: `docs/romarr-over-gamarr` (base `forgejo/main` @ `65d27ce4`, rama privada, sin upstream). Delivery: `ask-on-risk`. Runner: `scripts/check-doc-links.sh` + `git diff --check`.
Lane **docs-only**: no toca engine, registry, tests ni manifiestos. Cero MATERIAL secreto.

## Specs

- **S1** — Decisión del operador (2026-11-19): Gamarr no es necesario. **ROMarr** (`github.com/BlizzHacker/romarr`, MIT, ecosistema RomM) pasa a ser la referencia viva del contrato SDRL. Gamarr se evaluó el 2026-11-18 (`docs/research/gamarr-evaluation.md`) y **nunca se integró**, así que no hay código que refactorizar: lo que hay es doctrina que re-apuntar. La evaluación en sandbox de ROMarr es su propia lane, posterior a este re-apuntado.
- **S2** — `docs/conventions/acquisition-sdrl.md` §5: ROMarr reemplaza a Gamarr como implementación de referencia, con mapeo por pieza a sub-función (registry de fuentes = plugins de ROM Hub + config de `sources`; cliente de búsqueda = *interactive search* con scores y razones; parser de listings = source plugins; resolver de transporte = clientes torrent/NZB/Usenet con NNTP embebido; scoring = scores/razones de la búsqueda interactiva; handoff = cola + download clients; import & organize = import + `IMPORT_MODE` `hardlink`/`move`). Las lecciones de Gamarr que siguen verdaderas —`hardlink` para lo que sigue sembrando, el registry como config— se conservan, y `gamarr-evaluation.md` queda citado como registro histórico de por qué se rechazó el primer candidato (mono-autor, superficie más débil). Gamarr no es dependencia y ROMarr tampoco.
- **S3** — `docs/guides/sdrl-ingest-pipeline.md`: toda mención a Gamarr cita ROMarr o la evaluación histórica; ninguna sobrevive como referencia vigente.
- **S4** — `docs/research/videogames-lane.md`: la frase de Prowlarr/Gamarr gana el puntero a ROMarr.
- **S5** — `docs/research/INDEX.md` y `docs/guides/README.md`: las filas de `gamarr-evaluation.md` sobreviven marcadas «(histórico)», y se agrega el puntero a `docs/research/romarr-evaluation.md` marcado «evaluación pendiente en sandbox».
- **S6** — `docs/research/romarr-evaluation.md`: **esqueleto**, no resultados — qué es ROMarr (MIT, `ghcr.io/blizzhacker/romarr`, verificación por DAT vía igir, plugins de ROM Hub, conector MCP, ecosistema RomM), la hipótesis de integración (cubre la mitad `resolve`/`fetch` del contrato; el engine conserva verificación, promoción y enriquecimiento; ADR-129 §2: la biblioteca de ROMarr apunta a su propio directorio o a `verified/`, nunca a `media/games`) y el protocolo de evaluación en sandbox (`podman --network none`, respeto de archivos ajenos, superficie de escritura, fuentes habilitadas de fábrica, `IMPORT_MODE`, superficie de API, bus factor). Ningún resultado inventado.

## Tasks

- **T1** — S2 · `gentle-ai-worker` · `docs/conventions/acquisition-sdrl.md`: §5 reescrita (tabla de piezas → sub-función, tabla de rechazos, lecciones que sobreviven) y referencia de §8.
- **T2** — S3 · `gentle-ai-worker` · `docs/guides/sdrl-ingest-pipeline.md` §4 y §15.
- **T3** — S4, S5 · `gentle-ai-worker` · `docs/research/videogames-lane.md`, `docs/research/INDEX.md`, `docs/guides/README.md`.
- **T4** — S6 · `gentle-ai-worker` · `docs/research/romarr-evaluation.md` (esqueleto + protocolo).
- **T5** — S1–S6 · parent · verificación integrada (`scripts/check-doc-links.sh`, `git diff --check`), revisión de seam entre S2 y S6 y cierre honesto.

## Log

**L1** — 2026-11-19, decisión del operador: Gamarr no hace falta; ROMarr es el reemplazo como referencia viva del contrato SDRL. Se registra además el hecho que hace barato el cambio: Gamarr se evaluó y se descartó, pero **nunca se integró**, así que la lane es doctrina, no refactor.

**L2** — Lane abierta en `docs/romarr-over-gamarr`, worktree `/home/aner/workspaces/homelab.docs-romarr-over-gamarr`, base verificada `65d27ce4` (= `forgejo/main`). Sin scouts: siete archivos, una sola área (documentación), ruteo directo.

**L3** — Ejecución de T1–T4 en un solo hilo de escritura. Se eligió mapear por **nombre** de sub-función (y no por número) allí donde el pedido y `acquisition-sdrl.md` §2 podían numerar distinto: `verify` y `promote` son del engine por definición de §2/§4, así que ninguna pieza de ROMarr se documenta como dueña de ellas.

**L4** — Verificación: `scripts/check-doc-links.sh` queda con las **6 findings preexistentes del árbol base** —idénticas antes y después de esta lane, ninguna en los archivos tocados— y `git diff --check` limpio. Las seis son ajenas a este alcance y se reportan sin tocar: `docs/guides/sso-break-glass.md` (`base/networking/cnp.yaml`), `docs/research/droiddesk-edge.md` (`docs/conventions/mobile-integration.md`), `docs/research/postmortem-2026-11-18-gh-cli-popups.md` (`tests/scripts/test-gh-harness.sh`), y tres en `docs/research/spoken-audio-preset.md` (`helpers/media_quality.yaml`, `plugins/audio_extract.py`, `prebuilt_presets/music/singles.yaml`). Sin commit, sin push, sin PR: la lane entrega el change vivo para revisión del parent.

**L5** — Siguiente lane (fuera de este alcance): ejecutar el protocolo de S6 en sandbox y convertir el esqueleto en evaluación medida, con el mismo molde que `gamarr-evaluation.md` (aislado, hashes antes/después, sin apuntar la salida al corpus real).
