---
name: spoken-library
description: "Trigger: crear biblioteca ABS, gestionar audiobookshelf por API, vendorear audiolibro, clasificar podcast vs audiolibro, biblioteca hablada. Opera la spoken library end-to-end sin UI: API nativa, frontmatter P0, dedup gate."
license: Apache-2.0
---

# Spoken Library — ABS + vault, todo por API

Scope: repo + host. Sin MATERIAL secreto (el token viaja por env del
host-plane, nunca en el repo ni en el chat). Sin UI salvo el setup inicial.

## Precondiciones (verificar, no asumir)

1. ABS corriendo y reachable (`GET /ping` 200 en `audiobookshelf.athanor.local`).
2. `ABS_API_KEY` en env (API Key del usuario `Admin`, host-plane; record
   `secret/host/agent/abs`, clave `abs_api_key`). `ABS_TOKEN` queda como alias
   legacy del token deprecado. Sin credencial: STOP, pedirla; nunca por chat.
3. Topología aprobada (`docs/research/spoken-library-topology.md`): dos
   bibliotecas (`audiobooks`, `podcasts`), paths del claim existentes.
4. Prueba de credencial: `GET /api/me` → 200. Con API Key, `GET /api/authorize`
   devuelve 404 (medido en T6): no es señal de credencial inválida. El listado
   de una biblioteca expone `results` (no `items`) en ABS v2.38.0.

## Procedimiento

1. **Clasificar** cada URL: `content_type` (heurística yt-dlp + override).
   `podcast|audiolibro → audio-only` (`jellyfin_audio`); `video → video`.
2. **Gate de dedup** (workstation-side, antes de gastar CPU): match
   título/autor vs biblioteca de texto. Match → linkear, no transcribir.
   Voz del operador → siempre gap.
3. **Vendorear** a `/data/media/{audiobooks,podcasts}/` + sidecars. El
   Job de transcripción corre sobre el inbox y deja el `.md` al lado.
4. **Crear/verificar bibliotecas por API** (nunca UI):
   ```bash
   curl -s -H "Authorization: Bearer $ABS_API_KEY" \
     -H 'Content-Type: application/json' \
     -d '{"name":"audiobooks","folders":[{"fullPath":"/audiobooks"}],
          "icon":"audiobookshelf","mediaType":"book","provider":"google"}' \
     https://audiobookshelf.athanor.local/api/libraries
   # podcasts: mismo shape, "mediaType":"podcast", provider itunes
   ```
   (`provider` es solo matcher de metadata; con NFO locales es inerte.
   ID de biblioteca devuelto → guardar en la nota de la obra.)
5. **Verificar el archivo bajado** con `ffprobe` (duración, tamaño, canales);
   sin escribir nada. Un archivo truncado se reporta y se detiene antes del
   gate de optimización.
6. **Optimización de audio — OBLIGATORIA para TODO audiolibro**: antes de crear
   el ítem ABS ni disparar el scan (paso 7), invocar la skill `audio-optimization`
   (`.agents/skills/audio-optimization/SKILL.md`). Aplica el preset default
   `opus40` a todo audiolibro descargado para ABS; ningún re-encodeo por criterio
   propio. Presets, regla de one-pass, tolerancias y prohibición de UI viven en
   `docs/conventions/audio-optimization.md` (SSOT); el harness de conversión es
   `scripts/abs-audio-optimize.py` y la guía operativa es
   `docs/guides/spoken-library-audio-optimization.md`. El reemplazo en vivo
   exige backup verificado y autorización explícita; sin eso, STOP.
7. **Scan** vía API tras cada vendoreo batch (`POST /api/libraries/<id>/scan`),
   ya con el audio optimizado.
8. **Nota PKM**: frontmatter (`origen`, `identidad`, `dedup`,
   `watch_status`) + compuerta a-d escrita. Sin nota que la cite, la obra
   no tiene asiento (puente PANSOFÍA).
9. **Progreso**: el poller (`scripts/sync-listening-log.sh` en cron)
   apenda hechos; el agente enriquece a demanda. Nunca interrogar en
   origen mobile: raw entra, en PC se refina.

## Enriquecimiento de metadata (normativa T1)

Antes de tocar metadata o portada de un ítem, leer estas tres fuentes (en este orden):

- `docs/conventions/spoken-library-metadata-as-code.md` — norma: dueño por plano/campo, compuerta de
  fuentes, precedencia, idempotencia y rollback.
- `docs/guides/spoken-library-metadata-enrichment.md` — operación: `--check` → `--dry-run` →
  `--apply` → readback por `GET`, segunda corrida y troubleshooting.
- `docs/research/abs-metadata-api-surface.md` — evidencia API verificada vs no verificada.

Invariantes API (no negociables):

- `narrators` es `string[]` con agregación a nivel biblioteca: no hay entidad CRUD de narrador.
- `stats` son calculadas por el servidor: se leen por API, nunca se escriben ni se declaran.
- La portada es local: `cover.mode` `local_path` (preferido) o `repo_file`; `PATCH` selecciona ruta,
  `POST` sube bytes. Sin fetch de URL ni cambio de CNP en este slice.
- `match` es explícito (`overrideCover`/`overrideDetails`) y requiere allowlist del operador: el scan
  local no busca providers. El orden default de `metadataPrecedence` NO está verificado: no depender de él.

## Metadata Enrichment Discovery (pre/post-vendoreo)

Cuando la metadata P1 todavía no está declarada, se deriva de la fuente de vendoreo, no de la memoria
del operador. Norma completa:
[`.agents/skills/spoken-library/references/metadata-enrichment-discovery.md`](references/metadata-enrichment-discovery.md).

La captura se hace con `yt-dlp --dump-single-json --skip-download --no-playlist` sobre la URL pública
del video; el dump es caché efímera fuera del repo y se identifica por sha256 en `provenance[]`. La CLI
de discovery es `python3 scripts/abs-metadata-discover.py --check --info <dump> --title <title.json>
--cover <thumbnail>`: `--check` imprime el candidato sin escribir; la corrida sin `--check` actualiza
el spec y la portada local. El candidato trae marcadores de confianza; las celdas no deterministas pasan
por revisión antes de entrar en `title.json`. Después se usan los comandos ya documentados
(`--check` → `--dry-run` → `--apply` → readback). Sin UI clicks, sin providers nuevos y sin inventar
un nombre humano: esta sección no relaja ninguna de las prohibiciones de abajo.

## Prohibiciones

- Cero UI clicks fuera del setup inicial (`Admin` + garbage KeePassXC).
- Cero Goodreads/Amazon ni las fuentes denegadas del vault como fuentes: See XREF-009 in docs/research/external-research-index.md (DENY del vault).
- Cero Google Books como fuente (prohibido por `docs/research/spoken-library-topology.md:22-23`).
- Cero proveedores por defecto: sólo `match` explícito con allowlist del operador.
- Cero portadas fetched por URL desde el applier (sería egress + cambio de CNP; otro slice).
- Cero bibliotecas por dominio semántico en ABS (eso es del vault).
- Cero transcripción de lo que ya existe como texto (salvo override del operador).
