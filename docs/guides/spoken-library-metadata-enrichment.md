# Guía de operación: enrich de metadata hablada por API y git

**Estado:** guía del T1 de [`odd/tasks/abs-metadata-enrichment.md`](../../odd/tasks/abs-metadata-enrichment.md)
(S2, S3, S4, S5, S6). **Audiencia:** operador y agente que corra el lane.
**No necesitás clicks de UI: después del setup inicial todo se declara en git y se aplica por API.** Sin
valores secretos en esta guía, en el repo ni en los logs; sin llamadas live durante la escritura de esta
documentación.

## Respuesta

Título y portada del Tao Te King se gobiernan desde
`config/spoken-library/titles/tao-te-king/title.json`. Primero `--check`, después `--dry-run`, recién
después `--apply`, y siempre con un `GET` de readback y una segunda corrida que dé `0 updates`. Si un
provider aparece en el resultado, tiene que estar en la allowlist explícita del operador: el scan local
no busca providers. La portada entra como bytes locales, nunca por URL en este slice.

## Quick path (comandos exactos)

Orden canónico, desde la raíz del lane:

```sh
python3 scripts/abs-metadata-enrich.py --check       # 1. validación offline (schema + portada), sin diff live
python3 scripts/abs-metadata-enrich.py --dry-run     # 2. plan + payloads, cero sockets
python3 scripts/abs-metadata-enrich.py --apply       # 3. escribe sólo lo que difiere
mise run audiobookshelf:metadata-enrichment --check  # 4. wrapper con entorno del host-plane
curl -s -H "Authorization: Bearer $ABS_API_KEY" \
  https://audiobookshelf.athanor.local/api/items/<item-id>   # 5. readback por GET
python3 scripts/spoken-pkm-bridge.py --check         # 6. puntero P3/P4 sin escribir el vault
```

| Paso | Si falla… | señal de éxito |
|---|---|---|
| `--check` | schema inválido o `cover.value` que no resuelve | valida schema + portada, imprime conteos declarados; sin diff ABS, sin validar `library`, sin token |
| `--dry-run` | Muestra payload con `http(s)://` en cover o un `match` no permitido | payloads de `PATCH`/`POST` esperados, sin sockets |
| `--apply` | Error de token, de id o de ruta de portada | `created/updated/unchanged` + readback por `GET` |
| `mise run audiobookshelf:metadata-enrichment --check` | falla si el spec o la portada no validan | misma validación offline que el paso 1, sin credencial |
| `GET /api/items/<item-id>` | Campos que no coinciden con el spec | título, autores, narradores, serie y portada efectiva |
| bridge `--check` | Puntero `pkm.note` roto o `dedup`/`watch_status` inválidos | puntero consistente, vault intacto |

`ABS_API_KEY` es la credencial canónica: se materializa en el environment del host-plane desde
`secret/host/agent/abs` (clave `abs_api_key`), no se pega en comandos, no se guarda en `title.json`,
no se imprime en un log y no entra en un commit. `ABS_TOKEN` queda como alias legacy del *Legacy API
Token*, que ABS marca para deprecación. Para `--apply`, si no hay credencial, **STOP**; pedir la
habilitación al operador y no reemplazarla por un valor inventado. `--check` y `--dry-run` no leen
ni requieren la credencial. La prueba de autenticidad es `GET /api/me` → 200; `GET /api/authorize`
puede devolver 404 con API Keys y no debe interpretarse como fallo de credencial.

## Tabla de decisión: ¿qué hago con este campo?

| Situación | Acción | No hacer |
|---|---|---|
| Falta título/autor/serie en el ítem | Editar `metadata.*` en `title.json`, reaplicar | acomodarlo en ABS a mano |
| Falta narrador | Agregar un string al array `metadata.narrators` | crear una entidad narrador: no existe |
| Falta portada | Fijar `cover.mode`/`value` local con `provenance` | pegar una URL para que el applier la descargue |
| `stats` desactualizadas | Leer por `GET`; no es un campo de este flujo | escribirlas o declararlas en el spec |
| El provider trae otro título | Mantener el repo; `match` sólo si hay allowlist | dejar que el proveedor gane por defecto |
| El `library` no coincide con la API | Corregir el nombre exacto en el spec; `--apply` lo resuelve por `GET /api/libraries` | crear otra biblioteca o reemplazar el nombre por un id |
| La nota PKM no existe o cambió | Corregir `pkm.note`/`dedup`/`watch_status` y correr el bridge | escribir la nota desde el applier |

## Contrato v1 del spec (para leer el fixture)

Estos archivos son propiedad de T2; esta guía documenta el contrato, **no los crea**.

- Esquema: `config/spoken-library/schema/v1.schema.json`.
- Un título por directorio: `config/spoken-library/titles/<slug>/title.json`.
- Claves: `schema_version`, `identity.p0`, `identity.isbn`, `identity.olid`, `library`, `paths[]`,
  `metadata.{title,authors,narrators,series,genres,description,isbn,language}`,
  `cover.{mode,value,provenance}`, `collections[]`, `pkm.{note,dedup,watch_status}`, `provenance[]`.
- `cover.mode`: `local_path` (preferido; ruta ya visible para ABS) o `repo_file` (bytes versionados).
- P0/P1 vive en el spec; P3/P4 vive en el vault y el spec sólo guarda el puntero.

## Worked fixture: Tao Te King

`config/spoken-library/titles/tao-te-king/title.json` — fragmento ilustrativo del contrato v1; los
valores entre `<...>` son placeholders que T2 confirma en el esquema, **no datos live**:

```json
{
  "schema_version": 1,
  "identity": {
    "p0": "AMA Audiolibros:uJEYcCgZ7mI",
    "isbn": null,
    "olid": null
  },
  "library": "audiobooks",
  "paths": ["/audiobooks/<ruta-del-tao-te-king>"],
  "metadata": {
    "title": "Tao Te King",
    "authors": ["Lao Tsu"],
    "narrators": ["AMA Audiolibros"],
    "series": [],
    "genres": [],
    "description": "",
    "isbn": null,
    "language": "es"
  },
  "cover": {
    "mode": "local_path",
    "value": "<ruta-local-de-la-portada>",
    "provenance": "portada local declarada en el repo; ver title.json"
  },
  "collections": [],
  "pkm": {
    "note": "<ruta-de-la-nota-en-el-vault>",
    "dedup": "gap",
    "watch_status": "pending"
  },
  "provenance": [
    { "source": "AMA Audiolibros:uJEYcCgZ7mI", "role": "P0 provisorio" }
  ]
}
```

`library` es el **nombre** `audiobooks`, no un id: `--apply` lo resuelve por nombre con
`GET /api/libraries` y se detiene si no hay un match único. `--check` no lo valida contra ABS.

La identidad provisoria `canal:videoId` (acá con el prefijo del canal del vendoreo) viene de la
topología aprobada; `isbn`/`olid` quedan `null` hasta que exista una clave de registro verificada.
Eso es un caso degradado **declarado**, no una licencia para inventar ISBN.

### Field gap table

**No hay inventario live del ítem**: T6 queda pendiente de token (tracker L10). Esta tabla describe los
gaps *esperados* según S3 (audiolibro vendoreado sin metadata completa y sin portada personalizada), no
un estado observado en la API.

| Campo | Valor declarado en el fixture | Gap esperado en ABS | Acción del apply | Verificación |
|---|---|---|---|---|
| `library` | nombre `audiobooks` | sin confirmar | `--apply` resuelve el nombre con `GET /api/libraries`; no crear | match único por nombre |
| `metadata.title` | `Tao Te King` | incompleto | `PATCH /media` | `GET /api/items/:id` |
| `metadata.authors` | `["Lao Tsu"]` | incompleto | `PATCH /media` (auto-crea autor) | `GET /api/items/:id` |
| `metadata.narrators` | `["AMA Audiolibros"]` | incompleto | `PATCH /media` con array de strings | `GET /api/items/:id`; agregación de biblioteca |
| `metadata.series` | `[]` | sin serie | no escribir serie vacía | `GET /api/items/:id` |
| `metadata.genres`/`description`/`language` | `[]`/`""`/`es` | incompletos | `PATCH /media` con compare-before-write | `GET /api/items/:id` |
| `cover` | `local_path` + `provenance` | sin portada custom | `PATCH /cover` de ruta local (o `POST` si `repo_file`) | `GET /api/items/:id/cover` |
| `collections[]` | `[]` | ninguna | ninguna CRUD | `GET` de colecciones |
| `stats` | sin clave | calculadas | ninguna | read-only |
| `pkm.*` | nota/puntero | fuera de ABS | `spoken-pkm-bridge.py --check` | vault sin cambios |

### Walkthrough paso a paso

1. `--check`: valida schema y resolución de `cover.value`, e imprime conteos de campos declarados; no
   abre sockets, no difiere contra ABS, no valida `library` ni pide token. Los proveedores y el id real
   de `library` se ven recién en `--apply`.
2. `--dry-run`: confirmá que los payloads son `PATCH /api/items/:id/media` y `PATCH|POST
   /api/items/:id/cover`, que los narradores son strings y que no hay `match` ni URL de portada.
3. `--apply`: el applier compara antes de escribir, materializa autor/serie por `PATCH /media` y lee de
   vuelta cada campo con un segundo `GET`.
4. Repetí `--apply`: la segunda corrida tiene que dar `0 updated` y no escribir nada. `--check` sólo
   revalida el spec; no mide idempotencia contra ABS.
5. Corrí el bridge `--check`: la nota y el `dedup`/`watch_status` siguen en el vault; ABS no sabe de
   ellos.
6. Revisá el `git diff` del spec: cada valor nuevo tiene su entrada en `provenance[]`.

## Formas esperadas de salida (no literales)

El texto exacto del log lo define T3; la **forma semántica** es la que no debe cambiar. No hay tokens en
estas líneas.

```text
[check]   schema ok; cover=<mode>:<archivo>; campos declarados=<N> metadata / 1 cover / <N> collections (sin diff live)
[dry-run] <slug>: PATCH /api/items/<id>/media  {campos declarados, sin secretos}
[dry-run] <slug>: PATCH|POST /api/items/<id>/cover  <ruta-local|bytes-locales>
[apply]   <slug>: created=<n> updated=<n> unchanged=<n> | readback=<ok|fail>
[apply]   <slug>: narrators=<string[]> | stats=read-only | provider_match=none
[bridge]  <slug>: pkm.note=<ruta> dedup=<gap|match> watch_status=<estado>
```

Si un log muestra un valor de credencial, es un bug: se reporta y se corrige antes de seguir. Si el
formato difiere del de arriba pero conserva la semántica (qué se comparó, qué se escribió, qué se leyó),
está bien; lo que no está bien es un `apply` sin readback o sin conteo de idempotencia.

## Troubleshooting

| Síntoma | Causa probable | Acción | Éxito observable |
|---|---|---|---|
| `STOP: ABS_API_KEY/ABS_TOKEN` ausentes | env del host-plane no materializado | pedir habilitación de la credencial al operador; no pegar un valor | `--check` corre sin exponer nada |
| `GET /api/authorize` → 404 | API Key, no Legacy Token | usar `GET /api/me` como prueba de autenticidad | `me_http=200` |
| Cover ausente o viejo tras apply | `local_path` apunta a un archivo que ABS no ve, `repo_file` no está versionado, o el `coverPath` previo tiene otros bytes | corregir `cover.value` al archivo real, mantener `provenance`; recheck + apply: el applier compara sha256 y reescribe si difiere | `GET /api/items/:id/cover` devuelve bytes con sha256 igual al archivo declarado |
| "library not found" / match ambiguo | el nombre declarado no coincide exactamente con `GET /api/libraries` | corregir el **nombre** en el spec (`audiobooks` en el fixture); el applier resuelve el id por nombre | apply apunta a `audiobooks`, no crea biblioteca nueva |
| Autor/serie duplicados o creados | `PATCH /media` materializa por match; el nombre declarado no coincide | unificar el nombre en el repo y reaplicar; no borrar entidades a mano | `GET /api/items/:id` muestra un solo autor/serie |
| Narradores con forma rara | se declararon objetos en vez de strings, o se buscó un CRUD de narrador | `metadata.narrators` debe ser `string[]`; corregir en el repo | readback devuelve array de strings; sin endpoint de narrador |
| `stats` no cambian | son calculadas por el servidor, no metadata declarada | dejarlas; verificar por `GET` | ningún payload de escritura menciona `stats` |
| Metadata de provider no deseada | hubo un `match` sin allowlist | quitar la entrada de allowlist y reaplicar desde el repo | `--dry-run` no muestra `match` |
| Segunda corrida con `updated>0` | compare-before-write roto o valor regenerado | parar y corregir el applier; no aceptar el resultado | `0 created / 0 updated / N unchanged` |
| Falta la nota PKM | puntero `pkm.note` incorrecto | corregir el puntero en el spec, nunca desde el applier | bridge `--check` verde, vault intacto |

## Frontera y rollback

Un apply mal declarado se revierte corrigiendo el spec en git y volviendo a aplicar. El applier no borra
ítems, bibliotecas, autores, series ni colecciones; `stats` y el listening-log no se rollbackan desde
acá; las notas P3/P4 se revierten en el vault, nunca por API. La portada vuelve a los bytes/ruta
declarada: no se refetcha una URL. No se necesita ningún click de UI para ninguno de estos pasos.

## Referencias

- Norma: [`docs/conventions/spoken-library-metadata-as-code.md`](../conventions/spoken-library-metadata-as-code.md).
- Evidencia API: [`docs/research/abs-metadata-api-surface.md`](../research/abs-metadata-api-surface.md).
- Topología y denylist: [`docs/research/spoken-library-topology.md`](../research/spoken-library-topology.md).
- Molde de idempotencia: [`docs/conventions/runtime-settings-as-code.md`](../conventions/runtime-settings-as-code.md).
- Skill: [`.agents/skills/spoken-library/SKILL.md`](../../.agents/skills/spoken-library/SKILL.md).
