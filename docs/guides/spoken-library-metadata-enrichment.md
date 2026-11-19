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
python3 scripts/abs-metadata-enrich.py --check       # 1. diff read-only
python3 scripts/abs-metadata-enrich.py --dry-run     # 2. plan + payloads, cero sockets
python3 scripts/abs-metadata-enrich.py --apply       # 3. escribe sólo lo que difiere
mise run audiobookshelf:metadata-enrichment --check  # 4. wrapper con entorno del host-plane
curl -s -H "Authorization: Bearer $ABS_TOKEN" \
  https://audiobookshelf.athanor.local/api/items/<item-id>   # 5. readback por GET
python3 scripts/spoken-pkm-bridge.py --check         # 6. puntero P3/P4 sin escribir el vault
```

| Paso | Si falla… | señal de éxito |
|---|---|---|
| `--check` | Lista campos divergentes o un `library` inexistente | lista de diffs, sin escrituras |
| `--dry-run` | Muestra payload con `http(s)://` en cover o un `match` no permitido | payloads de `PATCH`/`POST` esperados, sin sockets |
| `--apply` | Error de token, de id o de ruta de portada | `created/updated/unchanged` + readback por `GET` |
| `mise run audiobookshelf:metadata-enrichment --check` | `STOP` si `ABS_TOKEN` no está en el env | mismo diff que el paso 1 |
| `GET /api/items/<item-id>` | Campos que no coinciden con el spec | título, autores, narradores, serie y portada efectiva |
| bridge `--check` | Puntero `pkm.note` roto o `dedup`/`watch_status` inválidos | puntero consistente, vault intacto |

`ABS_TOKEN` se materializa en el environment del host-plane: no se pega en comandos, no se guarda en
`title.json`, no se imprime en un log y no entra en un commit. Si no está, **STOP**; pedir la
habilitación de la credencial al operador y no reemplazarla por un valor inventado.

## Tabla de decisión: ¿qué hago con este campo?

| Situación | Acción | No hacer |
|---|---|---|
| Falta título/autor/serie en el ítem | Editar `metadata.*` en `title.json`, reaplicar | acomodarlo en ABS a mano |
| Falta narrador | Agregar un string al array `metadata.narrators` | crear una entidad narrador: no existe |
| Falta portada | Fijar `cover.mode`/`value` local con `provenance` | pegar una URL para que el applier la descargue |
| `stats` desactualizadas | Leer por `GET`; no es un campo de este flujo | escribirlas o declararlas en el spec |
| El provider trae otro título | Mantener el repo; `match` sólo si hay allowlist | dejar que el proveedor gane por defecto |
| El `library` no coincide con la API | Corregir el id en el spec | crear otra biblioteca para que "encaje" |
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
  "library": "<id-devuelto-por-la-api-para-audiobooks>",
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

La identidad provisoria `canal:videoId` (acá con el prefijo del canal del vendoreo) viene de la
topología aprobada; `isbn`/`olid` quedan `null` hasta que exista una clave de registro verificada.
Eso es un caso degradado **declarado**, no una licencia para inventar ISBN.

### Field gap table

**No hay inventario live del ítem**: T6 queda pendiente de token (tracker L10). Esta tabla describe los
gaps *esperados* según S3 (audiolibro vendoreado sin metadata completa y sin portada personalizada), no
un estado observado en la API.

| Campo | Valor declarado en el fixture | Gap esperado en ABS | Acción del apply | Verificación |
|---|---|---|---|---|
| `library` | id de `audiobooks` | sin confirmar | validar contra `GET /api/libraries`; no crear | id coincide |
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

1. `--check`: esperá una lista corta de campos divergentes y ninguna escritura. Si aparece un
   proveedor o un `library` desconocido, pará antes de seguir.
2. `--dry-run`: confirmá que los payloads son `PATCH /api/items/:id/media` y `PATCH|POST
   /api/items/:id/cover`, que los narradores son strings y que no hay `match` ni URL de portada.
3. `--apply`: el applier compara antes de escribir, materializa autor/serie por `PATCH /media` y lee de
   vuelta cada campo con un segundo `GET`.
4. Repetí `--check`: la segunda corrida tiene que dar `0 created / 0 updated / N unchanged`. Si vuelve a
   escribir, no está listo.
5. Corrí el bridge `--check`: la nota y el `dedup`/`watch_status` siguen en el vault; ABS no sabe de
   ellos.
6. Revisá el `git diff` del spec: cada valor nuevo tiene su entrada en `provenance[]`.

## Formas esperadas de salida (no literales)

El texto exacto del log lo define T3; la **forma semántica** es la que no debe cambiar. No hay tokens en
estas líneas.

```text
[check]   <slug>: <N> divergencia(s) | library=<id> | cover=<mode>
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
| `STOP: ABS_TOKEN` ausente | env del host-plane no materializado | pedir habilitación de la credencial al operador; no pegar un valor | `--check` corre sin exponer nada |
| Cover ausente tras apply | `local_path` apunta a un archivo que ABS no ve, o `repo_file` no está versionado | corregir `cover.value` al archivo real, mantener `provenance`; recheck + apply | `GET /api/items/:id/cover` muestra la portada elegida |
| "library not found" | `library` guarda nombre en vez del id, o id de otra biblioteca | comparar con `GET /api/libraries` y corregir el spec | apply apunta a `audiobooks`, no crea biblioteca nueva |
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
