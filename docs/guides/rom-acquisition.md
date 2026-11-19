# Motor de adquisición de medios — arquitectura por adaptadores

Status: implementado (`scripts/rom-acquire.py` + `scripts/ps1-ingest.sh`). Spec: `odd/tasks/arr-stack-videogames.md` S5.
Hermana de `docs/research/videogames-pc-integration.md` (planos L1-L5) y `docs/research/emulator-bios-and-media-prep.md` (medios).
Capa de arriba (drivers de fuente, staging, handoff a Enrichment): `docs/conventions/acquisition-sdrl.md` y `docs/guides/sdrl-ingest-pipeline.md`.
Sin MATERIAL secreto. Los montos no viven acá.

## 1. Qué resuelve

La pata juegos tenía **verificación** (DAT, `ps1-ingest.sh`) pero no tenía **adquisición**: no existía un componente que trajera bytes y registrara su procedencia. Este motor cierra esa brecha con una interfaz genérica y adaptadores intercambiables.

El motor no sabe de dónde vienen los bytes. Sabe cinco cosas: resolver un origen, transportarlos, verificarlos, **registrar quién autorizó su tenencia** y admitirlos o no en el corpus.

## 2. Contrato de adaptador

Todos los adaptadores exponen las mismas dos operaciones:

```
resolve(query) -> Candidate[]          # título / plataforma -> candidatos
fetch(candidate) -> bytes + metadata   # trae los bytes y su procedencia
```

`Candidate` transporta `source_type`, `grantor`, `authorization_ref` y opcionalmente `expected_hash`. La interfaz es pública: agregar un adaptador nuevo no requiere tocar el motor ni la compuerta.

## 3. Adaptadores de esta versión

| Adaptador | `source_type` | Qué resuelve |
|---|---|---|
| `manual` | el que declares | un archivo que ya está en disco (NAS, pendrive, descarga previa) |
| `url` | el que declares | una URL **que aporta el humano**; el motor no busca fuentes |
| `own_media` | `own_media` | volcado de un disco propio por lectora óptica (`cdrdao`) |
| `purchase` | `purchase` | archivo/instalador de una compra (GOG offline, biblioteca local de Steam) |
| `author_license` | `author_license` / `public_domain` | licencia explícita del titular (itch.io, dominio público, homebrew) |

**Lo que esta versión no hace, y por qué no es una omisión reversible:** no implementa *descubrimiento automático de fuentes no autorizadas* para obras comerciales. La razón es de dominio, no de criterio: para ROMs comerciales de consola no existe catálogo autorizado —no hay un "Steam de ROMs"—, así que un adaptador de descubrimiento en esa clase tendría un único origen posible y su generalidad sería nominal. La interfaz queda abierta para que cualquiera escriba un adaptador; la autoría de ese adaptador concreto es de quien lo escriba.

## 4. La compuerta: por qué es un campo y no un test

**Ningún hash prueba autorización.** Los bytes de un mismo juego son bit a bit idénticos vengan de donde vengan: el `sha256` confirma *qué* archivo es, no *si podías tenerlo*. Integridad, procedencia y autorización son tres propiedades distintas.

Por eso la admisión es una política sobre metadatos, fail-closed:

| Condición | Resultado |
|---|---|
| `source_type` ausente | **rechazado** (exit 7) |
| `source_type` fuera de `ADMITTED` | **rechazado** (exit 7) |
| `grantor` vacío | **rechazado** (exit 7) |
| clase admitida + grantor nombrado | admitido (exit 0) |

Regla operativa, en una línea: **si no podés nombrar quién te otorgó el derecho sobre ese archivo, no lo tenés.**

Corolario práctico: una fuente puede ser técnicamente impecable —sets alineados a DAT, verificación por hash perfecta, comunidad seria— y aun así no tener concesión. Alineación con el manifiesto no es permiso del titular.

## 5. Layout y manifiesto

```
~/roms/
├── manifest.jsonl          # una línea por archivo admitido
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

Es el patrón R5 del repo (`metadata-enrichment.md`) aplicado a bytes: **URL/fuente + fecha + hash**, con el grantor agregado.

## 6. Uso

```bash
# ¿pasa la compuerta este origen?
scripts/rom-acquire.py admit --source-type purchase --grantor GOG

# registrar un archivo que ya tenés
scripts/rom-acquire.py add --file mi-juego.cue --platform psx \
    --source-type own_media --grantor "disco propio PS1"

# traer de una URL que aportás (no resuelve fuentes por sí solo)
scripts/rom-acquire.py fetch --url https://…/juego.zip --platform psx \
    --source-type author_license --grantor "itch.io:autor"

# convertir + verificar (delega en ps1-ingest.sh: una sola verdad)
scripts/rom-acquire.py convert --file mi-juego.cue --platform psx

# auditar el corpus
scripts/rom-acquire.py verify-manifest
```

## 7. Códigos de salida

| Código | Significado |
|---|---|
| 0 | ok |
| 2 | uso inválido (URL no http(s), argumentos) |
| 3 | archivo ausente / ya existe / sin manifiesto |
| 7 | **la compuerta rechazó el origen** |
| 8 | manifiesto inconsistente (falta archivo o el hash no coincide) |

## 8. Verificación por efecto

Probado el 2026-11-18 con archivos sintéticos (sin contenido con copyright):

| Caso | Resultado observado |
|---|---|
| `admit` con clase desconocida | `RECHAZADO`, exit 7 |
| `admit` sin `--grantor` | `RECHAZADO`, exit 7 |
| `admit` con `purchase` + grantor | `ADMITIDO`, exit 0 |
| `add` con `own_media` | copia, `sha256`, línea de manifiesto |
| `verify-manifest` intacto | `1 entradas · 0 inconsistentes`, exit 0 |
| `verify-manifest` tras corromper el archivo | `HASH DIF` + exit 8 |
| `add` con clase no admitida | exit 7, nada escrito |

## 9. Extensiones previstas

- **DAT (`igir`)** como verificador de corpus en CronJob: entra lo que coincide con No-Intro/Redump, el hueco se reporta.
- **RomM** como consumer RO de `~/roms` per ADR-129 §2, con el gestor DAT como único writer de `media/games`.
- **Adaptador óptico real** (`cdrdao`) cuando exista lectora en el host.
- **Adaptador Steam** usando `IPlayerService/GetOwnedGames` (la compra es el grantor; la API solo enumera lo que ya es tuyo).

## 10. Motor SDRL, y por qué OpenBIOS no es un juego

Este motor resuelve **compuerta + manifiesto + conversión**. Encima de él, la lane `feat/sdrl-openbios-ingest` agrega una capa de orquestación, **SDRL**, que no reemplaza nada de acá:

- **Contrato y siete sub-funciones** (`resolve` → `fetch` → `admit` → `verify` → `promote` → `record` → `enrichment`), con `Candidate`/`Artifact` como tipos: `docs/conventions/acquisition-sdrl.md`. La compuerta sigue siendo la de este motor — `ADMITTED` no se duplica en el engine.
- **Topología de bytes, staging, writer único, seeding y perfiles de emulador:** `docs/guides/sdrl-ingest-pipeline.md`.

**OpenBIOS es firmware, no media.** Es un BIOS de PS1 libre (MIT) que se instala en el config del emulador (`~/.config/duckstation/bios/openbios.bin`) y se registra con `source_type=author_license` porque el grantor es el propio proyecto. Lo que **no** es:

| OpenBIOS **es** | OpenBIOS **no es** |
|---|---|
| una fuente de *firmware* legible, verificable por hash y con grantor nombrado | una fuente de bytes de juego |
| la forma de ejercitar las siete sub-funciones del engine sin un solo ROM comercial | contenido de `~/roms/verified/` ni de `media/games` |
| el perfil activo de DuckStation en esta lane | una entrada de `manifest.jsonl` como título, ni una línea de `inbox.jsonl` de Enrichment |

La distinción importa por la misma razón que §4: un `sha256` correcto prueba *qué* archivo es, no *qué clase de archivo* es. Firmware y media tienen clases de origen distintas y ni siquiera comparten topología — el firmware vive con el emulador, fuera del corpus (`docs/guides/arr-stack-topology.md` §Pata videojuegos).

Los adaptadores concretos de **bytes de juego** no están decididos en esta lane, y no hace falta: son una dependencia del contrato SDRL, no de la infraestructura, así que su research puede correr en paralelo (`docs/conventions/acquisition-sdrl.md` §6).
