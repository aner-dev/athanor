---
tags: [ntfy, watchers]
---

# RAG no justifica Qdrant todavía; el topic externo no reusa sufijo y los 4 `athanor-*` ya existen

## Context

Comparando memoria operativa (gentle-shell + Engram, SQLite FTS, 8.7 MB de texto en 3417 `.md`) contra RAG + rerank para el PKM y una futura biblioteca de PDFs, armé `scripts/check-rag-readiness.sh`: cuenta PDFs, MB de texto real (`.md`+`.txt`, nunca el PDF sin extraer) y un contador mensual de `miss-difuso` (`--miss`). Pasa a `READY` solo con 2 de 3 (≥2000 PDFs, ≥2048 MB texto, ≥20 miss/mes). Estado actual: `pdfs=112, texto=8MB, miss=0` → `NOT-READY`.

Al cablear el push surgió la duda: si ya hay 4 topics fijos (`athanor-critical/system/services/flux`), ¿por qué mintar `openssl rand -hex 16` por topic? ¿No alcanza con reusar un sufijo (`<topic>-<hex>`) y guardar la referencia en la skill?

## Surprise

Tres correcciones, todas estructurales.

**1. Los 4 ya existen y no llevan random.** `apps/observability/ntfy/base/README.md:28-29,56,218-221` mapea `flux-producer → athanor-flux` y `vma-producer → athanor-critical/system/services`, provisionados vía `NTFY_AUTH_USERS/_ACCESS/_TOKENS` desde el Secret SOPS `ntfy-server-auth`. Recrearlos sería rotar credenciales vivas (tumba Flux y VMAlertmanager hasta reconciliar). Solo se rota por leak, pérdida de PVC/DB o baja de user (`ntfy-topics-and-auth.md` §5).

**2. El `openssl` no es para esos 4, es para el plano externo.** En `ntfy.sh` no hay login: el nombre impredecible **es** la auth (`watcher-scripts.md`, tópicos `homelab-*`). Reusar el mismo hex en `homelab-x-<hex>` y `homelab-y-<hex>` convierte una filtración en enumeración total por prefijos conocidos. Un topic por source, un random por topic, sin excepciones.

**3. Ningún token o topic-capability va a la skill ni al chat.** En git solo FORMA (nombres de env vars, shapes, paths), nunca MATERIAL (valores). La skill ya rutea sin valores: tabla clase-consumidora → topic + severidad en la URL. Y el mint es ritual humano a propósito: si el agente lo minta y lo pega, la capability transitó transcript/log/commit y nació quemada. Mint ojos-solo → tipear en la app → instalar en runtime host (`/etc/*.env` o env del cron) → verificar por efecto → `rm` del `.new`.

El arr-stack quedó afuera del watcher a propósito: música/pelis/anime/comics son binarios con índice propio (Lidarr/Radarr/Jellyfin/MusicBrainz), no texto preguntable.

## Next time

Antes de pedir "creá los tokens y documentalos", preguntar en qué plano viven (self-hosted con ACL vs externo por oscuridad) y qué es secreto en cada uno (token `tk_…` vs nombre del topic). Si la respuesta es "el nombre es la auth", el humano minta y el agente nunca lo ve.
