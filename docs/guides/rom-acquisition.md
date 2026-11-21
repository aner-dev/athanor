# Motor de adquisición de medios — arquitectura por adaptadores

Status: implementado (`scripts/rom-acquire.py` + `scripts/ps1-ingest.sh`). Spec: `odd/tasks/arr-stack-videogames.md` S5.
Hermana de `docs/research/videogames-pc-integration.md` (planos L1-L5) y `docs/research/emulator-bios-and-media-prep.md` (medios).
Capa de arriba (drivers de fuente, staging, handoff a Enrichment): `docs/conventions/acquisition-sdrl.md` y `docs/guides/sdrl-ingest-pipeline.md`.
Sin MATERIAL secreto. Los montos no viven acá.

## 1. Qué resuelve

La pata juegos tenía **verificación** (DAT, `ps1-ingest.sh`) pero no tenía **adquisición**: no existía un componente que trajera bytes y registrara su procedencia. Este motor cierra esa brecha con una interfaz genérica y adaptadores intercambiables.

El motor no sabe de dónde vienen los bytes. Sabe cinco cosas: resolver un origen, transportarlos, verificarlos, **registrar la procedencia que el operador declare** y dejarlos en una ruta conocida del corpus.

## 2. Contrato de adaptador

Todos los adaptadores exponen las mismas dos operaciones:

```
resolve(query) -> Candidate[]          # título / plataforma -> candidatos
fetch(candidate) -> bytes + metadata   # trae los bytes y su procedencia
```

`Candidate` transporta la procedencia declarada —`source_type`, `grantor`, `authorization_ref`, los tres opcionales— y opcionalmente `expected_hash`. La interfaz es pública: agregar un adaptador nuevo no requiere tocar el motor ni el catálogo de clases de origen.

## 3. Adaptadores de esta versión

| Adaptador | `source_type` | Qué resuelve |
|---|---|---|
| `manual` | `manual` (defecto) | un archivo que ya está en disco (NAS, pendrive, descarga previa) |
| `url` | el que declares (defecto `manual`) | una URL **que aporta el humano**; el motor no busca fuentes |
| `own_media` | `own_media` | volcado de un disco propio por lectora óptica (`cdrdao`) |
| `purchase` | `purchase` | archivo/instalador de una compra (GOG offline, biblioteca local de Steam) |
| `author_license` | `author_license` / `public_domain` | licencia explícita del titular (itch.io, dominio público, homebrew) |

**Lo que esta versión no hace, y por qué no es una omisión reversible:** no implementa *descubrimiento automático de fuentes no autorizadas* para obras comerciales. La razón es de dominio, no de criterio: para ROMs comerciales de consola no existe catálogo autorizado —no hay un "Steam de ROMs"—, así que un adaptador de descubrimiento en esa clase tendría un único origen posible y su generalidad sería nominal. La interfaz queda abierta para que cualquiera escriba un adaptador; la autoría de ese adaptador concreto es de quien lo escriba.

## 4. Procedencia registrada, no exigida

**Un hash prueba identidad, no procedencia.** Los bytes de un mismo juego son bit a bit idénticos vengan de donde vengan: el `sha256` confirma *qué* archivo es, y no dice nada sobre de dónde salió ni bajo qué concesión. Integridad, procedencia y autorización son tres propiedades distintas, y sólo la primera la responde un hash.

Por eso `source_type` y `grantor` son **campos de procedencia opcionales**: describen lo que el operador sabe del origen y se escriben en el manifiesto. Su ausencia no bloquea nada.

| Lo que declara el operador | Lo que registra el motor |
|---|---|
| `source_type` y `grantor` | los dos valores, verbatim, en la línea del manifiesto |
| sólo `source_type` | la clase declarada y `grantor` vacío (`""`) |
| sólo `grantor` | el grantor declarado y la clase por defecto, `manual` |
| ninguno de los dos | `source_type: manual` y `grantor: ""` |
| una clase que no figura en `ADMITTED` | el valor declarado, tal cual: el catálogo no rechaza lo que no conoce |

`ADMITTED` queda como **catálogo descriptivo** de las clases que el repo ya usa —`purchase`, `own_media`, `author_license`, `public_domain`, `manual`— con la concesión que cada una implica. Sirve para escribir una procedencia legible y para que el enriquecimiento sepa qué esperar; no es una lista de admisión, y consultarla no rechaza nada.

La admisión que sí corta es de **configuración**: una fuente entra al camino porque su entrada del registry SDRL está `enabled: true` (`docs/conventions/acquisition-sdrl.md` §4). Eso se decide una vez, por escrito, y no a partir de los metadatos de cada archivo.

Corolario práctico: una fuente puede ser técnicamente impecable —sets alineados a DAT, verificación por hash perfecta, comunidad seria— y a la vez tener una procedencia que nadie declaró. El registro escribe el defecto (`manual`, grantor vacío) en vez de inventar una concesión; lo que no hace es impedir que el archivo entre.

## 5. Layout y manifiesto

```
~/roms/
├── manifest.jsonl          # una línea por archivo registrado
└── psx/
    ├── Game (Disc 1).chd
    ├── Game (Disc 2).chd
    └── Game.m3u
```

Una entrada del manifiesto:

```json
{"ts":"2026-11-18T21:32:49Z","platform":"psx","file":"Game.cue","size":67,
 "sha256":"2a35e71c…","source_type":"own_media","grantor":"disco propio PS1",
 "ref":null,"origin_url":null,"relpath":"/home/aner/roms/psx/Game.cue"}
```

Es el patrón R5 del repo (`metadata-enrichment.md`) aplicado a bytes: **URL/fuente + fecha + hash**, con la procedencia declarada al lado. Si el operador no declaró nada, la línea lleva `source_type: manual` y `grantor: ""`: el registro escribe el defecto a la vista en vez de inventar una concesión.

## 6. Uso

```bash
# registrar un archivo que ya tenés, con la procedencia que quieras dejar escrita
scripts/rom-acquire.py add --file mi-juego.cue --platform psx \
    --source-type own_media --grantor "disco propio PS1"

# la procedencia es opcional: sin esos flags se registra `manual` y grantor vacío
scripts/rom-acquire.py add --file mi-juego.cue --platform psx

# traer de una URL que aportás (no resuelve fuentes por sí solo)
scripts/rom-acquire.py fetch --url https://…/juego.zip --platform psx \
    --source-type author_license --grantor "itch.io:autor"

# consultar el catálogo descriptivo de clases (no admite ni rechaza)
scripts/rom-acquire.py admit --source-type purchase

# convertir + verificar (delega en ps1-ingest.sh: una sola verdad)
scripts/rom-acquire.py convert --file mi-juego.cue --platform psx

# auditar el corpus
scripts/rom-acquire.py verify-manifest
```

`--source-type` y `--grantor` son opcionales en todos los subcomandos: lo que no se declara se registra con el defecto (`manual`) o vacío, y ningún flag cambia el código de salida.

## 7. Códigos de salida

| Código | Significado |
|---|---|
| 0 | ok |
| 2 | uso inválido (URL no http(s), argumentos) |
| 3 | archivo ausente / ya existe / sin manifiesto |
| 7 | **la fuente está deshabilitada por config** (`enabled: false` en el registry SDRL): no es un veredicto sobre la procedencia, y este motor no lo produce |
| 8 | manifiesto inconsistente (falta archivo o el hash no coincide) |

## 8. Verificación por efecto

Con archivos sintéticos (sin contenido con copyright), la conducta del registro se comprueba por efecto:

| Caso | Resultado que prueba |
|---|---|
| `add` sin `--source-type` ni `--grantor` | línea con `source_type: manual` y `grantor: ""`, exit 0 |
| `add` con una clase que no está en `ADMITTED` | el valor declarado queda en el manifiesto, exit 0 |
| `add` con `purchase` + grantor | los dos valores quedan en el manifiesto, exit 0 |
| `add` con `own_media` | copia, `sha256`, línea de manifiesto |
| `verify-manifest` intacto | `1 entradas · 0 inconsistentes`, exit 0 |
| `verify-manifest` tras corromper el archivo | `HASH DIF` + exit 8 |
| `admit` con cualquier clase, con o sin grantor | imprime `PROCEDENCIA: …`; exit 0, nunca un rechazo por procedencia |

## 9. Extensiones previstas

- **DAT (`igir`)** como verificador de corpus en CronJob: entra lo que coincide con No-Intro/Redump, el hueco se reporta.
- **RomM** como consumer RO de `~/roms` per ADR-129 §2, con el gestor DAT como único writer de `media/games`.
- **Adaptador óptico real** (`cdrdao`) cuando exista lectora en el host.
- **Adaptador Steam** usando `IPlayerService/GetOwnedGames` (la compra es el grantor; la API solo enumera lo que ya es tuyo).

## 10. Motor SDRL, y por qué OpenBIOS no es un juego

Este motor resuelve **procedencia + manifiesto + conversión**. Encima de él, la lane `feat/sdrl-openbios-ingest` agrega una capa de orquestación, **SDRL**, que no reemplaza nada de acá:

- **Contrato y siete sub-funciones** (`resolve` → `fetch` → `admit` → `verify` → `promote` → `record` → `enrichment`), con `Candidate`/`Artifact` como tipos: `docs/conventions/acquisition-sdrl.md`. El catálogo de clases y el registro de procedencia siguen siendo los de este motor: el engine no los duplica.
- **Topología de bytes, staging, writer único, seeding y perfiles de emulador:** `docs/guides/sdrl-ingest-pipeline.md`.

**OpenBIOS es firmware, no media.** Es un BIOS de PS1 libre (MIT) que se instala en el config del emulador (`~/.config/duckstation/bios/openbios.bin`) y se registra con `source_type=author_license` porque el grantor es el propio proyecto. Lo que **no** es:

| OpenBIOS **es** | OpenBIOS **no es** |
|---|---|
| una fuente de *firmware* legible, verificable por hash y con procedencia registrada (`author_license`) | una fuente de bytes de juego |
| la forma de ejercitar las siete sub-funciones del engine sin un solo ROM comercial | contenido de `~/roms/verified/` ni de `media/games` |
| el perfil activo de DuckStation en esta lane | una entrada de `manifest.jsonl` como título, ni una línea de `inbox.jsonl` de Enrichment |

La distinción importa por la misma razón que §4: un `sha256` correcto prueba *qué* archivo es, no *qué clase de archivo* es. Firmware y media tienen clases de origen distintas y ni siquiera comparten topología — el firmware vive con el emulador, fuera del corpus (`docs/guides/arr-stack-topology.md` §Pata videojuegos).

Los adaptadores concretos de **bytes de juego** no están decididos en esta lane, y no hace falta: son una dependencia del contrato SDRL, no de la infraestructura, así que su research puede correr en paralelo (`docs/conventions/acquisition-sdrl.md` §6).
