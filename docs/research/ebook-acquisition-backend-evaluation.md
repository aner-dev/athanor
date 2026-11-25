# Evaluación de backends de adquisición de eBooks: rsoul, Stacks, Readarr

**Veredicto (2026-11-22): no integrar rsoul ni Stacks.** Stacks es una cola de descargas de un proveedor de adquisición denegado, no un motor de ebooks (See XREF-002 in docs/research/external-research-index.md); rsoul es un puente que consume la *wanted list* de Readarr y delega el import en Readarr. Readarr está archivado y su cadena de metadata es inusable. El carril de ebooks sigue siendo el piloto de Chaptarr, y la adquisición con egreso queda como feature separada (See XREF-001 in docs/research/external-research-index.md).

## Pregunta y alcance

Evaluar si `insanemal/rsoul` + `Stacks` pueden servir como "engine" de un pipeline de adquisición de literatura (ebooks y PDF), si sustituyen a Readarr, y si el ROI justifica integrarlos en el cluster. No cubre audiobooks: ADR-121 elige Audiobookshelf, y rsoul no tiene superficie `m4b`/`mp3` ni API de ABS.

## Respuesta rápida

| Capa | Herramienta | Qué hace | Qué **no** hace |
| --- | --- | --- | --- |
| Catálogo + *wanted list* + metadata + import | Readarr (archivado) / Chaptarr (piloto) | decide qué falta, resuelve ediciones, importa a librería | — |
| Descarga | slskd (Soulseek), Stacks (proveedor denegado), qBittorrent | baja bytes y reporta estado | no decide qué libro falta, no importa |
| Automatización entre ambas | rsoul | lee la wanted list, busca, encola, monitorea, dispara el scan de import | no es catálogo, no es lector, no es motor |
| Librería / reproducción | Audiobookshelf (audiobooks), lector de ebooks **sin decidir** | sirve y organiza | no generaba la wanted list |

La confusión está en el nombre: "Stacks" suena a stack completo, pero es **un gestor de cola de descargas**. Llamar "engine" a esta capa mezcla tres responsabilidades que en el arr-stack están separadas.

## Modelo de capas

```
(wanted list + metadata)  ->  (descarga)  ->  (librería / lector)
   Readarr / Chaptarr          slskd / Stacks      ABS / lector de ebooks
            ^                                            |
            +---------- rsoul cierra el ciclo -----------+
```

Sin la primera capa, rsoul no tiene entrada: `upstream:rsoul/search.py:16-22` consulta `wanted/missing` y `wanted/cutoff` de Readarr; `upstream:rsoul/workflow.py:114-129` pide las ediciones a Readarr; `upstream:rsoul/postprocess.py:413` dispara `DownloadedBooksScan` para importar. Quitar Readarr no simplifica el sistema: lo deja sin qué buscar y sin dónde importar.

## Evidencia

### rsoul

- Fork de Soularr reescrito para Readarr; ~55-56 estrellas, 2 forks, creado 2025-03-30, GPL-3.0. Actividad reciente del autor, pero bus factor bajo. Imagen `mephistopheles1/rsoul:latest`; `docker-compose.yml` con intervalo de 300 s.
- Formatos reales: `preferred_formats = epub,azw3,mobi` (`upstream:config.ini`, `upstream:rsoul/workflow.py:108-112`, `upstream:rsoul/backends/base.py:89`). El backend de Stacks fija `ext=epub&ext=mobi&ext=azw3` (`stacks_backend.py:152`). Los validadores de metadata cubren EPUB/AZW3/MOBI (`postprocess.py:173,181,226,291`).
- PDF **no** tiene flujo: aparece como ejemplo en un docstring (`upstream:rsoul/match.py:59`) y en un test (`upstream:tests/test_matching.py:75`). Poner `pdf` en `preferred_formats` es configuración no validada, no soporte.
- Sin audiobooks: no hay `m4b`/`mp3` ni integración con ABS. Los wrappers Lidarr/Sonarr/Radarr existen en `readarr_api/` pero `rsoul.py` solo usa el cliente de Readarr.
- Riesgo de calidad: `postprocess.py:580-584` omite la validación de metadata para resultados de Stacks ("trust denied-source matching").
- Riesgo de secretos: `config.ini` guarda API keys en texto plano; en este cluster el estándar es SOPS + Teller / ESO, así que habría que rediseñar la inyección de credenciales.
- Arquitectura sí es buena como referencia: backends pluggables (`slskd`, `stacks`), matching multicapa, resume persistente en `grab_list_state.json`, tests de matching.

### Stacks

- Upstream: `zelestcarlyone/stacks`, a lightweight download manager for a denied acquisition corpus; the verbatim description and provenance are in See XREF-002 in docs/research/external-research-index.md. ~861 estrellas, 64 forks, 26 issues abiertas, no archivado; último commit `v1.3.0` 2026-03-03, con nota del release: "a bit rushed … there might be some bugs still left".
- API: health/status, `queue/add|remove|pause|cancel`, history, config, subdirs. No expone catálogo bibliográfico, *wanted list*, quality profiles ni import a librería ("metadata worker" es metadata del download, no bibliografía).
- En rsoul el flujo es: buscar en el proveedor denegado por ISBN/título (`stacks_backend.py:332-334`) → enviar `{"md5": ..., "source": "rsoul"}` a `/api/queue/add` (`:535-561`) → hacer poll de `/api/status` (`:584-657`). Es una pata de descarga.
- FlareSolverr es un bypass de antibot del proveedor denegado; suma superficie de mantenimiento y riesgo legal/ToS que el operador debe aceptar explícitamente.

### Readarr

- Archivado en junio 2025. El README upstream dice que la metadata quedó inusable y que la migración a OpenLibrary se estancó. Local: `docs/adr/121-audiobook-engine-choice.md:31`, `docs/guides/arr-stack-topology.md:34` ("No usar: … Readarr (archivado)").
- El rechazo no es "pocas estrellas": en un gestor de libros la metadata **es** el producto. Sin catálogo sano no hay wanted list, matching ni upgrade que valga. Por eso un fork beta con metadata viva puede tener mejor ROI que un proyecto estable con metadata muerta (criterio ya aplicado al piloto de Chaptarr en `odd/tasks/literature-realm.md` L2).
- Matiz de gobernanza: ADR-121 está **Proposed** y su rechazo está en clave de audiobooks; la extensión del razonamiento a ebooks vive en el tracker `odd/tasks/literature-realm.md`. No hay ADR Aceptado que cierre el realm de ebooks.

### Chaptarr y ABS

- Chaptarr es el sucesor candidato documentado: fork de Readarr, beta declarada, ~786 estrellas, defectos #119 (leak de transacciones SQLite en imports grandes) y #376 (EPUB bundle mis-match), metadata hosted en `api2.chaptarr.com`, sin OPDS. Es **piloto import-only**, no el realm (`odd/tasks/literature-realm.md` S1, `odd/literature-realm/testing-plan.md` §5).
- ABS es motor de audiobooks con DB y cliente vivo; no sustituye la función de gestor de ebooks. ADR-121 lo elige pero sigue Proposed y sin app desplegada.
- Ninguna herramienta del repo cubre hoy *toda* la funcionalidad de Readarr para ebooks. Calibre/Kavita/Readest cubren catalogación o lectura, no indexer + wanted + match + import. Insistir en "paridad total" significa reimplementar Readarr, con su problema de metadata.

## ROI de integrar rsoul/Stacks ahora

| Coste | Retorno |
| --- | --- |
| Revivir o reemplazar el manager descartado (catálogo, wanted, import) | Descarga automatizada de EPUB/MOBI/AZW3 desde Soulseek y el proveedor denegado |
| Activar slskd con egress (hoy idle con `SLSKD_NO_CONNECT=true`) | — |
| Desplegar Stacks + FlareSolverr y aceptar riesgo legal/ToS | — |
| Rediseñar `config.ini` para SOPS/ESO | — |
| Mantener dos proyectos pequeños con bus factor bajo | — |
| `books` sigue reservado sin montar y Prowlarr no tiene indexer de libros | — |

Veredicto: **ROI negativo en el estado actual**. Podría reevaluarse Stacks como *backend opcional* solo después de que el piloto de Chaptarr pase la Fase A y de que la feature separada de adquisición/egreso esté decidida (See XREF-001 in docs/research/external-research-index.md).

## Efecto en el plan de PDFs y textos

- `docs/research/text-formats.md` es la SSOT de formatos; ADR-130 distingue objeto de archivo/atestación vs objeto de trabajo reflowable. Ninguna de esas decisiones depende de rsoul.
- Chaptarr ya trata PDF como calidad de primer orden (`Quality.PDF` peso 5 vs EPUB 11 / AZW3 12 / MOBI 10), así que el perfil default prefiere EPUB sin custom formats. rsoul no aporta nada aquí: ni siquiera acepta PDF de forma validada.
- Los bugs que sí importan al plan son #119 y #376 del piloto, no los de rsoul. Sus observables están en `odd/literature-realm/testing-plan.md` W7/W8; la deuda F4-F7 condiciona lo que esas filas pueden afirmar.

## Operaciones pendientes vinculadas

| Operación | Estado | Ruta / dueño |
| --- | --- | --- |
| Research doc + INDEX (este documento) | cerrado por este slice | T8, inline |
| Catálogo de pendientes en el tracker | en este slice | T9, inline |
| F4-F7: PingController, README/release `0.9.1000`, issues #119/#376, tests/CI | cerrado 2026-11-22, con el tag `v0.9.1000` | T10, evidencia en `odd/literature-realm/testing-plan.md` |
| Overlay k3d de claim/StorageClass y lane W1/W2/W4/W5/W6 | envelope verde y W1/W2/W4/W5/W6 **fillados** en disposable tras render local + import de imágenes; W3/W7/W8/W9 siguen en live | T11, evidencia en L26 |
| W3/W7/W8/W9 en live | pendiente | attestation humana post-merge |
| T2: dos citas rotas en `/home/aner/pkm/000 - objetivos/puente pansofia biblioteca.md` | bloqueada | necesita grant con alcance a ese archivo |
| Edición de `design-cilium-policy` para la decisión FQDN/CIDR/proxy (ADR-122) | pendiente | T8 del tracker, skill propio |
| ADR-130 | Proposed | no cambia por este análisis |
| Decisión de lector / OPDS | no tomada | feature separada |
| Adquisición denegada + egreso (`upstream:odd/tasks/acquisition-vpn-planes.md`, ADR-132) | Proposed / T4,T6,T7 abiertas | feature separada (See XREF-011 in docs/research/external-research-index.md) |

## Checklist para verificar el veredicto

- [x] Los formatos de rsoul son EPUB/MOBI/AZW3; PDF no tiene camino validado.
- [x] No existe superficie de audiobooks ni ABS en rsoul.
- [x] Stacks es una cola de descargas de un proveedor denegado, sin catálogo/wanted/import (See XREF-002 in docs/research/external-research-index.md).
- [x] rsoul depende de Readarr para wanted list, metadata e import.
- [x] Readarr está archivado con metadata inusable; el rechazo no es por estrellas.
- [x] Ningún reemplazo completo de Readarr existe hoy en el repo; Chaptarr es piloto.

## Fuentes

- `https://github.com/insanemal/rsoul` — README, `upstream:config.ini`, `upstream:rsoul/*.py`, `upstream:tests/test_matching.py`, LICENSE, Dockerfile, workflows.
- `https://github.com/zelestcarlyone/stacks` — descripción, README y `upstream:docs/api.md`; cifras vía GitHub API consultada 2026-11-22.
- `https://github.com/Readarr/Readarr` — README de `develop` y estado `archived:true`.
- Locales: `docs/adr/121-audiobook-engine-choice.md`, `docs/guides/arr-stack-topology.md`, `docs/research/text-formats.md`, `odd/tasks/literature-realm.md`, `odd/literature-realm/testing-plan.md`, `apps/media/chaptarr/`, `apps/media/slskd/base/README.md`.

## Next step

T10 quedó pagado y T11 llenó W1/W2/W4/W5/W6 en el lane disposable (uid 568, rootfs RO, `/ping` 200, health 401, ambos directorios 568:568). La aceptación sigue pidiendo W3/W7/W8/W9 en live con attestation fechada, así que el par sigue `INCOMPLETE`; esta evaluación no cambia ese estado.
