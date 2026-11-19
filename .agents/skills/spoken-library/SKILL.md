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
2. `ABS_TOKEN` en env (usuario `Admin`, host-plane). Sin token: STOP, pedirlo.
3. Topología aprobada (`docs/research/spoken-library-topology.md`): dos
   bibliotecas (`audiobooks`, `podcasts`), paths del claim existentes.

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
   curl -s -H "Authorization: Bearer $ABS_TOKEN" \
     -H 'Content-Type: application/json' \
     -d '{"name":"audiobooks","folders":[{"fullPath":"/audiobooks"}],
          "icon":"audiobookshelf","mediaType":"book","provider":"google"}' \
     https://audiobookshelf.athanor.local/api/libraries
   # podcasts: mismo shape, "mediaType":"podcast", provider itunes
   ```
   (`provider` es solo matcher de metadata; con NFO locales es inerte.
   ID de biblioteca devuelto → guardar en la nota de la obra.)
5. **Scan** vía API tras cada vendoreo batch (`POST /api/libraries/<id>/scan`).
6. **Nota PKM**: frontmatter (`origen`, `identidad`, `dedup`,
   `watch_status`) + compuerta a-d escrita. Sin nota que la cite, la obra
   no tiene asiento (puente PANSOFÍA).
7. **Progreso**: el poller (`scripts/sync-listening-log.sh` en cron)
   apenda hechos; el agente enriquece a demanda. Nunca interrogar en
   origen mobile: raw entra, en PC se refina.

## Prohibiciones

- Cero UI clicks fuera del setup inicial (`Admin` + garbage KeePassXC).
- Cero Goodreads/Amazon/Z-Library/Anna's Archive como fuentes (DENY del vault).
- Cero bibliotecas por dominio semántico en ABS (eso es del vault).
- Cero transcripción de lo que ya existe como texto (salvo override del operador).
