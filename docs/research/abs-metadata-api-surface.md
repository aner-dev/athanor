# Mapa de evidencia: superficie API de Audiobookshelf para metadata hablada

**Estado:** mapa de evidencia, **no un plan**. Tracker y evidencia:
[`odd/tasks/abs-metadata-enrichment.md`](../../odd/tasks/abs-metadata-enrichment.md) (L4/L5/L7).
**Versión observada:** Audiobookshelf **v2.38.0** en el árbol fetched por el read-only phase.
**Método:** lectura de fuentes upstream y notas del tracker; T1 no hizo llamadas live a ABS ni pidió
credenciales. Lo que no se pudo verificar está en §3, separado de §2.

## Respuesta

Para el enrichment que pide el operador alcanza con tres familias de endpoints: `PATCH /api/items/:id/media`
(metadata; materializa autores y series), `POST|PATCH /api/items/:id/cover` (bytes locales / selección de
ruta local) y `POST /api/items/:id/match` (provider **sólo** con autorización explícita). Los narradores
son strings, las `stats` son un cálculo del servidor, y el escáner local no busca providers. El orden
default de `metadataPrecedence` **no** quedó verificado: no se usa como argumento.

## Quick path: pregunta → evidencia → estado

| Pregunta | Respuesta corta | Estado |
|---|---|---|
| ¿Se pueden declarar narradores como entidades? | No: `string[]`, agregados a nivel biblioteca | verificado |
| ¿Se escriben las `stats`? | No: son calculadas, superficie de verificación read-only | verificado |
| ¿Cómo entran autores y series? | `PATCH /api/items/:id/media`, con auto-creación por match | verificado |
| ¿Cómo entra una portada sin egress? | `PATCH` de ruta local o `POST` multipart de bytes del repo | verificado |
| ¿El scan trae metadata de providers? | No; sólo `POST /api/items/:id/match` explícito | verificado |
| ¿Qué orden default de precedencia usa ABS? | **Desconocido**; no depender de él | **no verificado** |
| ¿Qué estado tiene el ítem Tao en vivo? | Observado en T6: `tao-te-king-library`, metadata vacía, sin portada | verificado (§5) |

## Checklist de uso de este mapa

- [ ] Toda afirmación de §2 cita una fuente de §1; lo que no cita, baja a §3.
- [ ] Ninguna frase de §3 se usa para justificar una escritura en `--apply`.
- [ ] Los endpoints se mencionan con la forma del tracker (`/api/items/:id/...`), sin inventar rutas.
- [ ] Este archivo sigue siendo evidencia: si aparece un plan, va al tracker.

## 1. Fuentes exactas (las de tracker L4/L5)

| # | Fuente | URL | Qué sostiene |
|---|---|---|---|
| 1 | `ApiRouter.init()`, v2.38.0 | https://raw.githubusercontent.com/advplyr/audiobookshelf/v2.38.0/server/routers/ApiRouter.js | Superficie expuesta: CRUD de libraries, items, series, collections, authors, narrators, stats y scan; `PATCH /api/items/:id/media`; `GET\|POST\|PATCH\|DELETE /api/items/:id/cover`; `POST /api/items/:id/match`; alta/baja de libros en colecciones; `PATCH`/image/match de autor; `PATCH` de serie; `POST /api/authorize` |
| 2 | `LibraryItemController`, v2.38.0 | https://raw.githubusercontent.com/advplyr/audiobookshelf/v2.38.0/server/controllers/LibraryItemController.js | `updateMedia`, `uploadCover`, `updateCover`: escritura de metadata y manejo de portada |
| 3 | `BookScanner`, v2.38.0 | https://raw.githubusercontent.com/advplyr/audiobookshelf/v2.38.0/server/scanner/BookScanner.js | `getBookMetadataFromScanData()` y recorrido de `librarySettings.metadataPrecedence`; narradores como strings |
| 4 | `audiobookshelf-api-docs`, `main` | https://raw.githubusercontent.com/audiobookshelf/audiobookshelf-api-docs/main/source/includes/_items.md | Forma de los campos de ítem, incluido `narrators` como `string[]` y agregación a nivel biblioteca |
| 5 | Book scanner guide, `master` | https://raw.githubusercontent.com/audiobookshelf/audiobookshelf-web/master/content/guides/8.book_scanner.md | NFO y `metadata.json` como fuentes; preferencia de portada local (`cover`), arte embebido y online sólo con `scannerFindCovers`; el scan local no hace lookup de providers |
| 6 | Providers listing, v2.38.0 | https://api.github.com/repos/advplyr/audiobookshelf/contents/server/providers?ref=v2.38.0 | Proveedores presentes en el árbol pinneado: Audible, AudiobookCovers, Audnexus, CustomProviderAdapter, FantLab, GoogleBooks, MusicBrainz, OpenLibrary, iTunes |

Nota de procedencia: 1-3 y 6 están pinneados a `v2.38.0`; 4 sigue `main` y 5 sigue `master`, así que su
contenido puede moverse. Para este lane se citan **tal como fueron releídos en L4/L5**, no como una
instantánea re-fetchada por T1.

## 2. Verificado

| Afirmación | Fuente | Consecuencia para el contrato |
|---|---|---|
| `ApiRouter.init()` expone library CRUD/items/series/collections/authors/narrators/stats/scan | 1 | La superficie elegida existe; no hace falta un plugin ni un proxy propio |
| `PATCH /api/items/:id/media` escribe metadata | 1, 2 | Es el camino para `metadata.{title,authors,narrators,series,genres,description,isbn,language}` |
| Ese `updateMedia` auto-crea autores y series por match | 1, 2 (L7) | El repo declara nombres; no hay que pre-crear entidades por UI |
| Narradores son `string[]` con agregación a nivel biblioteca, **sin entidad CRUD** | 3, 4 | `metadata.narrators` es array de strings; el readback se hace en el ítem, no en un endpoint de narrador |
| `stats` se calculan server-side: son superficie de verificación read-only | 1 (L4) | Ningún campo `stats` en el spec; ningún payload de escritura las toca |
| `GET\|POST\|PATCH\|DELETE /api/items/:id/cover` existe | 1 | Se puede subir un archivo (`POST`) y seleccionar una ruta local (`PATCH`) |
| `POST /api/items/:id/match` tiene `overrideCover` y `overrideDetails` | 1, L5 | Provider entra sólo por match explícito, con allowlist del operador |
| Colecciones tienen alta/baja explícita de libros; autor tiene `PATCH`/image/match; serie tiene `PATCH` | 1 | `collections[]` se aplica por CRUD explícito, no por inferencia |
| El scan local **no** hace lookup automático de providers | 5, L5 | "Vendorear + scan" no puede ensuciar la autoridad del repo |
| NFO y `metadata.json` son fuentes del scanner | 3, 5 | El repo/frontmatter/NFO puede ser autoridad P0/P1 sin un puente custom |
| Preferencia de portada del scanner: imagen local `cover` → arte embebido → online sólo si `scannerFindCovers` | 5 | No hay que activar flags de egress para honrar una portada local |
| Autenticación con API Key: `Authorization: Bearer <ABS_API_KEY>` y `GET /api/me` → 200 | T6 medido | `GET /api/authorize` devuelve 404 con API Key: no usarla como prueba de credencial |
| Lista de providers del árbol pinneado | 6 | La presencia upstream no equivale a autorización local (Google Books queda prohibido por topología) |

## 3. No verificado / gaps (no usar como evidencia de diseño)

| Gap | Por qué no está verificado | Regla mientras tanto |
|---|---|---|
| Orden exacto del default `metadataPrecedence` | L5 lo marca explícitamente como no verificado | No depender de él; resolver conflictos con repo/frontmatter/NFO + allowlist |
| Secuencia interna real de `getBookMetadataFromScanData()` más allá de "recorre `metadataPrecedence`" | Sólo se leyó la firma/rol del método, no se ejecutó | No documentar un orden de fuentes como si fuera upstream |
| Nombre del campo multipart y parámetros de `POST /api/items/:id/cover` (`file`/`url`) | La firma del controlador se leyó en L4/L7, pero el nombre del campo no quedó confirmado de forma independiente upstream | El nombre del campo (`cover`) es una elección de implementación pendiente de confirmación upstream (the field name is an implementation choice pending upstream confirmation); no citarlo como comportamiento verificado de ABS; URL sigue fuera de este slice |
| Comportamiento de versiones distintas de v2.38.0 | Las fuentes están pinneadas a esa versión | Re-leer este mapa antes de cualquier upgrade de ABS |
| Calidad/cobertura de un provider específico | No se consultó ningún provider | Un provider entra por allowlist explícita, no por reputación supuesta |

## 4. Implicaciones (lectura del mapa, no ejecución)

1. El campo declarativo cubre exactamente lo que `PATCH /media` puede escribir; lo demás es puntero,
   colección explícita, portada local o read-only.
2. La forma de los datos importa: narradores `string[]`, autores/series por nombre, portada por bytes o
   ruta local. Un error de forma se corrige en el repo, no con un workaround en vivo.
3. La precedencia la pone el repo; la variedad de providers upstream es superficie disponible, no
   autorización.
4. El inventario T6 ya está medido (§6): el fixture offline ya no es la única evidencia. Lo que falta
   no es disponibilidad de API, sino la portada real y los valores humanos revisados.

## 5. T6 medido (2026-11-20)

Credencial: API Key de ABS leída de `secret/host/agent/abs` (`abs_api_key`) en un solo proceso;
`GET /api/me` → 200, `GET /api/libraries` → 200. El Legacy Token del mismo record daba
`/ping` 200 pero `/api/authorize` 401 y quedó deprecado en favor de la API Key.

| Superficie | Observación |
|---|---|
| libraries | `audiobooks` = `d4c2b5ba-cfd4-4a66-adce-3fb726a22ca4` (`book`, `/audiobooks`); `podcasts` = `503b4c65-b9ca-4306-aa4c-2e0a4d2d6159` (`podcast`, `/podcasts`) |
| items | `GET /api/libraries/<id>/items` devuelve `results` (no `items`): `total=3`; el Tao es `b50dbf0d-6d65-44e7-a9df-4d2cc8d24de4` |
| Tao metadata | título `tao-te-king-library`; `authors=[]`, `narrators=[]`, `series=[]`, `genres=[]`, `description/isbn/language=null`, `coverPath=null` |
| collections / authors / series / narrators / stats | endpoints 200; `collections=[]`, `authors=1`, `narrators=0`, `series=0`, `stats.totalItems=3` |
| cover | `GET /api/items/<id>/cover` → 404 (sin portada); no se escribió nada |

Dos ítems adicionales en `audiobooks` (`Original EN (LibriVox 20s)`, `Dub ES (pilot 20s)`) son
evidence de la lane de doblaje; este trabajo no los tocó.

## 6. Referencias cruzadas

- Norma que consume este mapa: [`docs/conventions/spoken-library-metadata-as-code.md`](../conventions/spoken-library-metadata-as-code.md).
- Procedimiento: [`docs/guides/spoken-library-metadata-enrichment.md`](../guides/spoken-library-metadata-enrichment.md).
- Denylist y topología: [`docs/research/spoken-library-topology.md`](spoken-library-topology.md).
- Tracker y log de evidencia: [`odd/tasks/abs-metadata-enrichment.md`](../../odd/tasks/abs-metadata-enrichment.md).

### 6.1 Origen de la metadata: Metadata Enrichment Discovery

La metadata derivada de la fuente de vendoreo (yt-dlp/YouTube) es **caché P1 con procedencia**
(URL, `retrieved_at`, sha256 del dump y sha256 de la portada cuando los bytes existan), revisable en
el repo antes de aplicarse por API. La captura usa `yt-dlp --dump-single-json`; la derivación la hace
`python3 scripts/abs-metadata-discover.py --check` (o su modo apply por default, sin `--check`), sin
sockets contra ABS. No es conocimiento
P3/P4: la crítica, la nota propia, `dedup` y `watch_status` siguen en el vault y ningún campo del
discovery los toca. Protocolo normativo y ejemplo medido del Tao:
[`.agents/skills/spoken-library/references/metadata-enrichment-discovery.md`](../../.agents/skills/spoken-library/references/metadata-enrichment-discovery.md).

## 7. Aplicación live medida (T9)

- La metadata se aplicó por API con la API Key del host-plane y se verificó por `GET /api/items/:id`:
  `Tao Te King`, `authors=[Lao Tse]`, `narrators=[AMA Audiolibros]`, `language=es`, descripción de 501
  caracteres y `coverPath` presente. `GET /api/items/:id/cover` → 200, 16 KB servidos.
- ABS **re-codifica** la portada subida (repo JPEG 256.174 bytes → 16.208 bytes servidos): la
  verificación post-write no puede exigir hash byte-identical. Se exige imagen servida válida y se
  guarda un marcador de idempotencia en `$XDG_STATE_HOME/spoken-library/cover-applied.json`
  (`ABS_ENRICH_STATE` lo overridea) con sha256 local y valor de `cover.value`.
- `GET /api/libraries/:id/items` es **minificado** y omite `authors`/`narrators`: no sirve para
  calcular drift ni para readback. Usar siempre `GET /api/items/:id` para ambas cosas.
- Idempotencia medida en vivo: dos corridas consecutivas → `0 updated / 6 unchanged`.
