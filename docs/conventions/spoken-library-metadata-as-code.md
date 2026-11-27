# Convención: metadata de spoken library como código

**Estado:** normativa del lane `feat/abs-metadata-enrichment`, T1 de
[`odd/tasks/abs-metadata-enrichment.md`](../../odd/tasks/abs-metadata-enrichment.md) (S2, S4, S5, S6).
**Aplica a:** los campos que el operador ve en Audiobookshelf (biblioteca, colecciones, autores,
narradores, series, stats y portada) y a sus sidecars en el repo y en el vault PANSOFÍA.
**No aplica a:** creación de bibliotecas, cambio de red/política de egress, ni a la letra de las notas
P3/P4 (ésas son del vault). Sin valores secretos y sin clicks de UI después del setup inicial.

## Respuesta

**El repo manda; ABS es caché; el vault posee lo escrito.** La metadata de un audiolibro se declara
como datos versionados (`config/spoken-library/titles/<slug>/title.json`, más frontmatter/NFO donde
corresponda), se aplica por API con un script idempotente, y se verifica leyendo de vuelta por la API
pública. Un provider externo **nunca** es autoridad por defecto: sólo entra por un `match` explícito
del operador con una entrada aprobada en la allowlist. La portada son **bytes locales**: no se descarga
una URL en este slice y no se toca ninguna CNP. Las `stats` son calculadas por el servidor: se leen,
nunca se escriben.

Si un campo sólo existe en la UI, no es configuración: es click-ops sin revisión.

## Quick path

| Querés… | Superficie | Efecto |
|---|---|---|
| Validar spec y portada sin escribir | `python3 scripts/abs-metadata-enrich.py --check` | valida schema + resolución de `cover.value`; imprime conteos de campos declarados; sin diff contra ABS, sin validar `library`, sin token |
| Ver el plan y los payloads, sin sockets | `python3 scripts/abs-metadata-enrich.py --dry-run` | plan legible; no abre conexión |
| Aplicar la declaración | `python3 scripts/abs-metadata-enrich.py --apply` | escribe sólo lo que difiere; readback con un segundo GET |
| Usar el wrapper canónico | `mise run audiobookshelf:metadata-enrichment --check` | misma compuerta read-only, con el entorno del host-plane |
| Probar el puente PANSOFÍA | `python3 scripts/spoken-pkm-bridge.py --check` | comprueba `pkm.{note,dedup,watch_status}` sin tocar el vault |
| Entender por qué una llamada es válida | [`docs/research/abs-metadata-api-surface.md`](../research/abs-metadata-api-surface.md) | mapa de evidencia, no plan |

> Los comandos de arriba son el contrato de superficie de T2/T3/T4. La implementación se revisa en esos
> work-units; esta convención define las invariantes que esa implementación debe sostener.

Orden seguro de trabajo: **leer la norma → declarar el título → `--check` → `--dry-run` → `--apply` →
GET de readback → segunda corrida con `0 updates` → bridge `--check`**. `--check` es una validación
offline: el diff real contra ABS y su readback los produce `--apply`.

## 1. Planes: quién posee qué

Mapeo de [`metadata-enrichment.md`](metadata-enrichment.md) §3/R3/R4 al dominio hablado. La biblioteca
posee P0+P1 y nada más; el vault posee P3+P4; P2 se referencia, no se posee.

| Plano | Definición en spoken library | Dueño | Artefacto | Nunca |
|---|---|---|---|---|
| **P0 Identidad** | `identity.p0` (ISBN/OLID; provisorio `canal:<videoId>` con `provenance: manual`) y `metadata.isbn` | repo, con la clave acuñada por el registro | `title.json` + frontmatter/NFO del vault | inventar una identidad desde un provider; sobreescribirla en un `match` |
| **P1 Bibliografía / caché** | título, autores, narradores, series, géneros, descripción, idioma, portada local, colecciones | biblioteca (ABS) + spec en repo | `config/spoken-library/titles/<slug>/title.json` | guardar crítica o notas propias acá; tratar la DB de ABS como activo |
| **P2 Recepción ajena** | ratings, consenso, recepción de terceros | **nadie**; se referencia, no se posee | cuando mucho, una anotación con procedencia explícita | copiarla como dato autoritativo ni disparar búsquedas automáticas |
| **P3 Crítica y erudición** | ensayos, liner notes, lectura seria del Tao | vault (anexo) | nota markdown con `manifest.jsonl`/`sha256` | meterla en el NFO que lee el escáner ni en la DB de ABS |
| **P4 Recepción propia** | mi nota, mi diario, `watch_status`, `dedup` | vault, con puntero desde `pkm` | nota PKM; `title.json` sólo guarda el puntero | escribir la nota desde el applier ni borrarla al revertir un apply |

Consecuencia de R2: si la DB de ABS se pierde, se reconstruye desde P0+P1; si se pierde una nota P3/P4,
**no** se reconstruye desde ABS. Por eso el applier escribe fields de biblioteca y nunca el contenido
de `pkm.note`.

## 2. Tabla de decisión: dueño por campo

`título` en la tabla significa `config/spoken-library/titles/<slug>/title.json` (contrato v1).
"Readback" es siempre por API pública (`GET`), nunca consultando la DB de ABS.

| Campo / superficie ABS | Plano | Autoridad | Declaración en repo | Cómo se aplica | Readback | Límite duro |
|---|---|---|---|---|---|---|
| Biblioteca `name`/`folders`/`mediaType`/`provider` | P0/P1 | topología aprobada + API | no se declara en `title.json`; `library` sólo la selecciona | creación única por API, fuera del applier | `GET /api/libraries` | el applier **no crea ni borra bibliotecas** |
| `library` (selector del ítem) | P0 puntero | nombre exacto de la biblioteca (`audiobooks` en el fixture) | `library` | `--apply` resuelve el nombre con `GET /api/libraries` | `GET /api/libraries` + `GET /api/items/:id` | sin match único → STOP; `--check` no valida este valor; nunca crear una biblioteca nueva |
| Colecciones | P1 agrupación explícita | repo | `collections[]` | CRUD explícito de colección y alta/baja de libros | `GET` de colecciones | no son dominos semánticos: ABS se organiza por tipo de dato (topología); nada de inferir colecciones desde providers |
| `metadata.title` | P1 | repo/NFO | `metadata.title` | `PATCH /api/items/:id/media` | `GET /api/items/:id` | no se toma de un `match` que contradiga el repo |
| `metadata.authors[]` | P1 | repo/NFO | `metadata.authors` | `PATCH /api/items/:id/media` materializa el autor cuando hace match | `GET /api/items/:id` | no crear autores "por las dudas" ni por scan automático |
| `metadata.narrators[]` | P1 | repo/NFO | `metadata.narrators` (array de **strings**) | `PATCH /api/items/:id/media` | `GET /api/items/:id`; agregación a nivel biblioteca | no hay entidad CRUD de narrador: no inventar `POST /api/narrators` |
| `metadata.series` | P1 | repo/NFO | `metadata.series` | `PATCH /api/items/:id/media` materializa la serie | `GET /api/items/:id` | no escribir series deducidas de un provider sin allowlist |
| `metadata.genres[]`, `metadata.description`, `metadata.language` | P1 | repo/NFO | mismas claves | `PATCH /api/items/:id/media` | `GET /api/items/:id` | descripción de crítico ajeno es P3: no va acá |
| `identity.p0`, `identity.isbn`, `identity.olid`, `metadata.isbn` | P0 | registro + repo | claves `identity.*`, `metadata.isbn` | sidecar/frontmatter/NFO; el applier las valida, no las inventa | `GET /api/items/:id` | proveedor no puede pisar la identidad |
| `stats` | derivado | ABS (cálculo del servidor) | **ninguna clave** | no se aplica | `GET` de stats; verificación read-only | jamás `PATCH`/`POST` de stats; jamás copiarlas al repo como verdad |
| `cover.{mode,value,provenance}` | P1 | bytes locales + repo | `local_path` (preferido) o `repo_file` | `PATCH /api/items/:id/cover` selecciona ruta local; `POST /api/items/:id/cover` sube bytes del repo | `GET /api/items/:id/cover` | sin URL fetch, sin egress, sin cambio de CNP en este slice |
| `pkm.{note,dedup,watch_status}` | P3/P4 puntero | vault | puntero en `title.json` | `python3 scripts/spoken-pkm-bridge.py --check` | bridge read-only | el applier no escribe la nota ni el progreso; `scripts/sync-listening-log.sh` queda intacto |
| `provenance[]` | transversal | repo | obligatoria para cada valor declarado | se versiona junto al título | `git diff` del spec | dato sin procedencia no entra al flujo (R5) |

Regla de oro para la tabla: **un dueño por plano, un artefacto por plano**. Un mismo archivo no mezcla
P1 con P3.

## 3. Compuerta de fuentes

| Fuente | Estado | Evidencia / condición |
|---|---|---|
| repo (`title.json`), frontmatter, NFO, `metadata.json` local | **autoridad** | P0/P1; es lo que se revisa en `git diff` |
| Open Library / BNE / BNMM | **condicionada** | sólo como provider detrás de `POST /api/items/:id/match`, con entrada explícita en la allowlist del operador |
| Audible, AudiobookCovers, Audnexus, CustomProviderAdapter, FantLab, MusicBrainz, iTunes | **ni permitidas por defecto ni prohibidas por nombre** | existen en el árbol pinneado; requieren allowlist explícita para un título |
| Google Books / `GoogleBooks` | **prohibida** | `docs/research/spoken-library-topology.md:22-23`, aunque el proveedor exista upstream |
| Goodreads, Amazon y corpora de adquisición denegados | **prohibidas** | See XREF-007 in docs/research/external-research-index.md (DENY del vault) |
| URL de portada fetched por el applier | **fuera de este slice** | sería egress + cambio de CNP; requiere work-unit aperturado por el operador |

Un `scan` local **no** busca providers: la metadata externa entra sólo por `match` explícito con
`overrideCover`/`overrideDetails`. "El proveedor tenía el dato" no es justificación para escribirlo.

## 4. Precedencia

1. **Repo / frontmatter / NFO manda.** Si el provider y el repo difieren, gana el repo; si el provider
   contradice `identity.p0`, se descarta el match y se reporta la divergencia.
2. **Provider sólo por match explícito.** `POST /api/items/:id/match` con `overrideCover` /
   `overrideDetails`, habilitado por una entrada de allowlist; nunca en `--check`, `--dry-run` ni en un
   scan automático.
3. **El orden por default de `metadataPrecedence` de ABS NO está verificado.** No se depende de él, no se
   documenta como secuencia y no se usa para resolver conflictos. Es un detalle de implementación de
   upstream, no una política del homelab.
4. **Scan local:** NFO y `metadata.json` son fuentes; la portada prefiere una imagen local llamada
   `cover`, luego arte embebido, y online sólo si `scannerFindCovers` está activo. Este lane no activa
   búsqueda online.

La política "Open Library primero" de la topología es una **decisión local de allowlist**, no una
afirmación sobre el default de ABS.

## 5. Portada

- `cover.mode: local_path` (preferido): `value` apunta a un archivo ya presente en el volumen que ABS
  puede leer; se selecciona con `PATCH /api/items/:id/cover`. No hay egress ni cambio de red.
- `cover.mode: repo_file`: `value` nombra un archivo versionado; se suben sus bytes con
  `POST /api/items/:id/cover` (multipart). Sigue siendo bytes locales: el archivo vive en el repo.
- `cover.provenance` es obligatoria: de dónde salieron esos bytes y por qué son la portada elegida.
- Cualquier `value` con esquema `http://`/`https://` queda fuera de este slice. Un fetch por URL es un
  work-unit separado, con autorización del operador y su propia revisión de CNP/egress.
- La portada se verifica con `GET /api/items/:id/cover`: se comparan los bytes (sha256) con el archivo
  declarado; se escribe sólo si difieren y se falla en cerrado si el readback sigue distinto. Un
  `coverPath` ya presente **no** prueba que los bytes sean los declarados.

## 6. Contrato de idempotencia

| Modo | Sockets | Escritura | Resultado observable |
|---|---|---|---|
| `--check` | **ninguno** | **ninguna** | valida schema y resolución de `cover.value`; imprime conteos de campos declarados; **no** difiere contra ABS, **no** valida `library` y **no** requiere `ABS_TOKEN` |
| `--dry-run` | **ninguno** | **ninguna** | imprime el plan y los payloads exactos que se enviarían |
| `--apply` | API de ABS | escribe **sólo** lo que difiere | crea/actualiza lo mínimo; deja el resto intacto |

Invariantes del applier:

1. **compare-before-write:** si el valor ya coincide, no se envía el PATCH. No regenerar valores
   existentes (trampa documentada en [`runtime-settings-as-code.md`](runtime-settings-as-code.md)).
2. **second-GET readback:** después de cada escritura se hace un `GET` por la API pública y se compara
   con el valor declarado. `apply` sin readback no cuenta como aplicado.
3. **correr dos veces = `0 updates`:** la segunda corrida informa `0 created / 0 updated / N unchanged`.
   Si la segunda corrida escribe, el step no es idempotente y no se integra.
4. **sin efectos colaterales:** no crea bibliotecas, no dispara `match` de providers, no toca `stats`, no
   escribe el vault ni modifica `scripts/sync-listening-log.sh`.
5. **secretos fuera del artefacto:** `ABS_API_KEY` (o su alias legacy `ABS_TOKEN`) viaja en el env del host-plane; nunca en `title.json`,
   logs, diffs ni mensajes de commit.

## 7. Frontera de rollback

- El rollback de metadata es **revertir el spec en git y volver a aplicar**: la DB de ABS es P0+P1
  reconstruible. No existe un "undo" implícito en el applier.
- El applier **no borra** ítems, bibliotecas, autores, series ni colecciones: un apply mal declarado se
  corrige con un nuevo spec, no con una destructive migration.
- Un `match` de provider habilitado por error se revoca quitando la entrada de allowlist y reaplicando
  desde el repo; no se intenta adivinar el valor previo desde la DB.
- `stats` y el listening-log son derivados/proceso: **no se rollbackan** desde este slice.
- Las notas P3/P4 están fuera de la transacción: su rollback es `git` en el vault, nunca un apply de
  ABS.
- La portada `local_path` vuelve al archivo local anterior si ése era el declarado; `repo_file` vuelve
  al bytes versionado. Nunca se "vuelve a buscar" una URL.

## 8. Anti-patterns

- **UI como SSOT:** un campo acomodado a mano en ABS sin spec; desaparece en el próximo rebuild.
- **Provider como autoridad:** dejar que un `match` pise título, autoría o identidad del repo.
- **`metadataPrecedence` por memoria:** asumir un orden default no verificado.
- **URL fetch disfrazado de portada local:** descargar en apply time y llamarlo `repo_file`.
- **Escritura no idempotente:** PATCH incondicional que reescribe valores idénticos y ensucia el diff.
- **Mezclar planos:** poner la reseña (P3) en `metadata.description` (P1), o el `watch_status` (P4) en
  un campo de ABS.
- **Stats como dato:** intentar declararlas, sembrarlas o copiarlas al repo.
- **Denylist implícita:** usar un proveedor porque "está en la lista de upstream" sin entrada de
  allowlist del operador; Google Books sigue prohibido.
- **Clicks de rescate:** arreglar en la UI lo que `--apply` marcó como divergente, en vez de corregir el spec.

## 9. Checklist de verificación

- [ ] `--check` corre sin sockets, valida schema + portada y reporta conteos declarados; no afirma diff live, id de `library` ni token.
- [ ] `--dry-run` no abre sockets y muestra los payloads (sin tokens ni valores desecretos).
- [ ] `--apply` escribe por API y hace readback con un segundo `GET` por campo escrito.
- [ ] Segunda corrida: `0 created / 0 updated / N unchanged`.
- [ ] `mise run audiobookshelf:metadata-enrichment --check` pasa sin credencial; `ABS_API_KEY` (o `ABS_TOKEN` legacy) se exige recién en `--apply`.
- [ ] `python3 scripts/spoken-pkm-bridge.py --check` verifica el puntero P3/P4 sin escribir el vault.
- [ ] `GET` de `authors`/`narrators`/`series` confirma la forma declarada; narradores son `string[]`.
- [ ] `GET` de `cover` confirma bytes con sha256 igual al archivo declarado; no cambió ninguna CNP ni política de egress.
- [ ] `stats` se leen, nunca aparecen en un payload de escritura.
- [ ] Ninguna fuente denylistada ni proveedor sin allowlist participó del apply.
- [ ] `git diff` del spec es revisable y `provenance[]` explica cada valor nuevo.
- [ ] No se necesitó ningún click de UI fuera del setup inicial.

## 10. Referencias

- Norma madre: [`docs/conventions/metadata-enrichment.md`](metadata-enrichment.md) (planos, R2/R3/R4/R5).
- Mold operacional: [`docs/conventions/runtime-settings-as-code.md`](runtime-settings-as-code.md)
  (`--check`, dry-run, compare-before-write, second-GET, run-twice).
- Topología y denylist local: [`docs/research/spoken-library-topology.md`](../research/spoken-library-topology.md).
- Evidencia API verificada vs no verificada: [`docs/research/abs-metadata-api-surface.md`](../research/abs-metadata-api-surface.md).
- Procedimiento para el operador: [`docs/guides/spoken-library-metadata-enrichment.md`](../guides/spoken-library-metadata-enrichment.md).
- Skill que ejecuta la doctrina: [`.agents/skills/spoken-library/SKILL.md`](../../.agents/skills/spoken-library/SKILL.md).
- Spec del lane: [`odd/tasks/abs-metadata-enrichment.md`](../../odd/tasks/abs-metadata-enrichment.md) (S2, S4, S5, S6; T1).
