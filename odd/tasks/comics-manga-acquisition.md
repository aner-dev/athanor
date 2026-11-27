# ODD: comics-manga-acquisition — planeamiento de adquisición torrent

Status: Closed. Date: 2026-11-20 (planning closed; last Status change).
Branch `pilot/comics-manga-acquisition`. Base: `forgejo/main@68e72fb5c`. Lane: `L2-L3 local`. Delivery: docs-only PR, `type:docs`; no workload, provider, tracker, VPN spend, Flux object or cluster mutation in this lane.

Evaluation question: can the homelab acquire western comics and manga torrents for the already-merged Komga reader, and which human decisions unblock each phase? No-enforcement default: this branch records verdicts and gates only; it does not enable a source, buy VPN service, deploy an app, or tick a provider row for the operator.

## Specs

- **S1**: `quiero torrentear Watchmen y la broma inmortal Shoker. Y 20th Century Boys, manga.` — capturar los ejemplos verbatim; `Watchmen` y `la broma inmortal Shoker` caen en cómics occidentales, `20th Century Boys` en manga; el título ambiguo requiere confirmación humana de obra/edición, no inferencia del agente.
- **S2**: `no tengo una pipeline para decirle a la gente` — inventariar la pipeline faltante desde provider/índice hasta el handoff al reader, respetando `comics/` y `manga/` como raíces separadas.
- **S3**: `Eso es komf/comictagger, mylar fork, etc etc?` — responder con tabla de veredictos para Prowlarr, qBittorrent/gluetun, Mylar3 fork, Suwayomi, komf y comictagger, separando "decidido" de "pendiente".
- **S4**: `empezá con ese ODD planning!` — producir este artefacto de planeamiento, validar su forma y devolver las compuertas humanas; no ejecutar adquisición.

## Tasks

- T1 (S1,S2,S3): `docs/research/comics-manga-acquisition-lane.md` — SSOT de planeamiento con tabla de componentes, ejemplos verbatim, decision gates G0–G3 y slices P1–P2 propuestos; sin tildar proveedores ni inventar dominios. Route: parent.
- T2 (S1,S3): `docs/research/INDEX.md` — una fila para el doc nuevo; el doc de research consume la topología, no la reescribe. Route: parent.
- T3 (S1): registro de decisiones humanas en el doc: obra/edición exacta, `coverage-gap` por fuente, selección de proveedor, obligación de seeding y presupuesto/VPN; el agente sólo prepara evidencia. Route: parent.
- T4 (S2,S3): sección de constraints técnicos como planeamiento — namespace `media`, CNP vía gluetun/qBit, claim RWO compartido con writer único, chart vehicle, overlays y clase de lane k3d; sin manifiestos. Route: parent.
- T5 (S4): validación docs-only — `scripts/check-odd-plan.sh` sobre este tracker, `scripts/check-doc-links.sh`, par `testing:workload`/`testing:contract` con resultado esperado `FILLED`/`INCOMPLETE`, `git diff --check`; cerrar tracker con evidencia real. Route: parent.
- T6 (S4): commits `-S -s`, push a `forgejo`, PR `type:docs` con template; merge sólo tras revisión fresca y token `mergeá`/`apruebo`. Route: parent.

## Log

- L1: usuario 2026-11-20 (verbatim): `Ok, entonces la adquisición de cómics manga todavía está pendiente. Es decir, no tengo una pipeline para decirle a la gente, che, quiero torrentear Watchmen y la broma inmortal Shoker. Y 20th Century Boys, manga. Todavía no, que falta para eso.` / `Eso es komf/comictagger, mylar fork, etc etc?` / `empezá con ese ODD planning!`
- L2: scouts 2026-11-20 (evidencia, no autorización): reader Komga mergeado (#587) y fix #602; adquisición/enrichment explícitamente fase 2 (`odd/tasks/manga-comics-reader.md:4`). Mylar3 fork, Suwayomi, komf y comictagger son candidatos pendientes (`docs/research/manga-comics-lane.md:71-74`; `docs/guides/arr-stack-topology.md:85`). Ningún índice comics/manga admitido; Prowlarr G1–G5 requiere `coverage-gap` y tick humano (`docs/guides/torrent-provider-criteria.md:37-41,164-170`). qBit está en `replicas: 0` hasta VPN paga (`apps/media/qbittorrent/base/helm-release.yaml:32-40`). Escritores montan `/data` sin `subPath`; consumidores usan `subPath` RO y un solo writer por subtree (`docs/adr/114-arr-stack-media-storage.md:19-22`; `docs/guides/arr-stack-topology.md:22-31,94-97`). PR #759 (closeout) sigue abierto: este lane no toca sus archivos ni agrega links `Supersedes` sobre un doc activo.
- L3: cierre 2026-11-20: `docs/research/comics-manga-acquisition-lane.md` creado con veredictos, taxonomía, G0–G3 y slices P1–P2; fila agregada a `docs/research/INDEX.md`. Scoped `scripts/check-doc-links.sh` PASS (2 files, 0 findings); `git diff --check` exit 0; repo-wide `scripts/check-doc-links.sh docs/research` mostró 5 findings preexistentes ajenos. Par `testing:contract` = `INCOMPLETE` offline (esperado) y `testing:workload` = `INCOMPLETE` porque `forgejo/main` aún trae el plan T0 de Komga (PR #759 no mergeado), no por este artefacto. Sin provider, VPN, manifiesto ni cluster tocados.
